variable "revision" {
  description = "Branch or commit Argo CD reads argocd/apps from. Change it only to try out a branch."
  type        = string
  default     = "main"
}
