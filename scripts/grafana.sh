#!/usr/bin/env bash
# Opens Grafana on this Mac only. Ctrl+C closes it.
set -euo pipefail
echo "Address:  http://localhost:8082/d/aurora"
echo "Username: admin"
echo "Password: $(kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d)"
kubectl -n monitoring port-forward svc/monitoring-grafana 8082:80 >/dev/null
