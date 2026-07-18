-- 00001_extensions.sql

-- migrate:up

create extension pg_cron;
create extension pg_stat_statements;

-- migrate:down
