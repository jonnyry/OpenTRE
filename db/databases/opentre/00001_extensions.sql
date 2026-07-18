-- 00001_extensions.sql

-- migrate:up

create extension pgcrypto;
create extension pg_trgm;
create extension pg_stat_statements;

-- migrate:down
