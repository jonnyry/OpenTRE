-- 00003_permissions.sql

-- migrate:up

grant connect on database "${OPENTRE_DB_NAME}" to "${API_IDENTITY_NAME}";

grant usage on schema public to "${API_IDENTITY_NAME}";
grant select on table public.schema_migrations to "${API_IDENTITY_NAME}";

grant usage on schema opentre to "${API_IDENTITY_NAME}";
grant select, insert, update, delete on all tables in schema opentre to "${API_IDENTITY_NAME}";

alter default privileges in schema opentre
    grant select, insert, update, delete on tables to "${API_IDENTITY_NAME}";

-- migrate:down
