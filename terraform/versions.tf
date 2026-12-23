terraform {
  required_version = "~> 1.17"
  required_providers {
    kind = { source = "tehcyx/kind", version = "0.13.0" }
    helm = { source = "hashicorp/helm", version = "3.3.0" }
  }
  # State is a local file and stays out of Git. It holds the cluster's keys.
}

provider "helm" {
  kubernetes = {
    host                   = kind_cluster.aurora.endpoint
    client_certificate     = kind_cluster.aurora.client_certificate
    client_key             = kind_cluster.aurora.client_key
    cluster_ca_certificate = kind_cluster.aurora.cluster_ca_certificate
  }
}
