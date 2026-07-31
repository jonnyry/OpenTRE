import asyncio
from fastapi import APIRouter, Request
from core import credentials
from models.schemas.status import HealthCheck, ServiceStatus, StatusEnum
from resources import strings
from services.health_checker import create_resource_processor_status, create_state_store_status, create_airlock_queue_status
from services.logging import logger

router = APIRouter()


@router.get("/health", name=strings.API_GET_HEALTH_STATUS)
async def health_check(request: Request) -> HealthCheck:
    # The health endpoint checks the status of key components of the system.
    # Note that Resource Processor checks incur Azure management calls, so
    # calling this endpoint frequently may result in API throttling.
    async with credentials.get_credential_async_context() as credential:
        state_store, airlock_queue, rp = await asyncio.gather(
            create_state_store_status(),
            create_airlock_queue_status(credential),
            create_resource_processor_status(credential)
        )
    state_store_status, state_store_message = state_store
    airlock_queue_status, airlock_queue_message = airlock_queue
    rp_status, rp_message = rp
    if state_store_status == StatusEnum.not_ok or airlock_queue_status == StatusEnum.not_ok or rp_status == StatusEnum.not_ok:
        logger.error(f'State Store Status: {state_store_status}, message: {state_store_message}')
        logger.error(f'Airlock Queue Status: {airlock_queue_status}, message: {airlock_queue_message}')
        logger.error(f'Resource Processor Status: {rp_status}, message: {rp_message}')

    services = [ServiceStatus(service=strings.STATE_STORE, status=state_store_status, message=state_store_message),
                ServiceStatus(service=strings.AIRLOCK_QUEUE, status=airlock_queue_status, message=airlock_queue_message),
                ServiceStatus(service=strings.RESOURCE_PROCESSOR, status=rp_status, message=rp_message)]

    return HealthCheck(services=services)
