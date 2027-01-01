#!/usr/bin/env bash
# Run terraform against the PostgreSQL state backend (ADR 0002).
#
#   scripts/tf.sh init
#   scripts/tf.sh plan
#
# Opens a kubectl port-forward to the read-write service of the
# CloudNativePG cluster, builds PG_CONN_STR from the cluster's application
# Secret, runs terraform with the given arguments, then closes the tunnel.
# The password only travels through the environment, never through argv or
# a file.
set -euo pipefail

ns="${TF_STATE_NAMESPACE:-terraform-state}"
cluster="${TF_STATE_CLUSTER:-terraform-state}"
port="${TF_STATE_LOCAL_PORT:-15432}"
# Fail fast when the API server is unreachable (VPN down) instead of
# retrying for minutes.
kc=(kubectl --request-timeout=15s -n "$ns")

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
"${kc[@]}" get secret "$cluster-ca" -o jsonpath='{.data.ca\.crt}' \
  | base64 -d >"$work/ca.crt"

"${kc[@]}" port-forward "svc/$cluster-rw" "$port:5432" >"$work/port-forward.log" 2>&1 &
pf_pid=$!
ready=false
for _ in $(seq 1 50); do
  if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
    ready=true
    break
  fi
  if ! kill -0 "$pf_pid" 2>/dev/null; then break; fi
  sleep 0.2
done
if [[ "$ready" != true ]]; then
  echo "tf.sh: tunnel to svc/$cluster-rw not ready on 127.0.0.1:$port" >&2
  cat "$work/port-forward.log" >&2
  exit 1
fi

PG_CONN_STR="$(
  "${kc[@]}" get secret "$cluster-app" -o json \
    | jq -r --arg port "$port" --arg ca "$work/ca.crt" '
        .data | map_values(@base64d)
        | "postgres://\(.username | @uri):\(.password | @uri)@127.0.0.1:\($port)/\(.dbname | @uri)"
          + "?sslmode=verify-ca&sslrootcert=\($ca | @uri)"'
)"
export PG_CONN_STR

terraform "$@"
