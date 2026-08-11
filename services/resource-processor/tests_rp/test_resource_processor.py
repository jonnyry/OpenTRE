from unittest.mock import AsyncMock, MagicMock, Mock, patch

import pytest
import resource_processor
from models import statuses
from resource_processor import check_runners, receive_message, runner

pytestmark = pytest.mark.asyncio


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
@patch("resource_processor.send_deployment_status", new_callable=AsyncMock)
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
@patch("resource_processor.send_deployment_status", new_callable=AsyncMock)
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
@patch("resource_processor.create_pool")
async def test_runner_opens_pool_and_closes_it(mock_create_pool, mock_receive_message, app_config):
    pool_mock = mock_create_pool.return_value
    pool_mock.open = AsyncMock()
    pool_mock.close = AsyncMock()

    await runner(0, app_config)

    mock_create_pool.assert_called_once_with(app_config)
    pool_mock.open.assert_awaited_once()
    mock_receive_message.assert_awaited_once_with(pool_mock, app_config)
    pool_mock.close.assert_awaited_once()


@patch("resource_processor.receive_message", new_callable=AsyncMock)
@patch("resource_processor.create_pool")
async def test_runner_closes_pool_even_if_receive_message_raises(mock_create_pool, mock_receive_message, app_config):
    pool_mock = mock_create_pool.return_value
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
