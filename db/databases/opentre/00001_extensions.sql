-- 00001_extensions.sql

-- migrate:up

CREATE EXTENSION pgcrypto;
CREATE EXTENSION pg_trgm;

-- migrate:down
