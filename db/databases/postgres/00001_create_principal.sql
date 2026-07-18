-- 00001_create_principal.sql

-- migrate:up

select pg_catalog.pgaadauth_create_principal_with_oid('${API_IDENTITY_NAME}', '${API_PRINCIPAL_ID}', 'service', false, false);
select pg_catalog.pgaadauth_create_principal_with_oid('${RP_IDENTITY_NAME}', '${RP_PRINCIPAL_ID}', 'service', false, false);

-- migrate:down
