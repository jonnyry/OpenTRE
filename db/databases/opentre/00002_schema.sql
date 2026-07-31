-- 00002_schema.sql

-- migrate:up

create schema opentre;

create table opentre.resources
(
    id    text  primary key,
    data  jsonb not null,
    etag  text  not null default gen_random_uuid()::text
);

create index ix_resources_resourcetype
    on opentre.resources ((data ->> 'resourceType'));
create index ix_resources_deploymentstatus
    on opentre.resources ((data ->> 'deploymentStatus'));
create index ix_resources_templatename
    on opentre.resources ((data ->> 'templateName'));
create index ix_resources_workspaceid
    on opentre.resources ((data ->> 'workspaceId'));
create index ix_resources_parentworkspaceserviceid
    on opentre.resources ((data ->> 'parentWorkspaceServiceId'));
create index ix_resources_resourcepath_trgm
    on opentre.resources using gin ((data ->> 'resourcePath') gin_trgm_ops);

create table opentre.resource_templates
(
    id    text  primary key,
    data  jsonb not null,
    etag  text  not null default gen_random_uuid()::text
);

create index ix_resource_templates_resourcetype
    on opentre.resource_templates ((data ->> 'resourceType'));
create index ix_resource_templates_name
    on opentre.resource_templates ((data ->> 'name'));
create index ix_resource_templates_type_name_current
    on opentre.resource_templates ((data ->> 'resourceType'), (data ->> 'name'), (data ->> 'current'));

create table opentre.resource_history
(
    id    text  primary key,
    data  jsonb not null,
    etag  text  not null default gen_random_uuid()::text
);

create index ix_resource_history_resourceid
    on opentre.resource_history ((data ->> 'resourceId'));

create table opentre.operations
(
    id    text  primary key,
    data  jsonb not null,
    etag  text  not null default gen_random_uuid()::text
);

create index ix_operations_resourceid
    on opentre.operations ((data ->> 'resourceId'));
create index ix_operations_data_gin
    on opentre.operations using gin (data jsonb_path_ops);

create table opentre.requests
(
    id    text  primary key,
    data  jsonb not null,
    etag  text  not null default gen_random_uuid()::text
);

create index ix_requests_workspaceid
    on opentre.requests ((data ->> 'workspaceId'));
create index ix_requests_status
    on opentre.requests ((data ->> 'status'));
create index ix_requests_type
    on opentre.requests ((data ->> 'type'));
create index ix_requests_createdby_id
    on opentre.requests ((data #>> '{createdBy,id}'));

-- migrate:down
