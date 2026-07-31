import json
from unittest.mock import AsyncMock, MagicMock, Mock, patch

import psycopg
import pytest
import resource_processor
from models import statuses
from resource_processor import (
    check_runners,
    complete_deployment_request,
    dequeue_deployment_request,
    receive_message,
    runner,
    send_status,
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


@patch("resource_processor.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("resource_processor.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_at_required_version(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(fetchone_result=(app_config.postgres_schema_version,))

    assert await wait_for_queue_database_ready(app_config) is True


@patch("resource_processor.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("resource_processor.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_behind_required_version(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(fetchone_result=("00001",))

    assert await wait_for_queue_database_ready(app_config) is False


@patch("resource_processor.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("resource_processor.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_no_migrations_applied_yet(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(fetchone_result=None)

    assert await wait_for_queue_database_ready(app_config) is False


@patch("resource_processor.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("resource_processor.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_schema_migrations_table_missing(connect_mock, token_mock, app_config):
    connect_mock.return_value = _mock_connection(
        execute_side_effect=psycopg.errors.UndefinedTable("relation \"public.schema_migrations\" does not exist")
    )

    assert await wait_for_queue_database_ready(app_config) is False


@patch("resource_processor.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
@patch("resource_processor.psycopg.AsyncConnection.connect", new_callable=AsyncMock)
async def test_wait_for_queue_database_ready_when_role_does_not_exist_yet(connect_mock, token_mock, app_config):
    # simulates connecting before migrate-db.sh has created the resource processor's Postgres role
    connect_mock.side_effect = psycopg.OperationalError("password authentication failed")

    assert await wait_for_queue_database_ready(app_config) is False


# ── dequeue_deployment_request / complete_deployment_request / send_status ─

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


async def test_send_status_serialises_outputs_as_json(resource_request_message):
    pool, cursor = make_fake_pool()

    await send_status(pool, resource_request_message, "deployed", "All done", outputs=[{"name": "url", "value": "https://x"}])

    sql, params = cursor.execute.call_args[0]
    assert "queue.enqueue_deployment_status" in sql
    assert params["operation_id"] == resource_request_message.operationId
    assert params["step_id"] == resource_request_message.stepId
    assert params["resource_id"] == resource_request_message.id
    assert params["status"] == "deployed"
    assert params["message"] == f"{resource_request_message.id}: All done"
    assert json.loads(params["outputs"]) == [{"name": "url", "value": "https://x"}]


async def test_send_status_sends_null_outputs_when_none_given(resource_request_message):
    pool, cursor = make_fake_pool()

    await send_status(pool, resource_request_message, "deploying", "Job starting")

    _, params = cursor.execute.call_args[0]
    assert params["outputs"] is None


# ── receive_message ─────────────────────────────────────────────────────────

def _run_once():
    return Mock(side_effect=[True, False])


@patch("resource_processor.asyncio.sleep", new_callable=AsyncMock)
@patch("resource_processor.dequeue_deployment_request", new_callable=AsyncMock)
async def test_receive_message_sleeps_and_retries_when_queue_is_empty(mock_dequeue, mock_sleep, app_config):
    mock_dequeue.return_value = None

    await receive_message(pool=MagicMock(), config=app_config, keep_running=_run_once())

    mock_sleep.assert_awaited_once_with(5)


@patch("resource_processor.asyncio.sleep", new_callable=AsyncMock)
@patch("resource_processor.dequeue_deployment_request", new_callable=AsyncMock)
async def test_receive_message_logs_and_retries_on_unexpected_exception(mock_dequeue, mock_sleep, app_config):
    mock_dequeue.side_effect = Exception("connection reset")

    with patch("resource_processor.logger") as mock_logger:
        await receive_message(pool=MagicMock(), config=app_config, keep_running=_run_once())

    mock_logger.exception.assert_called_once()
    mock_sleep.assert_awaited_once_with(5)


@patch("resource_processor.complete_deployment_request", new_callable=AsyncMock)
@patch("resource_processor.send_status", new_callable=AsyncMock)
@patch("resource_processor.run_template", new_callable=AsyncMock)
@patch("resource_processor.dequeue_deployment_request", new_callable=AsyncMock)
async def test_receive_message_processes_a_claimed_job_successfully(
    mock_dequeue, mock_run_template, mock_send_status, mock_complete, app_config
):
    job_payload = {
        "id": "resource-1", "operationId": "op-1", "stepId": "step-1",
        "action": "install", "name": "opentre-workspace-base", "version": "1.0.0",
        "parameters": {},
    }
    mock_dequeue.return_value = {"id": "job-1", "payload": job_payload}
    mock_run_template.return_value = resource_processor.RunTemplateResult(success=True, message="done", outputs=[])

    await receive_message(pool=MagicMock(), config=app_config, keep_running=_run_once())

    assert mock_send_status.call_args_list[0].args[2] == statuses.in_progress_status_for("install")
    assert mock_send_status.call_args_list[1].args[2] == statuses.complete_status_for("install", True)
    mock_complete.assert_awaited_once()
    assert mock_complete.call_args.args[1] == "job-1"
    assert mock_complete.call_args.args[2] is True


@patch("resource_processor.complete_deployment_request", new_callable=AsyncMock)
@patch("resource_processor.send_status", new_callable=AsyncMock)
@patch("resource_processor.run_template", new_callable=AsyncMock)
@patch("resource_processor.dequeue_deployment_request", new_callable=AsyncMock)
async def test_receive_message_marks_job_failed_when_template_run_fails(
    mock_dequeue, mock_run_template, mock_send_status, mock_complete, app_config
):
    job_payload = {
        "id": "resource-1", "operationId": "op-1", "stepId": "step-1",
        "action": "install", "name": "opentre-workspace-base", "version": "1.0.0",
        "parameters": {},
    }
    mock_dequeue.return_value = {"id": "job-1", "payload": job_payload}
    mock_run_template.return_value = resource_processor.RunTemplateResult(success=False, message="it broke", outputs=[])

    await receive_message(pool=MagicMock(), config=app_config, keep_running=_run_once())

    assert mock_send_status.call_args_list[1].args[2] == statuses.complete_status_for("install", False)
    assert mock_complete.call_args.args[2] is False


@patch("resource_processor.asyncio.sleep", new_callable=AsyncMock)
async def test_receive_message_heartbeat_logs_once_a_minute(mock_sleep, app_config):
    keep_running = Mock(side_effect=[True, True, False])

    with patch("resource_processor.dequeue_deployment_request", new_callable=AsyncMock) as mock_dequeue, \
            patch("resource_processor.time") as mock_time, \
            patch("resource_processor.logger") as mock_logger:
        mock_dequeue.return_value = None
        mock_time.time.side_effect = [0, 61]  # last_heartbeat starts at 0; second poll crosses the 60s mark

        await receive_message(pool=MagicMock(), config=app_config, keep_running=keep_running)

    heartbeat_calls = [c for c in mock_logger.info.call_args_list if "heartbeat" in c.args[0]]
    assert len(heartbeat_calls) == 1


# ── runner ───────────────────────────────────────────────────────────────────

@patch("resource_processor.receive_message", new_callable=AsyncMock)
@patch("resource_processor.AsyncConnectionPool")
@patch("resource_processor.get_postgres_token_async", new_callable=AsyncMock, return_value="fake-token")
async def test_runner_opens_pool_with_expected_conninfo_and_closes_it(mock_token, mock_pool_cls, mock_receive_message, app_config):
    pool_mock = mock_pool_cls.return_value
    pool_mock.open = AsyncMock()
    pool_mock.close = AsyncMock()

    await runner(0, app_config)

    _, kwargs = mock_pool_cls.call_args
    assert kwargs["conninfo"] == (
        f"host={app_config.postgres_fqdn} port=5432 dbname={app_config.postgres_db_name} "
        f"user={app_config.postgres_user} sslmode=require"
    )
    assert kwargs["min_size"] == 1
    assert kwargs["max_size"] == 2
    assert kwargs["open"] is False

    pool_mock.open.assert_awaited_once()
    mock_receive_message.assert_awaited_once_with(pool_mock, app_config)
    pool_mock.close.assert_awaited_once()

    connection_kwargs = await kwargs["kwargs"]()
    assert connection_kwargs["password"] == "fake-token"


@patch("resource_processor.receive_message", new_callable=AsyncMock)
@patch("resource_processor.AsyncConnectionPool")
async def test_runner_closes_pool_even_if_receive_message_raises(mock_pool_cls, mock_receive_message, app_config):
    pool_mock = mock_pool_cls.return_value
    pool_mock.open = AsyncMock()
    pool_mock.close = AsyncMock()
    mock_receive_message.side_effect = Exception("boom")

    with pytest.raises(Exception, match="boom"):
        await runner(0, app_config)

    pool_mock.close.assert_awaited_once()


# ── check_runners ────────────────────────────────────────────────────────────

@patch("resource_processor.asyncio.sleep", new_callable=AsyncMock)
async def test_check_runners_kills_httpserver_when_all_processes_have_died(_):
    dead_process = Mock()
    dead_process.is_alive.return_value = False
    httpserver_mock = Mock()

    await check_runners([dead_process], httpserver_mock, keep_running=_run_once())

    httpserver_mock.kill.assert_called_once()


@patch("resource_processor.asyncio.sleep", new_callable=AsyncMock)
async def test_check_runners_leaves_httpserver_running_if_any_process_alive(_):
    alive_process = Mock()
    alive_process.is_alive.return_value = True
    dead_process = Mock()
    dead_process.is_alive.return_value = False
    httpserver_mock = Mock()

    await check_runners([alive_process, dead_process], httpserver_mock, keep_running=_run_once())

    httpserver_mock.kill.assert_not_called()
