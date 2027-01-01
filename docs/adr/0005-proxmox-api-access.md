# 0005. Proxmox API: publicly trusted TLS and a token that cannot destroy

**Status:** Accepted

## Context
Terraform talks to the Proxmox VE API. The nodes served the certificates of
the cluster's own CA, and one of them still named an address the node no
longer had. Verification would fail, and disabling it (`insecure`) is not
an option.

The root API user can do anything, including destroying a guest; the
guests hold state (ADR 0004).

## Decision
- **TLS**: each node gets a Let's Encrypt certificate through the ACME
  client built into Proxmox, DNS-01 challenge on a domain the owner
  controls, renewed by Proxmox itself. The names resolve only on the
  private network (split-horizon DNS, no public record). Terraform, the
  browser and any device verify the API without a private root.
- **Identity**: a dedicated `terraform@pve` user with a privilege-separated
  API token, and a custom role limited to `Sys.Audit`, `Datastore.Audit`,
  `VM.Audit` and `VM.Config.Options`. The token can read everything and
  change guest options (boot at start, start order), but cannot create,
  migrate or destroy a guest. This backs `prevent_destroy` with a
  server-side control.
- The token lives in Vault; `scripts/tf.sh` exports it to
  `PROXMOX_VE_API_TOKEN` for the run only.

## Consequences
- Certificate renewal needs the DNS provider API from the nodes; an expired
  certificate blocks Terraform (and only Terraform: the console and the
  guests keep working). The DNS API token is stored on the nodes, readable
  by root only.
- The two node names appear in Certificate Transparency logs.
- A change that needs more privileges (a new guest, a disk change) first
  widens the role in a reviewed change, instead of running as root.

## Rejected alternatives
- **Trust the Proxmox cluster CA** (after fixing the node certificate
  names), for Terraform only: no Internet dependency, but one more private
  root, and the browser keeps its warning.
- **Certificates from the homelab step-ca**: no ACME there, so renewal
  would need custom tooling, and clients are moving off that root.
- **root@pam or the built-in PVEAdmin role**: every privilege, including
  destroying the guests this repository exists to protect.
