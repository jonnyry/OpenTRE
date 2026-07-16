-- 00001_create_principal.sql

-- migrate:up

SELECT pg_catalog.pgaadauth_create_principal_with_oid('${API_PRINCIPAL_NAME}', '${API_PRINCIPAL_ID}', 'service', false, false);

-- migrate:down
