#!/usr/bin/env bash
# Builds the whole platform, or updates it to match these files. Safe to repeat.
#   scripts/up.sh                       the platform and Aurora
#   scripts/up.sh -var monitoring=true  also Prometheus and Grafana
set -euo pipefail
cd "$(dirname "$0")/.."
# After a restart of the Mac, or `docker stop aurora-control-plane` to save memory.
# Without this, Terraform cannot reach the cluster and wants to install it all again.
if [ "$(docker inspect -f '{{.State.Running}}' aurora-control-plane 2>/dev/null)" = false ]; then
  echo "starting the stopped cluster"
  docker start aurora-control-plane >/dev/null
  for _ in $(seq 60); do kubectl get --raw /readyz >/dev/null 2>&1 && break; sleep 2; done
fi
terraform -chdir=terraform init -input=false >/dev/null
terraform -chdir=terraform apply -input=false -auto-approve "$@"
# Needed only while the Aurora image is private
scripts/load-image.sh "$(sed -n 's/^  tag: *//p' chart/values/production.yaml)"
