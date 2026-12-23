variable "revision" {
  description = "Branch or commit Argo CD reads argocd/apps from. Change it only to try out a branch."
  type        = string
  default     = "main"
}

variable "monitoring" {
  description = "Install Prometheus and Grafana. Turn off to save about 700 MB of memory."
  type        = bool
  default     = true
}
