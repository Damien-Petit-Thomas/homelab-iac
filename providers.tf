# Proxmox VE API. The API token comes from PROXMOX_VE_API_TOKEN, set by
# scripts/tf.sh from Vault: never in the code, a file or argv. Its role
# cannot create or destroy a guest (ADR 0005). TLS is verified against the
# system trust store: the nodes serve publicly trusted certificates (ADR 0005),
# so there is no `insecure` anywhere.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
}
