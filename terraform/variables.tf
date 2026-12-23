variable "revision" {
  description = "Branch or commit Argo CD reads argocd/apps from. Change it only to try out a branch."
  type        = string
  default     = "main"
}

variable "monitoring" {
  description = "Install Prometheus and Grafana. They need about 700 MB, so leave this off while other projects are running."
  type        = bool
  default     = false
}

variable "memory_mb" {
  description = "The most memory the cluster may use. If it needs more, only the cluster suffers."
  type        = number
  default     = 3500
}
