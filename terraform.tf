terraform {
  required_version = "~> 1.17.0"

  required_providers {
    # Provider hashes are pinned in .terraform.lock.hcl (all CI and laptop
    # platforms); Dependabot proposes updates with a 7-day cooldown.
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.127.0"
    }
  }

  # State in PostgreSQL on a dedicated CloudNativePG cluster, with native
  # locking (ADR 0002). The connection string comes from PG_CONN_STR, set by
  # scripts/tf.sh: no address or credential in the code.
  backend "pg" {
    schema_name = "homelab_iac"
  }
}
