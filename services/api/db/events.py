import psycopg

from core.config import POSTGRES_FQDN, POSTGRES_PORT, OPENTRE_DB_NAME, POSTGRES_USER, REQUIRED_SCHEMA_VERSION
from core.credentials import get_postgres_token_async
from services.logging import logger


async def wait_for_database_ready() -> bool:
    """
    Readiness check, called in a retry loop at API startup (see main.py's lifespan).

    Deploy ordering means the API container can start up before the deploy-time migrator
    (db/migrate-db.sh, run as a separate step after core/deploy-core.sh) has created the API's
    Postgres role or patched the opentre schema. Both "role doesn't exist yet" (an
    auth/connection failure) and "schema not migrated to the required version yet" are treated
    as not-ready rather than fatal errors, so the caller can back off and retry.
    """
    try:
        token = await get_postgres_token_async()
        conninfo = (
            f"host={POSTGRES_FQDN} port={POSTGRES_PORT} dbname={OPENTRE_DB_NAME} "
            f"user={POSTGRES_USER} sslmode=require"
        )
        async with await psycopg.AsyncConnection.connect(conninfo, password=token, connect_timeout=10) as conn:
            async with conn.cursor() as cur:
                await cur.execute("SELECT version FROM public.schema_migrations ORDER BY version DESC LIMIT 1")
                row = await cur.fetchone()
    except psycopg.errors.UndefinedTable:
        logger.warning("Database not ready: schema_migrations table does not exist yet")
        return False
    except Exception as e:
        logger.warning(f"Database not ready: {e}")
        return False

    if row is None:
        logger.warning("Database not ready: no schema migrations have been applied yet")
        return False

    current_version = row[0]
    if current_version < REQUIRED_SCHEMA_VERSION:
        logger.warning(f"Database not ready: schema at version {current_version}, waiting for {REQUIRED_SCHEMA_VERSION}")
        return False

    return True
