terraform {
  required_version = "~> 1.17.0"

  # State in PostgreSQL on a dedicated CloudNativePG cluster, with native
  # locking (ADR 0002). The connection string comes from PG_CONN_STR, set by
  # scripts/tf.sh: no address or credential in the code.
  backend "pg" {
    schema_name = "homelab_iac"
  }
}
