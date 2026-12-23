#!/usr/bin/env bash
# Puts Aurora on a temporary public address through Cloudflare. No account needed.
# Anyone with the address can use the site until you press Ctrl+C. Only Aurora is
# shared: every request is sent to its hostname, so Argo CD, Grafana and previews
# cannot be reached.
set -euo pipefail
echo "Look for the https://....trycloudflare.com address below. Ctrl+C stops sharing."
cloudflared tunnel --url http://localhost:8080 --http-host-header aurora.localhost
