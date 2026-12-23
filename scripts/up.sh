#!/usr/bin/env bash
# Builds the whole platform, or updates it to match these files. Safe to repeat.
#   scripts/up.sh                       the platform and Aurora
#   scripts/up.sh -var monitoring=true  also Prometheus and Grafana
set -euo pipefail
cd "$(dirname "$0")/.."
terraform -chdir=terraform init -input=false >/dev/null
terraform -chdir=terraform apply -input=false -auto-approve "$@"
# Needed only while the Aurora image is private
scripts/load-image.sh "$(sed -n 's/^  tag: *//p' chart/values/production.yaml)"
