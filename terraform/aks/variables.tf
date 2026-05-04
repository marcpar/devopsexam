variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment name prefix (e.g. dev, prod)"
  type        = string
}

# Passed in from network layer outputs
variable "resource_group_name" {
  description = "Resource group created by the network layer"
  type        = string
}

variable "system_subnet_id" {
  description = "Subnet ID for the AKS system node pool (from network layer)"
  type        = string
}

variable "app_subnet_id" {
  description = "Subnet ID for the AKS app node pool (from network layer)"
  type        = string
}

variable "system_node_vm_size" {
  description = "VM size for the system node pool"
  type        = string
  default     = "Standard_D2s_v3"
}

variable "system_node_count" {
  description = "Number of nodes in the system node pool"
  type        = number
  default     = 2
}

variable "app_node_vm_size" {
  description = "VM size for the user/app node pool"
  type        = string
  default     = "Standard_D4s_v3"
}

variable "app_node_count" {
  description = "Number of nodes in the app node pool"
  type        = number
  default     = 3
}

variable "service_cidr" {
  description = "CIDR range for Kubernetes services (must not overlap with VNet subnets)"
  type        = string
  default     = "10.243.0.0/16"
}

variable "dns_service_ip" {
  description = "IP address for the cluster DNS service (must be within service_cidr)"
  type        = string
  default     = "10.243.0.10"
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    managed-by = "terraform"
    layer      = "aks"
  }
}
