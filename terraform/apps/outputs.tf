output "argocd_url" {
  description = "URL to access the ArgoCD UI"
  value       = "https://${var.argocd_hostname}"
}

output "argocd_initial_password_command" {
  description = "Command to retrieve the auto-generated ArgoCD admin password"
  value       = "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
}

output "nginx_ingress_namespace" {
  description = "Namespace where the nginx ingress controller is installed"
  value       = helm_release.nginx_ingress.namespace
}

output "cert_manager_namespace" {
  description = "Namespace where cert-manager is installed"
  value       = helm_release.cert_manager.namespace
}
