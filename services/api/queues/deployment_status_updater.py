import asyncio
import json
import uuid
import time

import psycopg
from pydantic import ValidationError, TypeAdapter

from api.routes.resource_helpers import get_timestamp
from api.dependencies.queue_database import QueueDatabase
from core.config import POSTGRES_FQDN, POSTGRES_PORT, OPENTRE_QUEUE_DB_NAME, POSTGRES_USER
from core.credentials import get_postgres_token_async
from models.domain.resource import Output
from db.repositories.resources_history import ResourceHistoryRepository
from models.domain.request_action import RequestAction
from db.repositories.resource_templates import ResourceTemplateRepository
from queues.helpers import send_deployment_message, update_resource_for_step
from db.repositories.operations import OperationRepository
from db.errors import EntityDoesNotExist
from db.repositories.resources import ResourceRepository
from models.domain.operation import DeploymentStatusUpdateMessage, Operation, OperationStep, Status
from resources import strings
from services.logging import logger, tracer

# lock_owner passed to queue.dequeue_deployment_statuses - purely for observability
# (visible in the locked_by column if a claim is ever inspected while stuck).
_LOCK_OWNER = "api-deployment-status-updater"

# queue.enqueue_deployment_status() already calls pg_notify() on this channel on every insert.
# LISTENing for it lets every worker react immediately instead of polling on a tight interval.
_NOTIFY_CHANNEL = "deployment_statuses"

# Safety net only, for a notification that never arrives (fire-and-forget - lost if the LISTEN
# connection was mid-reconnect when it fired). Can be long since LISTEN handles the fast path.
_FALLBACK_POLL_SECONDS = 30


class DeploymentStatusUpdater():
    def __init__(self):
        pass

    async def init_repos(self):
        self.operations_repo = await OperationRepository.create()
        self.resource_repo = await ResourceRepository.create()
        self.resource_template_repo = await ResourceTemplateRepository.create()
        self.resource_history_repo = await ResourceHistoryRepository.create()

    def run(self, *args, **kwargs):
        asyncio.run(self.receive_messages())

    async def _open_listen_connection(self) -> psycopg.AsyncConnection:
        conninfo = (
            f"host={POSTGRES_FQDN} port={POSTGRES_PORT} dbname={OPENTRE_QUEUE_DB_NAME} "
            f"user={POSTGRES_USER} sslmode=require"
        )
        token = await get_postgres_token_async()
        # Dedicated, unpooled connection - LISTEN is a session-level registration, so this
        # can't be a connection borrowed from the shared pool and handed back after use.
        conn = await psycopg.AsyncConnection.connect(conninfo, password=token, autocommit=True)
        await conn.execute(f"LISTEN {_NOTIFY_CHANNEL}")
        return conn

    async def receive_messages(self):
        with tracer.start_as_current_span("deployment_status_receive_messages"):
            last_heartbeat_time = 0
            polling_count = 0
            listen_conn = None

            while True:
                try:
                    current_time = time.time()
                    polling_count += 1
                    # Log a heartbeat message every 60 seconds to show the service is still working
                    if current_time - last_heartbeat_time >= 60:
                        logger.info(f"Queue reader heartbeat: Polled deployment_statuses {polling_count} times in the last minute")
                        last_heartbeat_time = current_time
                        polling_count = 0

                    if listen_conn is None or listen_conn.closed:
                        listen_conn = await self._open_listen_connection()

                    pool = await QueueDatabase.get_pool()
                    async with pool.connection() as conn:
                        async with conn.cursor() as cur:
                            await cur.execute(
                                "SELECT * FROM queue.dequeue_deployment_statuses(p_lock_owner => %(lock_owner)s)",
                                {"lock_owner": _LOCK_OWNER}
                            )
                            rows = await cur.fetchall()

                    if not rows:
                        # Blocks here until either a pg_notify fires (new work enqueued) or
                        # _FALLBACK_POLL_SECONDS elapses, whichever is first, then loops round
                        # to poll again either way.
                        async for _ in listen_conn.notifies(timeout=_FALLBACK_POLL_SECONDS, stop_after=1):
                            pass
                        continue

                    for row in rows:
                        complete_message = await self.process_message(row)

                        async with pool.connection() as conn:
                            async with conn.cursor() as cur:
                                if complete_message:
                                    await cur.execute("SELECT queue.complete_deployment_status(p_id => %(id)s)", {"id": row["id"]})
                                else:
                                    # could have been any kind of transient issue, requeue for an immediate retry
                                    await cur.execute("SELECT queue.requeue_deployment_status(p_id => %(id)s)", {"id": row["id"]})

                except Exception as e:
                    # Catch all other exceptions, log them via .exception to get the stack trace, and retry
                    logger.exception(f"Unknown exception. Will retry - {e}")
                    if listen_conn is not None and not listen_conn.closed:
                        await listen_conn.close()
                    listen_conn = None
                    await asyncio.sleep(2)

    async def process_message(self, row: dict):
        complete_message = False

        with tracer.start_as_current_span("process_message") as current_span:
            try:
                message = TypeAdapter(DeploymentStatusUpdateMessage).validate_python({
                    "operationId": row["operation_id"],
                    "stepId": row["step_id"],
                    "id": row["resource_id"],
                    "status": row["status"],
                    "message": row["message"] or "",
                    "outputs": row["outputs"] or [],
                })

                current_span.set_attribute("step_id", message.stepId)
                current_span.set_attribute("operation_id", message.operationId)
                current_span.set_attribute("status", message.status)

                logger.info(f"Received and parsed status row: {row['id']}")
                complete_message = await self.update_status_in_database(message)
                logger.info(f"Update status in DB for {message.operationId} - {message.status}")
            except ValidationError:
                logger.exception(f"{strings.DEPLOYMENT_STATUS_MESSAGE_FORMAT_INCORRECT}: {row['id']}")
            except Exception:
                logger.exception(f"Exception processing message: {row['id']}")

        return complete_message

    async def update_status_in_database(self, message: DeploymentStatusUpdateMessage):
        """
        Get the operation the message references, and find the step within the operation that is to be updated
        Update the status of the step. If it's a single step operation, copy the status into the operation status. If it's a multi step,
        update the step and set the overall status to "pipeline_deploying".
        If there is another step in the operation after this one, process the substitutions + patch, then enqueue a message to process it.
        """
        result = False

        try:
            # update the op
            operation = await self.operations_repo.get_operation_by_id(str(message.operationId))
            step_to_update = None
            is_last_step = False

            current_step_index = 0
            for i, step in enumerate(operation.steps):
                # TODO more simple condition
                if step.id == message.stepId and step.resourceId == str(message.id):
                    step_to_update = step
                    current_step_index = i
                    if i == (len(operation.steps) - 1):
                        is_last_step = True

            if step_to_update is None:
                raise f"Error finding step {message.stepId} in operation {message.operationId}"

            # update the step status
            step_to_update.status = message.status
            step_to_update.message = message.message
            step_to_update.updatedWhen = get_timestamp()

            # update the overall headline operation status
            await self.update_overall_operation_status(operation, step_to_update, is_last_step)

            # save the operation
            await self.operations_repo.update_item(operation)

            # copy the step status to the resource item, for convenience
            resource_id = uuid.UUID(step_to_update.resourceId)

            resource = await self.resource_repo.get_resource_by_id(resource_id)
            resource.deploymentStatus = step_to_update.status
            await self.resource_repo.update_item(resource)

            # if the step failed, or this queue message is an intermediary ("now deploying..."), return here.
            if not step_to_update.is_success():
                return True

            # update the resource doc to persist any outputs
            resource = await self.resource_repo.get_resource_dict_by_id(resource_id)
            resource_to_persist = self.create_updated_resource_document(resource, message)
            await self.resource_repo.update_item_dict(resource_to_persist)

            # more steps in the op to do?
            if is_last_step is False:
                assert current_step_index < (len(operation.steps) - 1)
                next_step = operation.steps[current_step_index + 1]

                # catch any errors in updating the resource - maybe state store / schema invalid etc, and report them back to the op
                try:
                    # parent resource is always retrieved via the state store, hence it is always with redacted sensitive values
                    parent_resource = await self.resource_repo.get_resource_by_id(next_step.sourceTemplateResourceId)
                    resource_to_send = await update_resource_for_step(
                        operation_step=next_step,
                        resource_repo=self.resource_repo,
                        resource_template_repo=self.resource_template_repo,
                        resource_history_repo=self.resource_history_repo,
                        root_resource=None,
                        step_resource=parent_resource,
                        resource_to_update_id=next_step.resourceId,
                        primary_action=operation.action,
                        user=operation.user)

                    # create + send the message
                    logger.info(f"Sending next step in operation to deployment queue -> step_id: {next_step.templateStepId}, action: {next_step.resourceAction}")
                    content = json.dumps(resource_to_send.get_resource_request_message_payload(operation_id=operation.id, step_id=next_step.id, action=next_step.resourceAction))
                    await send_deployment_message(content=content, correlation_id=operation.id, session_id=resource_to_send.id, action=next_step.resourceAction)
                except Exception as e:
                    logger.exception("Unable to send update for resource in pipeline step")
                    next_step.message = repr(e)
                    next_step.status = Status.UpdatingFailed
                    await self.update_overall_operation_status(operation, next_step, is_last_step)
                    await self.operations_repo.update_item(operation)

            result = True

        except EntityDoesNotExist:
            # Marking as true as this message will never succeed anyways and should be removed from the queue.
            result = True
            logger.exception(strings.DEPLOYMENT_STATUS_ID_NOT_FOUND.format(message.id))
        except Exception:
            logger.exception("Failed to update status")

        return result

    async def update_overall_operation_status(self, operation: Operation, step: OperationStep, is_last_step: bool):
        operation.updatedWhen = get_timestamp()

        # if it's a one step operation, just replicate the status
        if len(operation.steps) == 1:
            operation.status = step.status
            operation.message = step.message
            return

        operation.status = Status.PipelineRunning
        operation.message = "Multi step pipeline running. See steps for details."

        if step.is_failure():
            operation.status = self.get_failure_status_for_action(operation.action)
            operation.message = f"Multi step pipeline failed on step {step.templateStepId}"

            # pipeline failed - update the primary resource (from the main step) as failed too
            main_step = None
            for i, step in enumerate(operation.steps):
                if step.templateStepId == "main":
                    main_step = step
                    break

            if main_step:
                primary_resource = await self.resource_repo.get_resource_by_id(uuid.UUID(main_step.resourceId))
                primary_resource.deploymentStatus = operation.status
                await self.resource_repo.update_item(primary_resource)

        if step.is_success() and is_last_step:
            operation.status = self.get_success_status_for_action(operation.action)
            operation.message = "Multi step pipeline completed successfully"

    def get_success_status_for_action(self, action: RequestAction):
        status = Status.ActionSucceeded

        if action == RequestAction.Install:
            status = Status.Deployed
        elif action == RequestAction.UnInstall:
            status = Status.Deleted
        elif action == RequestAction.Upgrade:
            status = Status.Updated

        return status

    def get_failure_status_for_action(self, action: RequestAction):
        status = Status.ActionFailed

        if action == RequestAction.Install:
            status = Status.DeploymentFailed
        elif action == RequestAction.UnInstall:
            status = Status.DeletingFailed
        elif action == RequestAction.Upgrade:
            status = Status.UpdatingFailed

        return status

    def create_updated_resource_document(self, resource: dict, message: DeploymentStatusUpdateMessage):
        """
        Merge the outputs with the resource document to persist
        """

        # although outputs are likely to be relevant when resources are moving to "deployed" status,
        # lets not limit when we update them and have the resource process make that decision.
        # need to convert porter outputs to dict so boolean values are converted to bools, not strings
        output_dict = self.convert_outputs_to_dict(message.outputs)
        resource["properties"].update(output_dict)

        return resource

    def convert_outputs_to_dict(self, outputs_list: [Output]):
        """
        Convert a list of Porter outputs to a dictionary
        """

        result_dict = {}
        for msg in outputs_list:
            if msg.Value is None:
                continue
            name = msg.Name
            value = msg.Value
            obj_type = msg.Type

            #
            if obj_type == 'string' and isinstance(value, str):
                value = value.strip("'").strip('"')
            elif obj_type == 'boolean' and not isinstance(value, bool):
                if isinstance(value, str):
                    value = value.strip("'").strip('"')
                value = (value.lower() == 'true')

            result_dict[name] = value

        return result_dict
