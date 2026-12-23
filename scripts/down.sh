#!/usr/bin/env bash
# Deletes the whole platform, including Aurora's database and uploaded images.
set -euo pipefail
cd "$(dirname "$0")/.."
read -rp "Delete the Aurora cluster and everything in it? Type yes: " answer
[ "$answer" = yes ] || exit 1
# Everything lives inside the cluster, so deleting it is enough. Terraform's own
# destroy would first uninstall each piece, and fails if the cluster is stopped.
kind delete cluster --name aurora
rm -f terraform/terraform.tfstate terraform/terraform.tfstate.backup kubeconfig
