from typing import Optional
from psycopg.types.json import Jsonb
from psycopg_pool import AsyncConnectionPool
from pydantic import BaseModel

from api.dependencies.database import Database
from core.config import POSTGRES_SCHEMA
from db.errors import EntityDoesNotExist, PreconditionFailed, UnableToAccessDatabase


class BaseRepository:
    @classmethod
    async def create(cls, table_name: Optional[str] = None):
        try:
            cls._pool: AsyncConnectionPool = await Database().get_pool()
        except Exception:
            raise UnableToAccessDatabase

        cls._table = f"{POSTGRES_SCHEMA}.{table_name}"
        return cls

    @staticmethod
    def _merge_etag(row: dict) -> dict:
        data = row["data"]
        data["_etag"] = row["etag"]
        return data

    async def query(self, query: str, parameters: Optional[dict] = None) -> list:
        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(query, parameters or {})
                rows = await cur.fetchall()
        return [self._merge_etag(row) for row in rows]

    async def read_item_by_id(self, item_id: str) -> dict:
        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(f"SELECT data, etag FROM {self._table} WHERE id = %(id)s", {"id": item_id})
                row = await cur.fetchone()

        if row is None:
            raise EntityDoesNotExist

        return self._merge_etag(row)

    async def save_item(self, item: BaseModel):
        body = item.dict()
        body.pop("etag", None)

        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(
                    f"INSERT INTO {self._table} (id, data) VALUES (%(id)s, %(data)s)",
                    {"id": item.id, "data": Jsonb(body)}
                )

    async def update_item(self, item: BaseModel):
        body = item.dict()
        body.pop("etag", None)

        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(
                    f"""
                    INSERT INTO {self._table} (id, data)
                    VALUES (%(id)s, %(data)s)
                    ON CONFLICT (id) DO UPDATE
                    SET data = excluded.data, etag = gen_random_uuid()::text
                    """,
                    {"id": item.id, "data": Jsonb(body)}
                )

    async def update_item_with_etag(self, item: BaseModel, etag: str) -> BaseModel:
        body = item.dict()
        body.pop("etag", None)

        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(
                    f"""
                    UPDATE {self._table}
                    SET data = %(data)s, etag = gen_random_uuid()::text
                    WHERE id = %(id)s AND etag = %(etag)s
                    RETURNING data, etag
                    """,
                    {"data": Jsonb(body), "id": item.id, "etag": etag}
                )
                row = await cur.fetchone()

        if row is None:
            raise PreconditionFailed

        return self._merge_etag(row)

    async def upsert_item_with_etag(self, item: BaseModel, etag: str) -> BaseModel:
        body = item.dict()
        body.pop("etag", None)

        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(
                    f"""
                    INSERT INTO {self._table} (id, data)
                    VALUES (%(id)s, %(data)s)
                    ON CONFLICT (id) DO UPDATE
                    SET data = excluded.data, etag = gen_random_uuid()::text
                    WHERE {self._table}.etag = %(etag)s
                    RETURNING data, etag
                    """,
                    {"id": item.id, "data": Jsonb(body), "etag": etag}
                )
                row = await cur.fetchone()

        if row is None:
            raise PreconditionFailed

        return self._merge_etag(row)

    async def update_item_dict(self, item_dict: dict):
        item_id = item_dict["id"]
        body = {k: v for k, v in item_dict.items() if k not in ("id", "etag", "_etag")}

        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(
                    f"""
                    INSERT INTO {self._table} (id, data)
                    VALUES (%(id)s, %(data)s)
                    ON CONFLICT (id) DO UPDATE
                    SET data = excluded.data, etag = gen_random_uuid()::text
                    """,
                    {"id": item_id, "data": Jsonb(body)}
                )

    async def delete_item(self, item_id: str):
        async with self._pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(f"DELETE FROM {self._table} WHERE id = %(id)s", {"id": item_id})
