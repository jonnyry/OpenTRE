locals {
  postgres_pe_name  = "pe-${var.postgres_server_name}"
  postgres_psc_name = "psc-${var.postgres_server_name}"
  postgres_lock     = "lock-${var.postgres_server_name}"

  postgres_version                  = "18"
  postgres_storage_mb               = 32768
  postgres_charset                  = "UTF8"
  postgres_collation                = "en_US.utf8"
  postgres_allowed_extensions       = "PGCRYPTO,PG_TRGM,PG_CRON,PG_STAT_STATEMENTS"
  postgres_shared_preload_libraries = "pg_cron,pg_stat_statements"
}
