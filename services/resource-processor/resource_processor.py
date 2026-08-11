import asyncio
import json
import os
import sys
import time
from collections.abc import Callable
from multiprocessing import Process

from libraries.config import AppConfig, get_app_config
from libraries.credentials import reset_postgres_credential
from libraries.httpserver import start_server
from libraries.logging import initialize_logging, logger, tracer
from libraries.queue import (
    QueuePool,
    complete_deployment_request,
    create_pool,
    dequeue_deployment_request,
    send_deployment_status,
    wait_for_queue_database_ready,
)
from libraries.template_runner import (
    RunTemplateResult,
    cleanup_orphaned_containers,
    run_template,
)
from models import statuses
from models.resource_request_message import ResourceRequestMessage


async def receive_message(pool: QueuePool, config: AppConfig, keep_running: Callable[[], bool] = lambda: True) -> None:
    """
    This method is run per process. Each process polls the queue for an unclaimed deployment
    request; once it claims one, it runs the template for it (without holding a DB connection),
    reports the outcome, then goes back to polling.
    """
    last_heartbeat_time = 0
    polling_count = 0
    lock_owner = f"rp-{os.getpid()}"

    while keep_running():
        current_time = time.time()
        polling_count += 1

        if current_time - last_heartbeat_time >= 60:
            logger.info(f"Queue reader heartbeat: Polled for deployment requests {polling_count} times in the last minute")
            last_heartbeat_time = current_time
            polling_count = 0

        try:
            job = await dequeue_deployment_request(pool, lock_owner)
        except Exception:
            logger.exception("Unknown exception polling for deployment requests. Will retry...")
            await asyncio.sleep(5)
            continue

        if job is None:
            await asyncio.sleep(5)
            continue

        message = ResourceRequestMessage.from_json(json.dumps(job["payload"]))

        with tracer.start_as_current_span("receive_message") as current_span:
            current_span.set_attributes({
                "resource_id":  message.id,
                "action":       message.action,
                "step_id":      message.stepId,
                "operation_id": message.operationId,
            })

            logger.info(f"Message received for resource_id={message.id}, operation_id={message.operationId}, step_id={message.stepId}")

            await send_deployment_status(pool, message, statuses.in_progress_status_for(message.action), "Job starting")

            result: RunTemplateResult = await run_template(message, config)

            if result.success:
                logger.info(f"Resource request {message.id} is complete")
            else:
                logger.error(f"Message processing failed for {message.id}: {result.message}")

            status = statuses.complete_status_for(message.action, result.success)
            await send_deployment_status(pool, message, status, result.message, result.outputs or None)

            await complete_deployment_request(pool, job["id"], result.success)


def set_up_config() -> AppConfig:
    try:
        return get_app_config()
    except KeyError as e:
        logger.error(f"Environment variable {e} is not set correctly...Exiting")
        sys.exit(1)


async def runner(process_number: int, config: AppConfig) -> None:
    with tracer.start_as_current_span(f"runner-{process_number}"):
        pool: QueuePool = create_pool(config)
        await pool.open()
        try:
            await receive_message(pool, config)
        finally:
            await pool.close()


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

        async def wait_until_queue_ready():
            while not await wait_for_queue_database_ready(config):
                await asyncio.sleep(15)

        asyncio.run(wait_until_queue_ready())

        asyncio.run(cleanup_orphaned_containers())

        # Must happen before any Process() below forks - see reset_postgres_credential() docstring.
        asyncio.run(reset_postgres_credential())

        httpserver = Process(target=start_server)
        httpserver.start()
        logger.info("Started http server")

        logger.info(f"Starting {config.number_processes} processes...")
        processes = []

        for i in range(config.number_processes):
            logger.info(f"Starting process {i!s}")
            process = Process(target=lambda i=i: asyncio.run(runner(i, config)))
            processes.append(process)
            process.start()

        logger.info("All processes have been started. Version is: %s", config.resource_processor_version)

        asyncio.run(check_runners(processes, httpserver))

        logger.warning("Exiting main...")
