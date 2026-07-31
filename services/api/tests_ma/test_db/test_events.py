from unittest.mock import AsyncMock, MagicMock, patch
import psycopg
import pytest
from db import events
from core.config import REQUIRED_SCHEMA_VERSION, REQUIRED_QUEUE_SCHEMA_VERSION

pytestmark = pytest.mark.asyncio


def _mock_connection(fetchone_result=None, execute_side_effect=None):
    cursor_mock = MagicMock()
    cursor_mock.__aenter__ = AsyncMock(return_value=cursor_mock)
    cursor_mock.__aexit__ = AsyncMock(return_value=False)
    cursor_mock.execute = AsyncMock(side_effect=execute_side_effect)
    cursor_mock.fetchone = AsyncMock(return_value=fetchone_result)

    conn_mock = MagicMock()
    conn_mock.__aenter__ = AsyncMock(return_value=conn_mock)
    conn_mock.__aexit__ = AsyncMock(return_value=False)
    conn_mock.cursor = MagicMock(return_value=cursor_mock)
    return conn_mock


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_database_ready_when_schema_at_required_version(connect_mock, token_mock):
    connect_mock.return_value = _mock_connection(fetchone_result=(REQUIRED_SCHEMA_VERSION,))

    assert await events.wait_for_database_ready() is True


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_database_ready_when_schema_behind_required_version(connect_mock, token_mock):
    connect_mock.return_value = _mock_connection(fetchone_result=("00001",))

    assert await events.wait_for_database_ready() is False


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_database_ready_when_no_migrations_applied_yet(connect_mock, token_mock):
    connect_mock.return_value = _mock_connection(fetchone_result=None)

    assert await events.wait_for_database_ready() is False


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_database_ready_when_schema_migrations_table_missing(connect_mock, token_mock):
    connect_mock.return_value = _mock_connection(
        execute_side_effect=psycopg.errors.UndefinedTable("relation \"public.schema_migrations\" does not exist")
    )

    assert await events.wait_for_database_ready() is False


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_database_ready_when_role_does_not_exist_yet(connect_mock, token_mock):
    # simulates connecting before migrate-db.sh has created the API's Postgres role
    connect_mock.side_effect = psycopg.OperationalError("password authentication failed")

    assert await events.wait_for_database_ready() is False


# wait_for_queue_database_ready() shares its implementation with wait_for_database_ready() via
# the same _wait_for_database_ready() helper, so this is deliberately a lighter set of cases -
# just confirming it's wired to the queue db's own name/required version, not re-testing every
# not-ready branch already covered above.

@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_at_required_version(connect_mock, token_mock):
    connect_mock.return_value = _mock_connection(fetchone_result=(REQUIRED_QUEUE_SCHEMA_VERSION,))

    assert await events.wait_for_queue_database_ready() is True


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_behind_required_version(connect_mock, token_mock):
    connect_mock.return_value = _mock_connection(fetchone_result=("00001",))

    assert await events.wait_for_queue_database_ready() is False


@patch("db.events.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("db.events.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_role_does_not_exist_yet(connect_mock, token_mock):
    connect_mock.side_effect = psycopg.OperationalError("password authentication failed")

    assert await events.wait_for_queue_database_ready() is False
