import asyncio
import json
import os
import sys
import time
from collections.abc import Callable
from multiprocessing import Process
from typing import Any

import psycopg
from libraries.config import AppConfig, get_app_config
from libraries.credentials import get_postgres_token_async, reset_postgres_credential
from libraries.httpserver import start_server
from libraries.logging import initialize_logging, logger, tracer
from libraries.template_runner import (
    RunTemplateResult,
    cleanup_orphaned_containers,
    run_template,
)
from models import statuses
from models.resource_request_message import ResourceRequestMessage
from psycopg import AsyncConnection
from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool

POSTGRES_PORT = 5432

QueuePool = AsyncConnectionPool[AsyncConnection[dict[str, Any]]]


async def wait_for_queue_database_ready(config: AppConfig) -> bool:
    """
    Readiness check, called in a retry loop at startup before any worker process is spawned -
    mirrors the API's wait_for_queue_database_ready() (services/api/db/events.py). Deploy
    ordering means this container can start before the deploy-time migrator (db/migrate-db.sh)
    has created the Resource Processor's Postgres role or patched the opentre_queue schema, so
    both an auth failure and a schema-version mismatch are treated as not-ready rather than fatal.
    """
    try:
        token = await get_postgres_token_async(config.vmss_msi_id)
        conninfo = (
            f"host={config.postgres_fqdn} port={POSTGRES_PORT} dbname={config.postgres_db_name} "
            f"user={config.postgres_user} sslmode=require"
        )
        async with await psycopg.AsyncConnection.connect(conninfo, password=token, connect_timeout=10) as conn:
            async with conn.cursor() as cur:
                await cur.execute("SELECT version FROM public.schema_migrations ORDER BY version DESC LIMIT 1")
                row = await cur.fetchone()
    except psycopg.errors.UndefinedTable:
        logger.warning("Queue database not ready: schema_migrations table does not exist yet")
        return False
    except Exception as e:
        logger.warning(f"Queue database not ready: {e}")
        return False

    if row is None:
        logger.warning("Queue database not ready: no schema migrations have been applied yet")
        return False

    current_version = row[0]
    if current_version < config.postgres_schema_version:
        logger.warning(f"Queue database not ready: schema at version {current_version}, waiting for {config.postgres_schema_version}")
        return False

    return True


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

            await send_status(pool, message, statuses.in_progress_status_for(message.action), "Job starting")

            result: RunTemplateResult = await run_template(message, config)

            if result.success:
                logger.info(f"Resource request {message.id} is complete")
            else:
                logger.error(f"Message processing failed for {message.id}: {result.message}")

            status = statuses.complete_status_for(message.action, result.success)
            await send_status(pool, message, status, result.message, result.outputs or None)

            await complete_deployment_request(pool, job["id"], result.success)


async def dequeue_deployment_request(pool: QueuePool, lock_owner: str) -> dict[str, Any] | None:
    async with pool.connection() as conn:
        async with conn.cursor() as cur:
            await cur.execute(
                "SELECT * FROM queue.dequeue_deployment_request(p_lock_owner => %(lock_owner)s)",
                {"lock_owner": lock_owner}
            )
            return await cur.fetchone()


async def complete_deployment_request(pool: QueuePool, request_id: str, succeeded: bool) -> None:
    async with pool.connection() as conn:
        async with conn.cursor() as cur:
            await cur.execute(
                "SELECT queue.complete_deployment_request(p_id => %(id)s, p_succeeded => %(succeeded)s)",
                {"id": request_id, "succeeded": succeeded}
            )


async def send_status(pool: QueuePool, message: ResourceRequestMessage, status: str, message_text: str, outputs: list | None = None) -> None:
    full_message = f"{message.id}: {message_text}"
    async with pool.connection() as conn:
        async with conn.cursor() as cur:
            await cur.execute(
                """
                SELECT queue.enqueue_deployment_status(
                    p_operation_id => %(operation_id)s,
                    p_step_id      => %(step_id)s,
                    p_resource_id  => %(resource_id)s,
                    p_status       => %(status)s,
                    p_message      => %(message)s,
                    p_outputs      => %(outputs)s
                )
                """,
                {
                    "operation_id": message.operationId,
                    "step_id": message.stepId,
                    "resource_id": message.id,
                    "status": status,
                    "message": full_message,
                    "outputs": json.dumps(outputs) if outputs else None,
                }
            )
    logger.info(f"Sent status {status} for {message.id}")


def set_up_config() -> AppConfig:
    try:
        return get_app_config()
    except KeyError as e:
        logger.error(f"Environment variable {e} is not set correctly...Exiting")
        sys.exit(1)


async def runner(process_number: int, config: AppConfig) -> None:
    with tracer.start_as_current_span(f"runner-{process_number}"):
        async def _connection_kwargs() -> dict:
            return {"password": await get_postgres_token_async(config.vmss_msi_id), "row_factory": dict_row}

        conninfo = (
            f"host={config.postgres_fqdn} port={POSTGRES_PORT} dbname={config.postgres_db_name} "
            f"user={config.postgres_user} sslmode=require"
        )
        pool: QueuePool = AsyncConnectionPool(
            conninfo=conninfo,
            connection_class=AsyncConnection[dict[str, Any]],
            kwargs=_connection_kwargs,
            min_size=1,
            max_size=2,
            open=False,
        )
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
                await asyncio.sleep(5)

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
