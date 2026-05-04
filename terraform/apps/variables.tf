variable "resource_group_name" {
  description = "Resource group containing the AKS cluster (from aks layer output)"
  type        = string
}

variable "aks_cluster_name" {
  description = "AKS cluster name (from aks layer output)"
  type        = string
}

variable "argocd_hostname" {
  description = "Hostname for the ArgoCD UI (e.g. argocd.example.com)"
  type        = string
}

variable "acme_email" {
  description = "Email address used for Let's Encrypt certificate registration"
  type        = string
}

variable "app_repo_url" {
  description = "Git repository URL that ArgoCD watches for the store application manifests"
  type        = string
  default     = "https://github.com/marcpar/devopsexam"
}
