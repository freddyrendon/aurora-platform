#!/usr/bin/env bash
# Shows the admin password for a copy of Aurora. The username is "owner".
#   scripts/admin-password.sh [namespace]
set -euo pipefail
kubectl -n "${1:-aurora}" get secret aurora -o jsonpath='{.data.admin-password}' | base64 -d
echo
