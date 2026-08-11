import copy
from unittest.mock import MagicMock, ANY
from pydantic import TypeAdapter
import pytest
import uuid

from mock import AsyncMock, patch
from tests_ma.test_api.test_routes.test_resource_helpers import FAKE_CREATE_TIMESTAMP, FAKE_UPDATE_TIMESTAMP
from tests_ma.test_queues.queue_pool_mock import FakePool
from models.domain.request_action import RequestAction
from models.domain.resource import ResourceType

from db.errors import EntityDoesNotExist
from models.domain.workspace import Workspace
from models.domain.operation import DeploymentStatusUpdateMessage, Operation, OperationStep, Status
from resources import strings
from queues.deployment_status_updater import DeploymentStatusUpdater, _FALLBACK_POLL_SECONDS


pytestmark = pytest.mark.asyncio

OPERATION_ID = "0000c8e7-5c42-4fcb-a7fd-294cfc27aa76"
# the queue.deployment_statuses row's own primary key - distinct from resource_id. process_message()
# logs this on both the success and failure paths, so every test row needs one even though these
# tests don't assert on it directly.
ROW_ID = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"

# rows that fail pydantic validation once queue.dequeue_deployment_statuses() returns them -
# operation_id/resource_id are real uuid columns so they can't be malformed in practice, but
# nothing constrains the free-text status column, so a garbled value here is the realistic
# "bad data" case for this transport (there's no raw-JSON parsing step left to fail instead).
malformed_rows = [
    {"id": ROW_ID, "operation_id": OPERATION_ID, "step_id": "random-uuid", "resource_id": "59b5c8e7-5c42-4fcb-a7fd-294cfc27aa76", "status": "not-a-real-status", "message": "test", "outputs": []},
    {"id": ROW_ID, "operation_id": "not-a-uuid", "step_id": "random-uuid", "resource_id": "59b5c8e7-5c42-4fcb-a7fd-294cfc27aa76", "status": Status.Deployed, "message": "test", "outputs": []},
]

test_row = {
    "id": ROW_ID,
    "operation_id": OPERATION_ID,
    "step_id": "random-uuid",
    "resource_id": "59b5c8e7-5c42-4fcb-a7fd-294cfc27aa76",
    "status": Status.Deployed,
    "message": "test message",
    "outputs": []
}

test_row_with_outputs = {
    "id": ROW_ID,
    "operation_id": OPERATION_ID,
    "step_id": "random-uuid",
    "resource_id": "59b5c8e7-5c42-4fcb-a7fd-294cfc27aa76",
    "status": Status.Deployed,
    "message": "test message",
    "outputs": [
        {"Name": "string1", "Value": "value1", "Type": "string"},
        {"Name": "string2", "Value": "\"value2\"", "Type": "string"},
        {"Name": "boolean1", "Value": "True", "Type": "boolean"},
        {"Name": "boolean2", "Value": "true", "Type": "boolean"},
        {"Name": "boolean3", "Value": "\"true\"", "Type": "boolean"},
        {"Name": "boolean4", "Value": True, "Type": "boolean"},
        {"Name": "boolean5", "Value": False, "Type": "boolean"},
        {"Name": "list1", "Value": "['one', 'two']", "Type": "string"},
        {"Name": "list2", "Value": ['one', 'two'], "Type": "string"}
    ]
}

test_row_multi_step_1_complete = {
    "id": ROW_ID,
    "operation_id": OPERATION_ID,
    "step_id": "random-uuid-1",
    "resource_id": "59b5c8e7-5c42-4fcb-a7fd-294cfc27aa76",
    "status": Status.Updated,
    "message": "upgrade succeeded",
    "outputs": []
}

test_row_multi_step_3_complete = {
    "id": ROW_ID,
    "operation_id": OPERATION_ID,
    "step_id": "random-uuid-3",
    "resource_id": "59b5c8e7-5c42-4fcb-a7fd-294cfc27aa76",
    "status": Status.Updated,
    "message": "upgrade succeeded",
    "outputs": []
}


def create_sample_workspace_object(workspace_id):
    return Workspace(
        id=workspace_id,
        templateName="tre-workspace-base",
        templateVersion="0.1.0",
        etag='',
        properties={},
        resourcePath="test"
    )


def create_sample_operation(resource_id, request_action):
    return Operation(
        id=OPERATION_ID,
        resourceId=resource_id,
        resourcePath=f'/workspaces/{resource_id}',
        resourceVersion=0,
        action=request_action,
        message="test",
        createdWhen=FAKE_CREATE_TIMESTAMP,
        updatedWhen=FAKE_UPDATE_TIMESTAMP,
        steps=[
            OperationStep(
                id="random-uuid",
                templateStepId="main",
                resourceId=resource_id,
                stepTitle=f"main step for {resource_id}",
                resourceTemplateName="workspace-base",
                resourceType=ResourceType.Workspace,
                resourceAction=request_action,
                updatedWhen=FAKE_UPDATE_TIMESTAMP,
                sourceTemplateResourceId=resource_id
            )
        ]
    )


@pytest.mark.parametrize("row", malformed_rows)
@patch('services.logging.logger.exception')
async def test_receiving_malformed_row_logs_error(logging_mock, row):
    status_updater = DeploymentStatusUpdater()
    complete_message = await status_updater.process_message(row)

    # bad row data will fail validation. we don't mark complete=true so it gets requeued and retried
    assert complete_message is False

    # check we logged the error
    error_message = logging_mock.call_args.args[0]
    assert error_message.startswith(strings.DEPLOYMENT_STATUS_MESSAGE_FORMAT_INCORRECT)


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
@patch('services.logging.logger.exception')
async def test_receiving_good_message(logging_mock, resource_repo, operation_repo, _, __):
    expected_workspace = create_sample_workspace_object(test_row["resource_id"])
    resource_repo.return_value.get_resource_dict_by_id.return_value = expected_workspace.model_dump()

    operation = create_sample_operation(test_row["resource_id"], RequestAction.Install)
    operation_repo.return_value.get_operation_by_id.return_value = operation

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(test_row)

    assert complete_message is True
    resource_repo.return_value.get_resource_dict_by_id.assert_called_once_with(uuid.UUID(test_row["resource_id"]))
    resource_repo.return_value.update_item_dict.assert_called_once_with(expected_workspace.model_dump())
    logging_mock.assert_not_called()


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
@patch('services.logging.logger.exception')
async def test_when_updating_non_existent_workspace_error_is_logged(logging_mock, resource_repo, operation_repo, _, __):
    resource_repo.return_value.get_resource_dict_by_id.side_effect = EntityDoesNotExist

    operation = create_sample_operation(test_row["resource_id"], RequestAction.Install)
    operation_repo.return_value.get_operation_by_id.return_value = operation

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(test_row)

    assert complete_message is True
    expected_error_message = strings.DEPLOYMENT_STATUS_ID_NOT_FOUND.format(test_row["resource_id"])
    logging_mock.assert_called_once_with(expected_error_message)


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
@patch('services.logging.logger.exception')
async def test_when_updating_and_state_store_exception(logging_mock, resource_repo, operation_repo, _, __):
    resource_repo.return_value.get_resource_dict_by_id.side_effect = Exception

    operation = create_sample_operation(test_row["resource_id"], RequestAction.Install)
    operation_repo.return_value.get_operation_by_id.return_value = operation

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(test_row)

    logging_mock.assert_called_once_with("Failed to update status")
    assert complete_message is False


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch("queues.deployment_status_updater.get_timestamp", return_value=FAKE_UPDATE_TIMESTAMP)
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
async def test_state_transitions_from_deployed_to_deleted(resource_repo, operations_repo_mock, _, __, ___):
    updated_row = dict(test_row)
    updated_row["status"] = Status.Deleted
    updated_row["message"] = "Has been deleted"

    workspace = create_sample_workspace_object(test_row["resource_id"])
    resource_repo.return_value.get_resource_dict_by_id.return_value = workspace.model_dump()

    operation = create_sample_operation(workspace.id, RequestAction.UnInstall)
    operation.steps[0].status = Status.Deployed
    operations_repo_mock.return_value.get_operation_by_id.return_value = operation

    expected_operation = create_sample_operation(workspace.id, RequestAction.UnInstall)
    expected_operation.steps[0].status = Status.Deleted
    expected_operation.steps[0].message = updated_row["message"]
    expected_operation.status = Status.Deleted
    expected_operation.message = updated_row["message"]

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(updated_row)

    assert complete_message is True
    operations_repo_mock.return_value.update_item.assert_called_once_with(expected_operation)


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
async def test_outputs_are_added_to_resource_item(resource_repo, operations_repo, _, __):
    received_row = dict(test_row_with_outputs)
    received_row["status"] = Status.Deployed

    resource = create_sample_workspace_object(received_row["resource_id"])
    resource.properties = {"exitingName": "exitingValue"}
    resource_repo.return_value.get_resource_dict_by_id.return_value = resource.model_dump()

    new_params = {
        "string1": "value1",
        "string2": "value2",
        "boolean1": True,
        "boolean2": True,
        "boolean3": True,
        "boolean4": True,
        "boolean5": False,
        "list1": "['one', 'two']",
        "list2": ["one", "two"],
    }

    expected_resource = resource
    expected_resource.properties = {**resource.properties, **new_params}

    operation = create_sample_operation(resource.id, RequestAction.UnInstall)
    operations_repo.return_value.get_operation_by_id.return_value = operation

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(received_row)

    assert complete_message is True
    resource_repo.return_value.update_item_dict.assert_called_once_with(expected_resource.model_dump())


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
async def test_properties_dont_change_with_no_outputs(resource_repo, operations_repo, _, __):
    received_row = dict(test_row)
    received_row["status"] = Status.Deployed

    resource = create_sample_workspace_object(received_row["resource_id"])
    resource.properties = {"exitingName": "exitingValue"}
    resource_repo.return_value.get_resource_dict_by_id.return_value = resource.model_dump()

    operation = create_sample_operation(resource.id, RequestAction.UnInstall)
    operations_repo.return_value.get_operation_by_id.return_value = operation

    expected_resource = resource

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(received_row)

    assert complete_message is True
    resource_repo.return_value.update_item_dict.assert_called_once_with(expected_resource.model_dump())


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.update_resource_for_step')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
@patch('queues.helpers.QueueDatabase')
async def test_multi_step_operation_sends_next_step(queue_database_mock, resource_repo, operations_repo, update_resource_for_step, _, __, multi_step_operation, user_resource_multi, basic_shared_service):
    fake_pool = FakePool()
    queue_database_mock.get_pool = AsyncMock(return_value=fake_pool)

    received_row = dict(test_row_multi_step_1_complete)

    # step 1 resource
    resource_repo.return_value.get_resource_dict_by_id.return_value = basic_shared_service.model_dump()

    # step 2 resource
    resource_repo.return_value.get_resource_by_id.return_value = user_resource_multi

    operations_repo.return_value.update_item.return_value = MagicMock(return_value=basic_shared_service)

    # get the multi-step operation and process it
    operations_repo.return_value.get_operation_by_id.return_value = multi_step_operation
    update_resource_for_step.return_value = user_resource_multi

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(received_row)

    assert complete_message is True

    # check the resource is updated as expected
    update_resource_for_step.assert_called_once_with(
        operation_step=ANY,
        resource_repo=ANY,
        resource_template_repo=ANY,
        resource_history_repo=ANY,
        root_resource=ANY,
        step_resource=ANY,
        resource_to_update_id=multi_step_operation.steps[1].resourceId,
        primary_action=ANY,
        user=ANY)
    resource_repo.return_value.get_resource_by_id.assert_called_with(multi_step_operation.resourceId)

    # check the operation is updated as expected
    expected_operation = copy.deepcopy(multi_step_operation)
    expected_operation.status = Status.PipelineRunning
    expected_operation.message = "Multi step pipeline running. See steps for details."
    expected_operation.steps[0].status = Status.Updated
    expected_operation.steps[0].message = "upgrade succeeded"
    operations_repo.return_value.update_item.assert_called_once_with(expected_operation)

    # check it enqueued the next step
    fake_pool.cursor.execute.assert_called_once()
    assert "enqueue_deployment_request" in fake_pool.cursor.execute.call_args.args[0]


@patch('queues.deployment_status_updater.ResourceHistoryRepository.create')
@patch('queues.deployment_status_updater.ResourceTemplateRepository.create')
@patch('queues.deployment_status_updater.OperationRepository.create')
@patch('queues.deployment_status_updater.ResourceRepository.create')
@patch('queues.helpers.QueueDatabase')
async def test_multi_step_operation_ends_at_last_step(queue_database_mock, resource_repo, operations_repo, _, __, multi_step_operation, user_resource_multi, basic_shared_service):
    fake_pool = FakePool()
    queue_database_mock.get_pool = AsyncMock(return_value=fake_pool)

    received_row = dict(test_row_multi_step_3_complete)

    # step 2 resource
    resource_repo.return_value.get_resource_dict_by_id.return_value = user_resource_multi.model_dump()

    # step 3 resource
    resource_repo.return_value.get_resource_by_id.return_value = basic_shared_service

    operations_repo.return_value.update_item.return_value = MagicMock(return_value=user_resource_multi)

    # get the multi-step operation and process it
    # simulate what the op would look like after step 2
    in_flight_op = copy.deepcopy(multi_step_operation)
    in_flight_op.status = Status.PipelineRunning
    in_flight_op.message = "Multi step pipeline running. See steps for details."
    in_flight_op.steps[0].status = Status.Updated
    in_flight_op.steps[0].message = "upgrade succeeded"
    in_flight_op.steps[1].status = Status.Deployed
    in_flight_op.steps[1].message = "install succeeded"
    in_flight_op.steps[2].status = Status.Updating

    operations_repo.return_value.get_operation_by_id.return_value = in_flight_op

    status_updater = DeploymentStatusUpdater()
    await status_updater.init_repos()
    complete_message = await status_updater.process_message(received_row)
    assert complete_message is True

    # check the operation is updated as expected - both step and overall status
    expected_operation = copy.deepcopy(in_flight_op)
    expected_operation.status = Status.Deployed
    expected_operation.message = "Multi step pipeline completed successfully"
    expected_operation.steps[2].status = Status.Updated
    expected_operation.steps[2].message = "upgrade succeeded"
    operations_repo.return_value.update_item.assert_called_once_with(expected_operation)

    # check it did _not_ enqueue another step
    fake_pool.cursor.execute.assert_not_called()


async def test_convert_outputs_to_dict():
    # Test case 1: Empty list of outputs
    outputs_list = []
    expected_result = {}

    status_updater = DeploymentStatusUpdater()
    assert status_updater.convert_outputs_to_dict(outputs_list) == expected_result

    # Test case 2: List of outputs with mixed types
    deployment_status_update_message = TypeAdapter(DeploymentStatusUpdateMessage).validate_python({
        "operationId": test_row_with_outputs["operation_id"],
        "stepId": test_row_with_outputs["step_id"],
        "id": test_row_with_outputs["resource_id"],
        "status": test_row_with_outputs["status"],
        "message": test_row_with_outputs["message"],
        "outputs": test_row_with_outputs["outputs"],
    })

    expected_result = {
        'string1': 'value1',
        'string2': 'value2',
        'boolean1': True,
        'boolean2': True,
        'boolean3': True,
        'boolean4': True,
        'boolean5': False,
        'list1': "['one', 'two']",
        'list2': ['one', 'two']
    }
    assert status_updater.convert_outputs_to_dict(deployment_status_update_message.outputs) == expected_result


class StopLoop(BaseException):
    """Raised by a mocked wait-point (asyncio.sleep or the listen connection's notifies())
    to break receive_messages()'s `while True` after the iteration(s) under test, so
    assertions can run without the loop running forever. Deliberately does NOT subclass
    Exception - receive_messages() has a broad `except Exception` that would otherwise
    swallow it and keep looping with a real (unmocked) sleep instead of propagating out."""


class FakeListenConnection:
    def __init__(self):
        self.closed = False
        self.notifies = MagicMock(side_effect=StopLoop)

    async def close(self):
        self.closed = True


@patch('queues.deployment_status_updater.QueueDatabase')
@patch.object(DeploymentStatusUpdater, '_open_listen_connection')
async def test_receive_messages_waits_on_notify_when_no_rows(open_listen_mock, queue_db_mock):
    # FakePool's cursor.fetchall defaults to returning [] - no rows to process.
    fake_pool = FakePool()
    queue_db_mock.get_pool = AsyncMock(return_value=fake_pool)
    listen_conn = FakeListenConnection()
    open_listen_mock.return_value = listen_conn

    status_updater = DeploymentStatusUpdater()

    with pytest.raises(StopLoop):
        await status_updater.receive_messages()

    open_listen_mock.assert_called_once()
    listen_conn.notifies.assert_called_once_with(timeout=_FALLBACK_POLL_SECONDS, stop_after=1)


@patch('queues.deployment_status_updater.QueueDatabase')
@patch.object(DeploymentStatusUpdater, '_open_listen_connection')
@patch.object(DeploymentStatusUpdater, 'process_message', new_callable=AsyncMock)
async def test_receive_messages_does_not_wait_on_notify_when_rows_found(process_message_mock, open_listen_mock, queue_db_mock):
    fake_pool = FakePool()
    # one row on the first poll, then empty - so the loop reaches the notify-wait afterwards
    fake_pool.cursor.fetchall = AsyncMock(side_effect=[[test_row], []])
    queue_db_mock.get_pool = AsyncMock(return_value=fake_pool)
    process_message_mock.return_value = True

    listen_conn = FakeListenConnection()
    open_listen_mock.return_value = listen_conn

    status_updater = DeploymentStatusUpdater()

    with pytest.raises(StopLoop):
        await status_updater.receive_messages()

    process_message_mock.assert_awaited_once_with(test_row)
    # only called once the row batch ran dry on the second poll, not before processing it
    listen_conn.notifies.assert_called_once()


@patch('queues.deployment_status_updater.QueueDatabase')
@patch.object(DeploymentStatusUpdater, '_open_listen_connection')
async def test_receive_messages_closes_listen_connection_on_error(open_listen_mock, queue_db_mock):
    fake_pool = FakePool()
    fake_pool.cursor.execute = AsyncMock(side_effect=Exception("boom"))
    queue_db_mock.get_pool = AsyncMock(return_value=fake_pool)

    listen_conn = FakeListenConnection()
    open_listen_mock.return_value = listen_conn

    status_updater = DeploymentStatusUpdater()

    with patch('queues.deployment_status_updater.asyncio.sleep', side_effect=StopLoop):
        with pytest.raises(StopLoop):
            await status_updater.receive_messages()

    assert listen_conn.closed is True
