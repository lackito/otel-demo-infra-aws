variable "aws_region" {
  type = string
}

variable "aws_lbc_helm_chart_version" {
  type = string
}

variable "argocd_helm_chart_version" {
  description = "Argo CD Helm chart version"
  type        = string
}
