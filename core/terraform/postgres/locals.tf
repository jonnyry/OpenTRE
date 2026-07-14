locals {
  postgres_server_name   = "psql-${var.opentreid}"
  postgres_database_name = "psqldb-${var.opentreid}"
  postgres_pe_name       = "pe-${local.postgres_server_name}"
  postgres_psc_name      = "psc-${local.postgres_server_name}"
  postgres_lock          = "lock-${local.postgres_server_name}"

  postgres_version            = "18"
  postgres_storage_mb         = 32768
  postgres_charset            = "UTF8"
  postgres_collation          = "en_US.utf8"
  postgres_allowed_extensions = "PGCRYPTO,PG_TRGM"
}
