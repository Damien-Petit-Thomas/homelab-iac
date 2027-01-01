variable "proxmox_endpoint" {
  description = "HTTPS URL of the Proxmox VE API of one cluster node, with a host name its certificate names."
  type        = string

  validation {
    condition     = can(regex("^https://[^/]+(:[0-9]+)?/?$", var.proxmox_endpoint))
    error_message = "proxmox_endpoint must be an https:// URL without a path."
  }
}
