from typing import Tuple
import psycopg
from azure.servicebus.aio import ServiceBusClient
from azure.mgmt.compute.aio import ComputeManagementClient
from azure.servicebus.exceptions import ServiceBusConnectionError, ServiceBusAuthenticationError
from api.dependencies.database import Database
from core.config import POSTGRES_SCHEMA, DB_RESOURCES_TABLE

from core import config
from models.schemas.status import StatusEnum
from resources import strings
from services.logging import logger


async def create_state_store_status() -> Tuple[StatusEnum, str]:
    status = StatusEnum.ok
    message = ""
    try:
        pool = await Database().get_pool()
        async with pool.connection() as conn:
            async with conn.cursor() as cur:
                await cur.execute(f"SELECT 1 FROM {POSTGRES_SCHEMA}.{DB_RESOURCES_TABLE} LIMIT 1")
                await cur.fetchone()
    except (psycopg.errors.InvalidAuthorizationSpecification, psycopg.errors.InvalidPassword):
        status = StatusEnum.not_ok
        message = strings.STATE_STORE_ENDPOINT_NOT_ACCESSIBLE
    except psycopg.OperationalError:
        status = StatusEnum.not_ok
        message = strings.STATE_STORE_ENDPOINT_NOT_RESPONDING
    except Exception:
        logger.exception("Failed to query state store status")
        status = StatusEnum.not_ok
        message = strings.UNSPECIFIED_ERROR
    return status, message


async def create_service_bus_status(credential) -> Tuple[StatusEnum, str]:
    status = StatusEnum.ok
    message = ""
    try:
        service_bus_client = ServiceBusClient(config.SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE, credential, retry_total=0)
        async with service_bus_client:
            receiver = service_bus_client.get_queue_receiver(queue_name=config.SERVICE_BUS_STEP_RESULT_QUEUE)
            async with receiver:
                pass
    except ServiceBusConnectionError:
        logger.exception("Service Bus connection error")
        status = StatusEnum.not_ok
        message = strings.SERVICE_BUS_NOT_RESPONDING
    except ServiceBusAuthenticationError:
        logger.exception("Service Bus authentication error")
        status = StatusEnum.not_ok
        message = strings.SERVICE_BUS_AUTHENTICATION_ERROR
    except Exception:
        logger.exception("Failed to query service bus status")
        status = StatusEnum.not_ok
        message = strings.UNSPECIFIED_ERROR
    return status, message


async def create_resource_processor_status(credential) -> Tuple[StatusEnum, str]:
    status = StatusEnum.ok
    message = ""
    try:
        vmss_name = config.RESOURCE_PROCESSOR_VMSS_NAME
        compute_client = ComputeManagementClient(credential=credential,
                                                 subscription_id=config.SUBSCRIPTION_ID,
                                                 base_url=config.RESOURCE_MANAGER_ENDPOINT,
                                                 credential_scopes=config.CREDENTIAL_SCOPES)
        vmss_list = compute_client.virtual_machine_scale_set_vms.list(config.RESOURCE_GROUP_NAME, vmss_name)
        async for vm in vmss_list:
            instance_view = await compute_client.virtual_machine_scale_set_vms.get_instance_view(config.RESOURCE_GROUP_NAME, vmss_name, vm.instance_id)
            health_status = instance_view.vm_health.status.code
            if health_status != strings.RESOURCE_PROCESSOR_HEALTHY_MESSAGE:
                status = StatusEnum.not_ok
                message = strings.RESOURCE_PROCESSOR_GENERAL_ERROR_MESSAGE

    except Exception:
        logger.exception("Failed to query resource processor status")
        status = StatusEnum.not_ok
        message = strings.UNSPECIFIED_ERROR
    return status, message
