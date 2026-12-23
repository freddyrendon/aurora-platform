#!/usr/bin/env bash
# Creates random passwords for the plain-YAML version and for CI. They exist only
# in the cluster, never in Git. Elsewhere External Secrets does this.
set -euo pipefail
ns=${1:-aurora-raw}
if kubectl -n "$ns" get secret aurora >/dev/null 2>&1; then
  echo "Secret already exists. Leaving it alone, because the database uses it."
  exit 0
fi
kubectl -n "$ns" create secret generic aurora \
  --from-literal=postgres-password="$(openssl rand -hex 24)" \
  --from-literal=secret-key="$(openssl rand -hex 32)" \
  --from-literal=admin-password="$(openssl rand -hex 12)" \
  --from-literal=s3-key="$(openssl rand -hex 10)" \
  --from-literal=s3-secret="$(openssl rand -hex 20)"
