-- 00001_extensions.sql

-- migrate:up

CREATE EXTENSION pgcrypto;
CREATE EXTENSION pg_trgm;
CREATE EXTENSION pg_stat_statements;

-- migrate:down
