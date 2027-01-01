# Read-only check that the provider reaches the cluster with the token:
# every node the API reports, with its state.
data "proxmox_virtual_environment_nodes" "cluster" {}

output "nodes" {
  description = "Cluster nodes and whether they are online."
  value       = zipmap(data.proxmox_virtual_environment_nodes.cluster.names, data.proxmox_virtual_environment_nodes.cluster.online)
}
