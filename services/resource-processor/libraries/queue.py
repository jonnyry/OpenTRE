import json
from typing import Any

import psycopg
from libraries.config import AppConfig
from libraries.credentials import get_postgres_token_async
from libraries.logging import logger
from models.resource_request_message import ResourceRequestMessage
from psycopg import AsyncConnection
from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool

QueuePool = AsyncConnectionPool[AsyncConnection[dict[str, Any]]]


def create_pool(config: AppConfig) -> QueuePool:
    async def _connection_kwargs() -> dict:
        return {"password": await get_postgres_token_async(config.vmss_msi_id), "row_factory": dict_row}

    conninfo = (
        f"host={config.postgres_fqdn} port={config.postgres_port} dbname={config.postgres_db_name} "
        f"user={config.postgres_user} sslmode=require"
    )
    return AsyncConnectionPool(
        conninfo=conninfo,
        connection_class=AsyncConnection[dict[str, Any]],
        kwargs=_connection_kwargs,
        min_size=1,
        max_size=2,
        open=False,
    )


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
            f"host={config.postgres_fqdn} port={config.postgres_port} dbname={config.postgres_db_name} "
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


async def send_deployment_status(pool: QueuePool, message: ResourceRequestMessage, status: str, message_text: str, outputs: list | None = None) -> None:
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
