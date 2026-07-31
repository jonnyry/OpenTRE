import asyncio
from unittest.mock import AsyncMock, MagicMock
import psycopg
import pytest
from azure.core.exceptions import ServiceRequestError
from mock import patch
from models.schemas.status import StatusEnum
from resources import strings
from services import health_checker

pytestmark = pytest.mark.asyncio


def _mock_pool(fetchone_result=None, execute_side_effect=None):
    cursor_mock = MagicMock()
    cursor_mock.__aenter__ = AsyncMock(return_value=cursor_mock)
    cursor_mock.__aexit__ = AsyncMock(return_value=False)
    cursor_mock.execute = AsyncMock(side_effect=execute_side_effect)
    cursor_mock.fetchone = AsyncMock(return_value=fetchone_result)

    conn_mock = MagicMock()
    conn_mock.__aenter__ = AsyncMock(return_value=conn_mock)
    conn_mock.__aexit__ = AsyncMock(return_value=False)
    conn_mock.cursor = MagicMock(return_value=cursor_mock)

    pool_mock = MagicMock()
    pool_mock.connection = MagicMock(return_value=conn_mock)
    return pool_mock


@patch("api.dependencies.database.Database.get_pool")
async def test_get_state_store_status_responding(get_pool_mock) -> None:
    get_pool_mock.return_value = _mock_pool()
    status, message = await health_checker.create_state_store_status()

    assert status == StatusEnum.ok
    assert message == ""


@patch("api.dependencies.database.Database.get_pool")
async def test_get_state_store_status_not_responding(get_pool_mock) -> None:
    get_pool_mock.side_effect = psycopg.OperationalError("some message")
    status, message = await health_checker.create_state_store_status()

    assert status == StatusEnum.not_ok
    assert message == strings.STATE_STORE_ENDPOINT_NOT_RESPONDING


@patch("api.dependencies.database.Database.get_pool")
async def test_get_state_store_status_other_exception(get_pool_mock) -> None:
    get_pool_mock.side_effect = Exception()
    status, message = await health_checker.create_state_store_status()

    assert status == StatusEnum.not_ok
    assert message == strings.UNSPECIFIED_ERROR


@patch("core.credentials.get_credential_async_context")
@patch("services.health_checker.QueueClient")
async def test_get_airlock_queue_status_responding(queue_client_mock, get_credential_async_context) -> None:
    get_credential_async_context.return_value = AsyncMock()
    queue_client_instance = queue_client_mock.return_value
    queue_client_instance.__aenter__ = AsyncMock(return_value=queue_client_instance)
    queue_client_instance.__aexit__ = AsyncMock(return_value=False)
    queue_client_instance.get_queue_properties = AsyncMock()

    status, message = await health_checker.create_airlock_queue_status(get_credential_async_context)

    assert status == StatusEnum.ok
    assert message == ""


@patch("core.credentials.get_credential_async_context")
@patch("services.health_checker.QueueClient")
async def test_get_airlock_queue_status_not_responding(queue_client_mock, get_credential_async_context) -> None:
    get_credential_async_context.return_value = AsyncMock()
    queue_client_mock.return_value = None
    queue_client_mock.side_effect = ServiceRequestError(message="some message")
    status, message = await health_checker.create_airlock_queue_status(get_credential_async_context)

    assert status == StatusEnum.not_ok
    assert message == strings.AIRLOCK_QUEUE_NOT_RESPONDING


@patch("core.credentials.get_credential_async_context")
@patch("services.health_checker.QueueClient")
async def test_get_airlock_queue_status_other_exception(queue_client_mock, get_credential_async_context) -> None:
    get_credential_async_context.return_value = AsyncMock()
    queue_client_mock.return_value = None
    queue_client_mock.side_effect = Exception()
    status, message = await health_checker.create_airlock_queue_status(get_credential_async_context)

    assert status == StatusEnum.not_ok
    assert message == strings.UNSPECIFIED_ERROR


@patch("core.credentials.get_credential_async_context")
@patch("services.health_checker.ComputeManagementClient")
async def test_get_resource_processor_status_healthy(resource_processor_client_mock, get_credential_async_context) -> None:
    get_credential_async_context.return_value = AsyncMock()
    resource_processor_client_mock().virtual_machine_scale_set_vms.return_value = AsyncMock()
    vm_mock = MagicMock()
    vm_mock.instance_id = 'mocked_id'
    resource_processor_client_mock().virtual_machine_scale_set_vms.list.return_value = AsyncIterator([vm_mock])

    instance_view_mock = MagicMock()
    instance_view_mock.vm_health.status.code = strings.RESOURCE_PROCESSOR_HEALTHY_MESSAGE
    awaited_mock = asyncio.Future()
    awaited_mock.set_result(instance_view_mock)
    resource_processor_client_mock().virtual_machine_scale_set_vms.get_instance_view.return_value = awaited_mock

    status, message = await health_checker.create_resource_processor_status(get_credential_async_context)

    assert status == StatusEnum.ok
    assert message == ""


@patch("core.credentials.get_credential_async_context")
@patch("services.health_checker.ComputeManagementClient", return_value=MagicMock())
async def test_get_resource_processor_status_not_healthy(resource_processor_client_mock, get_credential_async_context) -> None:
    get_credential_async_context.return_value = AsyncMock()

    resource_processor_client_mock().virtual_machine_scale_set_vms.return_value = AsyncMock()
    vm_mock = MagicMock()
    vm_mock.instance_id = 'mocked_id'
    resource_processor_client_mock().virtual_machine_scale_set_vms.list.return_value = AsyncIterator([vm_mock])

    instance_view_mock = MagicMock()
    instance_view_mock.vm_health.status.code = "Unhealthy"
    awaited_mock = asyncio.Future()
    awaited_mock.set_result(instance_view_mock)
    resource_processor_client_mock().virtual_machine_scale_set_vms.get_instance_view.return_value = awaited_mock

    status, message = await health_checker.create_resource_processor_status(get_credential_async_context)

    assert status == StatusEnum.not_ok
    assert message == strings.RESOURCE_PROCESSOR_GENERAL_ERROR_MESSAGE


@patch("core.credentials.get_credential_async_context")
@patch("services.health_checker.ComputeManagementClient")
async def test_get_resource_processor_status_other_exception(resource_processor_client_mock, get_credential_async_context) -> None:
    get_credential_async_context.return_value = AsyncMock()
    resource_processor_client_mock.return_value = None
    resource_processor_client_mock.side_effect = Exception()
    status, message = await health_checker.create_resource_processor_status(get_credential_async_context)

    assert status == StatusEnum.not_ok
    assert message == strings.UNSPECIFIED_ERROR


class AsyncIterator:
    def __init__(self, seq):
        self.iter = iter(seq)

    def __aiter__(self):
        return self

    async def __anext__(self):
        try:
            return next(self.iter)
        except StopIteration:
            raise StopAsyncIteration
