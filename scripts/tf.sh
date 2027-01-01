#!/usr/bin/env bash
# Run terraform against the PostgreSQL state backend (ADR 0002).
#
#   scripts/tf.sh init
#   scripts/tf.sh plan
#
# Opens a kubectl port-forward to the read-write service of the
# CloudNativePG cluster, builds PG_CONN_STR from the cluster's application
# Secret, reads the Proxmox API token from Vault, runs terraform with the
# given arguments, then closes the tunnel.
# Secrets only travel through the environment, never through argv or
# a file.
set -euo pipefail

ns="${TF_STATE_NAMESPACE:-terraform-state}"
cluster="${TF_STATE_CLUSTER:-terraform-state}"
port="${TF_STATE_LOCAL_PORT:-15432}"

work="$(mktemp -d)"
pf_pid=""
cleanup() {
  if [[ -n "$pf_pid" ]]; then kill "$pf_pid" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap cleanup EXIT

# Server certificates are signed by the cluster's own CA (one CA per
# CloudNativePG cluster): the chain is verified against it. Through the
# tunnel the host is 127.0.0.1, which the certificate cannot name, hence
# verify-ca rather than verify-full.
kubectl -n "$ns" get secret "$cluster-ca" -o jsonpath='{.data.ca\.crt}' \
  | base64 -d >"$work/ca.crt"

kubectl -n "$ns" port-forward "svc/$cluster-rw" "$port:5432" >"$work/port-forward.log" 2>&1 &
pf_pid=$!
for _ in $(seq 1 50); do
  if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then break; fi
  if ! kill -0 "$pf_pid" 2>/dev/null; then
    cat "$work/port-forward.log" >&2
    exit 1
  fi
  sleep 0.2
done

PG_CONN_STR="$(
  kubectl -n "$ns" get secret "$cluster-app" -o json \
    | jq -r --arg port "$port" --arg ca "$work/ca.crt" '
        .data | map_values(@base64d)
        | "postgres://\(.username | @uri):\(.password | @uri)@127.0.0.1:\($port)/\(.dbname | @uri)"
          + "?sslmode=verify-ca&sslrootcert=\($ca | @uri)"'
)"
export PG_CONN_STR

# Proxmox API token (user@realm!id=secret) from Vault, environment only.
# Requires a valid Vault session (vault login).
PROXMOX_VE_API_TOKEN="$(
  vault kv get -format=json "${TF_PROXMOX_TOKEN_PATH:-homelab/proxmox-terraform}" \
    | jq -r '.data.data | "\(.token_id)=\(.secret)"'
)"
export PROXMOX_VE_API_TOKEN

terraform "$@"
