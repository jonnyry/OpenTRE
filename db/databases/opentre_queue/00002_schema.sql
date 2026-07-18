-- 00002_schema.sql

-- migrate:up

create schema queue;

create table queue.deployment_requests
(
    id              uuid        primary key default gen_random_uuid(),
    resource_id     uuid        not null,
    operation_id    uuid        not null,
    step_id         text        not null,
    action          text        not null,
    payload         jsonb       not null,
    status          text        not null default 'pending'
                                 check (status in ('pending', 'processing', 'done', 'failed')),
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz not null default now(),
    updated_at      timestamptz not null default now()
);

create index ix_deployment_requests_pending
    on queue.deployment_requests (created_at)
    where status = 'pending';
create index ix_deployment_requests_processing
    on queue.deployment_requests (resource_id)
    where status = 'processing';

create table queue.deployment_statuses
(
    id              uuid        primary key default gen_random_uuid(),
    operation_id    uuid        not null,
    step_id         text        not null,
    resource_id     uuid        not null,
    status          text        not null,
    message         text,
    outputs         jsonb,
    consumed        boolean     not null default false,
    locked_by       text,
    lock_expires_at timestamptz,
    created_at      timestamptz not null default now()
);

create index ix_deployment_statuses_pending
    on queue.deployment_statuses (created_at)
    where consumed = false;
create index ix_deployment_statuses_locked
    on queue.deployment_statuses (operation_id)
    where consumed = false and locked_by is not null;

-- migrate:down
