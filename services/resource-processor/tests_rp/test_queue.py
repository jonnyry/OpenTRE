import json
from unittest.mock import AsyncMock, MagicMock, patch

import psycopg
import pytest
from libraries.queue import (
    complete_deployment_request,
    create_pool,
    dequeue_deployment_request,
    send_deployment_status,
    wait_for_queue_database_ready,
)

from tests_rp.conftest import make_fake_pool

pytestmark = pytest.mark.asyncio


# ── wait_for_queue_database_ready ───────────────────────────────────────────
# mirrors services/api/tests_ma/test_db/test_events.py, since resource_processor's readiness
# check is a deliberate copy of the API's _wait_for_database_ready().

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


@patch("libraries.queue.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("libraries.queue.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_at_required_version(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(fetchone_result=(app_config.postgres_schema_version,))

    assert await wait_for_queue_database_ready(app_config) is True


@patch("libraries.queue.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("libraries.queue.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_behind_required_version(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(fetchone_result=("00001",))

    assert await wait_for_queue_database_ready(app_config) is False


@patch("libraries.queue.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("libraries.queue.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_no_migrations_applied_yet(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(fetchone_result=None)

    assert await wait_for_queue_database_ready(app_config) is False


@patch("libraries.queue.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("libraries.queue.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_migrations_table_missing(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(
        execute_side_effect=psycopg.errors.UndefinedTable("relation \"public.schema_migrations\" does not exist")
    )

    assert await wait_for_queue_database_ready(app_config) is False


@patch("libraries.queue.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("libraries.queue.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_role_does_not_exist_yet(connect_mock, token_mock, app_config):
    # simulates connecting before migrate-db.sh has created the resource processor's Postgres role
    connect_mock.side_effect = psycopg.OperationalError("password authentication failed")

    assert await wait_for_queue_database_ready(app_config) is False


# ── dequeue_deployment_request / complete_deployment_request / send_deployment_status ─

async def test_dequeue_deployment_request_returns_the_claimed_job():
    pool, cursor = make_fake_pool(fetchone_result={"id": "job-1", "payload": {"id": "resource-1"}})

    job = await dequeue_deployment_request(pool, "rp-123")

    assert job == {"id": "job-1", "payload": {"id": "resource-1"}}
    cursor.execute.assert_called_once()
    sql, params = cursor.execute.call_args[0]
    assert "queue.dequeue_deployment_request" in sql
    assert params == {"lock_owner": "rp-123"}


async def test_dequeue_deployment_request_returns_none_when_queue_is_empty():
    pool, _ = make_fake_pool(fetchone_result=None)

    assert await dequeue_deployment_request(pool, "rp-123") is None


async def test_complete_deployment_request_executes_with_id_and_success():
    pool, cursor = make_fake_pool()

    await complete_deployment_request(pool, "job-1", True)

    sql, params = cursor.execute.call_args[0]
    assert "queue.complete_deployment_request" in sql
    assert params == {"id": "job-1", "succeeded": True}


async def test_send_deployment_status_serialises_outputs_as_json(resource_request_message):
    pool, cursor = make_fake_pool()

    await send_deployment_status(pool, resource_request_message, "deployed", "All done", outputs=[{"name": "url", "value": "https://x"}])

    sql, params = cursor.execute.call_args[0]
    assert "queue.enqueue_deployment_status" in sql
    assert params["operation_id"] == resource_request_message.operationId
    assert params["step_id"] == resource_request_message.stepId
    assert params["resource_id"] == resource_request_message.id
    assert params["status"] == "deployed"
    assert params["message"] == f"{resource_request_message.id}: All done"
    assert json.loads(params["outputs"]) == [{"name": "url", "value": "https://x"}]


async def test_send_deployment_status_sends_null_outputs_when_none_given(resource_request_message):
    pool, cursor = make_fake_pool()

    await send_deployment_status(pool, resource_request_message, "deploying", "Job starting")

    _, params = cursor.execute.call_args[0]
    assert params["outputs"] is None


# ── create_pool ──────────────────────────────────────────────────────────────

@patch("libraries.queue.AsyncConnectionPool")
@patch("libraries.queue.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
async def test_create_pool_builds_expected_conninfo(mock_token, mock_pool_cls, app_config):
    create_pool(app_config)

    _, kwargs = mock_pool_cls.call_args
    assert kwargs["conninfo"] == (
        f"host={app_config.postgres_fqdn} port=5432 dbname={app_config.postgres_db_name} "
        f"user={app_config.postgres_user} sslmode=require"
    )
    assert kwargs["min_size"] == 1
    assert kwargs["max_size"] == 2
    assert kwargs["open"] is False

    connection_kwargs = await kwargs["kwargs"]()
    assert connection_kwargs["password"] == "fake-token"
