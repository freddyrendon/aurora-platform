#!/usr/bin/env bash
# Opens the Argo CD web page on this Mac only. Ctrl+C closes it.
set -euo pipefail
echo "Address:  https://localhost:8083 (the browser warns about its homemade certificate)"
echo "Username: admin"
echo "Password: $(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
kubectl -n argocd port-forward svc/argocd-server 8083:443 >/dev/null
