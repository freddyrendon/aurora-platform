#!/usr/bin/env bash
# Deletes the whole platform, including Aurora's database and uploaded images.
set -euo pipefail
cd "$(dirname "$0")/.."
read -rp "Delete the Aurora cluster and everything in it? Type yes: " answer
[ "$answer" = yes ] || exit 1
terraform -chdir=terraform destroy -input=false -auto-approve
