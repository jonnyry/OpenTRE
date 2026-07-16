-- 00002_schema.sql

-- migrate:up

CREATE SCHEMA opentre;

CREATE TABLE opentre.resources (
    id    TEXT  PRIMARY KEY,
    data  JSONB NOT NULL,
    etag  TEXT  NOT NULL DEFAULT gen_random_uuid()::text
);

CREATE INDEX ix_resources_resourcetype
    ON opentre.resources ((data ->> 'resourceType'));
CREATE INDEX ix_resources_deploymentstatus
    ON opentre.resources ((data ->> 'deploymentStatus'));
CREATE INDEX ix_resources_templatename
    ON opentre.resources ((data ->> 'templateName'));
CREATE INDEX ix_resources_workspaceid
    ON opentre.resources ((data ->> 'workspaceId'));
CREATE INDEX ix_resources_parentworkspaceserviceid
    ON opentre.resources ((data ->> 'parentWorkspaceServiceId'));
CREATE INDEX ix_resources_resourcepath_trgm
    ON opentre.resources USING gin ((data ->> 'resourcePath') gin_trgm_ops);

CREATE TABLE opentre.resource_templates (
    id    TEXT  PRIMARY KEY,
    data  JSONB NOT NULL,
    etag  TEXT  NOT NULL DEFAULT gen_random_uuid()::text
);

CREATE INDEX ix_resource_templates_resourcetype
    ON opentre.resource_templates ((data ->> 'resourceType'));
CREATE INDEX ix_resource_templates_name
    ON opentre.resource_templates ((data ->> 'name'));
CREATE INDEX ix_resource_templates_type_name_current
    ON opentre.resource_templates ((data ->> 'resourceType'), (data ->> 'name'), (data ->> 'current'));

CREATE TABLE opentre.resource_history (
    id    TEXT  PRIMARY KEY,
    data  JSONB NOT NULL,
    etag  TEXT  NOT NULL DEFAULT gen_random_uuid()::text
);

CREATE INDEX ix_resource_history_resourceid
    ON opentre.resource_history ((data ->> 'resourceId'));

CREATE TABLE opentre.operations (
    id    TEXT  PRIMARY KEY,
    data  JSONB NOT NULL,
    etag  TEXT  NOT NULL DEFAULT gen_random_uuid()::text
);

CREATE INDEX ix_operations_resourceid
    ON opentre.operations ((data ->> 'resourceId'));
CREATE INDEX ix_operations_data_gin
    ON opentre.operations USING gin (data jsonb_path_ops);

CREATE TABLE opentre.requests (
    id    TEXT  PRIMARY KEY,
    data  JSONB NOT NULL,
    etag  TEXT  NOT NULL DEFAULT gen_random_uuid()::text
);

CREATE INDEX ix_requests_workspaceid
    ON opentre.requests ((data ->> 'workspaceId'));
CREATE INDEX ix_requests_status
    ON opentre.requests ((data ->> 'status'));
CREATE INDEX ix_requests_type
    ON opentre.requests ((data ->> 'type'));
CREATE INDEX ix_requests_createdby_id
    ON opentre.requests ((data #>> '{createdBy,id}'));

-- migrate:down
