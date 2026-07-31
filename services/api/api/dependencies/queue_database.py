from psycopg.rows import dict_row
from psycopg_pool import AsyncConnectionPool

from core.config import POSTGRES_FQDN, POSTGRES_PORT, OPENTRE_QUEUE_DB_NAME, POSTGRES_USER
from core.credentials import get_postgres_token_async
from services.logging import logger


class Singleton(type):
    _instances = {}

    def __call__(cls, *args, **kwargs):
        if cls not in cls._instances:
            cls._instances[cls] = super(Singleton, cls).__call__(*args, **kwargs)
        return cls._instances[cls]


async def _connection_kwargs() -> dict:
    # Invoked fresh by the pool on every new physical connection, so a token refreshed
    # part-way through the pool's lifetime is picked up without recreating the pool.
    return {"password": await get_postgres_token_async(), "row_factory": dict_row}


class QueueDatabase(metaclass=Singleton):

    _pool: AsyncConnectionPool = None

    def __init__(cls):
        pass

    @classmethod
    async def get_pool(cls) -> AsyncConnectionPool:
        if cls._pool is None:
            logger.debug(f"Connecting to {POSTGRES_FQDN} ({OPENTRE_QUEUE_DB_NAME})")

            conninfo = (
                f"host={POSTGRES_FQDN} port={POSTGRES_PORT} dbname={OPENTRE_QUEUE_DB_NAME} "
                f"user={POSTGRES_USER} sslmode=require"
            )
            cls._pool = AsyncConnectionPool(
                conninfo=conninfo,
                kwargs=_connection_kwargs,
                min_size=1,
                max_size=10,
                open=False,
            )
            await cls._pool.open()

            logger.debug("Connection established")

        return cls._pool
