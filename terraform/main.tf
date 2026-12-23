# The base platform. Argo CD installs everything that runs on top of it.

locals {
  root     = abspath("${path.module}/..")
  node     = yamldecode(file("${local.root}/kind.yaml")).nodes[0]
  versions = jsondecode(file("${local.root}/platform/versions.json"))
}

# The same settings CI uses, read from kind.yaml
resource "kind_cluster" "aurora" {
  name            = "aurora"
  node_image      = local.node.image
  kubeconfig_path = "${local.root}/kubeconfig"
  wait_for_ready  = true

  kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = local.node.role
      dynamic "extra_port_mappings" {
        for_each = local.node.extraPortMappings
        content {
          container_port = extra_port_mappings.value.containerPort
          host_port      = extra_port_mappings.value.hostPort
          listen_address = extra_port_mappings.value.listenAddress
        }
      }
    }
  }
}

# There is no Helm chart for these, so this runs kubectl. It runs again only if
# the version or the cluster changes.
resource "terraform_data" "gateway_api" {
  triggers_replace = [local.versions.gateway_api, kind_cluster.aurora.client_certificate]

  provisioner "local-exec" {
    command     = "kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v${local.versions.gateway_api}/standard-install.yaml"
    environment = { KUBECONFIG = kind_cluster.aurora.kubeconfig_path }
  }
}

resource "helm_release" "traefik" {
  depends_on       = [terraform_data.gateway_api]
  name             = "traefik"
  namespace        = "traefik"
  create_namespace = true
  repository       = "https://traefik.github.io/charts"
  chart            = "traefik"
  version          = local.versions.traefik
  values           = [file("${local.root}/platform/traefik.yaml")]
}

resource "helm_release" "external_secrets" {
  name             = "external-secrets"
  namespace        = "external-secrets"
  create_namespace = true
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  version          = local.versions.external_secrets
  values           = [file("${local.root}/platform/external-secrets.yaml")]
}

resource "helm_release" "argo_cd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = local.versions.argo_cd
  values           = [file("${local.root}/platform/argo-cd.yaml")]
}

# The one app Terraform creates. It installs everything in argocd/apps/.
resource "helm_release" "root_app" {
  depends_on = [helm_release.argo_cd, helm_release.traefik, helm_release.external_secrets]
  name       = "root"
  namespace  = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = local.versions.argocd_apps
  values = [yamlencode({
    applications = {
      root = {
        namespace = "argocd"
        project   = "default"
        source = {
          repoURL        = "https://github.com/freddyrendon/aurora-platform.git"
          targetRevision = var.revision
          path           = "argocd/apps"
        }
        destination = { server = "https://kubernetes.default.svc", namespace = "argocd" }
        syncPolicy  = { automated = { prune = true, selfHeal = true } }
      }
    }
  })]
}
