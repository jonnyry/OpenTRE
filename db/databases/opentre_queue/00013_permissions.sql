-- 00013_permissions.sql

-- migrate:up

grant connect on database "${OPENTRE_QUEUE_DB_NAME}" to "${API_IDENTITY_NAME}";
grant connect on database "${OPENTRE_QUEUE_DB_NAME}" to "${RP_IDENTITY_NAME}";

grant usage on schema public to "${API_IDENTITY_NAME}";
grant usage on schema public to "${RP_IDENTITY_NAME}";
grant select on table public.schema_migrations to "${API_IDENTITY_NAME}";
grant select on table public.schema_migrations to "${RP_IDENTITY_NAME}";

grant usage on schema queue to "${API_IDENTITY_NAME}";
grant usage on schema queue to "${RP_IDENTITY_NAME}";

-- API: producer of requests, consumer of statuses
grant execute on function queue.enqueue_deployment_request  to "${API_IDENTITY_NAME}";
grant execute on function queue.dequeue_deployment_statuses to "${API_IDENTITY_NAME}";
grant execute on function queue.complete_deployment_status  to "${API_IDENTITY_NAME}";
grant execute on function queue.requeue_deployment_status   to "${API_IDENTITY_NAME}";

-- Resource Processor: consumer of requests, producer of statuses
grant execute on function queue.dequeue_deployment_request  to "${RP_IDENTITY_NAME}";
grant execute on function queue.complete_deployment_request to "${RP_IDENTITY_NAME}";
grant execute on function queue.enqueue_deployment_status   to "${RP_IDENTITY_NAME}";

-- migrate:down
