import time
import json
import asyncio
import sys
from collections.abc import Callable
from typing import Any
from multiprocessing import Process
from contextlib import asynccontextmanager
from azure.identity.aio import DefaultAzureCredential
from azure.servicebus import NEXT_AVAILABLE_SESSION, ServiceBusMessage
from azure.servicebus.exceptions import OperationTimeoutError, ServiceBusConnectionError
from azure.servicebus.aio import ServiceBusClient, AutoLockRenewer
from libraries.httpserver import start_server
from libraries.logging import initialize_logging, logger, tracer
from libraries.template_runner import run_template, RunTemplateResult, cleanup_orphaned_containers
from libraries.config import AppConfig, get_app_config
from models.resource_request_message import ResourceRequestMessage
from models import statuses


async def receive_message(service_bus_client: ServiceBusClient, config: AppConfig, keep_running: Callable[[], bool] = lambda: True) -> None:
    """
    This method is run per process. Each process will connect to service bus and try to establish a session.
    If messages are there, the process will continue to receive all the messages associated with that session.
    If no messages are there, the session connection will time out, sleep, and retry.
    """
    last_heartbeat_time = 0
    polling_count = 0

    while keep_running():
        try:

            current_time = time.time()
            polling_count += 1

            if current_time - last_heartbeat_time >= 60:
                logger.info(f"Queue reader heartbeat: Polled for sessions {polling_count} times in the last minute")
                last_heartbeat_time = current_time
                polling_count = 0

            logger.debug("Looking for new session")

            async with service_bus_client.get_queue_receiver(queue_name=config.resource_request_queue, max_wait_time=1, session_id=NEXT_AVAILABLE_SESSION) as receiver:
                logger.info(f"Got a session containing messages: {receiver.session.session_id}")

                async with AutoLockRenewer() as renewer:
                    renewer.register(receiver, receiver.session, max_lock_renewal_duration=3600)

                    async for msg in receiver:
                        message: ResourceRequestMessage | None = None

                        logger.debug("Received message:")
                        try:
                            logger.debug(json.dumps(json.loads(str(msg)), indent=2))
                        except (json.JSONDecodeError, TypeError):
                            logger.debug(msg)

                        try:
                            message = ResourceRequestMessage.from_json(str(msg))
                        except (json.JSONDecodeError, TypeError) as e:
                            logger.error(f"Received bad service bus resource request message: {e}")
                            await receiver.complete_message(msg)
                            continue

                        with tracer.start_as_current_span("receive_message") as current_span:
                            current_span.set_attributes({
                                "resource_id":  message.id,
                                "action":       message.action,
                                "step_id":      message.stepId,
                                "operation_id": message.operationId,
                            })

                            logger.info(f"Message received for resource_id={message.id}, operation_id={message.operationId}, step_id={message.stepId}")

                            await send_status(service_bus_client, message, statuses.in_progress_status_for(message.action), "Job starting", config)

                            result: RunTemplateResult = await run_template(message, config)

                            if result.success:
                                logger.info(f"Resource request {message.id} is complete")
                            else:
                                logger.error(f"Message processing failed for {message.id}: {result.message}")

                            status = statuses.complete_status_for(message.action, result.success)
                            await send_status(service_bus_client, message, status, result.message, config, result.outputs or None)

                            await receiver.complete_message(msg)

                    logger.info(f"Closing session: {receiver.session.session_id}")

        except OperationTimeoutError:
            logger.debug("No sessions for this process. Will look again...")
        except ServiceBusConnectionError:
            logger.info("Unknown Service Bus connection error. Will retry...")
        except Exception:
            logger.exception("Unknown exception. Will retry...")


async def send_status(sb_client: ServiceBusClient, message: ResourceRequestMessage, status: str, message_text: str, config: AppConfig, outputs: list | None = None) -> None:
    body: dict[str, Any] = {
        "operationId": message.operationId,
        "stepId":      message.stepId,
        "id":          message.id,
        "status":      status,
        "message":     f"{message.id}: {message_text}",
    }
    if outputs:
        body["outputs"] = outputs

    async with sb_client.get_queue_sender(queue_name=config.deployment_status_queue) as sb_sender:
        await sb_sender.send_messages(ServiceBusMessage(
            body=json.dumps(body),
            correlation_id=message.id,
            session_id=message.operationId,
        ))
    logger.info(f"Sent status {status} for {message.id}")


def set_up_config() -> AppConfig:
    try:
        return get_app_config()
    except KeyError as e:
        logger.error(f"Environment variable {e} is not set correctly...Exiting")
        sys.exit(1)


@asynccontextmanager
async def default_credentials(msi_id: str | None):
    credential = DefaultAzureCredential(managed_identity_client_id=msi_id)
    yield credential
    await credential.close()


async def runner(process_number: int, config: AppConfig) -> None:
    with tracer.start_as_current_span(f"runner-{process_number}"):
        async with default_credentials(config.vmss_msi_id) as credential:
            service_bus_client = ServiceBusClient(config.service_bus_namespace, credential)
            await receive_message(service_bus_client, config)


async def check_runners(processes: list[Process], httpserver: Process, keep_running: Callable[[], bool] = lambda: True) -> None:
    logger.info("Starting runners check...")

    while keep_running():
        await asyncio.sleep(30)
        if all(not process.is_alive() for process in processes):
            logger.error("All runner processes have failed!")

            httpserver.kill()


if __name__ == "__main__":
    initialize_logging()

    logger.info("Resource processor starting")

    with tracer.start_as_current_span("resource_processor_main"):
        config = set_up_config()

        asyncio.run(cleanup_orphaned_containers())

        httpserver = Process(target=start_server)
        httpserver.start()
        logger.info("Started http server")

        logger.info(f"Starting {config.number_processes} processes...")
        processes = []

        for i in range(config.number_processes):
            logger.info(f"Starting process {str(i)}")
            process = Process(target=lambda i=i: asyncio.run(runner(i, config)))
            processes.append(process)
            process.start()

        logger.info("All processes have been started. Version is: %s", config.resource_processor_version)

        asyncio.run(check_runners(processes, httpserver))

        logger.warning("Exiting main...")
