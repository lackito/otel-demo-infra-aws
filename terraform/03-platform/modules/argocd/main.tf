resource "helm_release" "argocd" {
  name = "argocd"

  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  namespace  = "argocd"
  version    = var.helm_chart_version

  create_namespace = true

  values = [
    file("${path.module}/values.yaml")
  ]
}
