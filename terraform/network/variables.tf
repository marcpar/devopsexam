variable "location" {
  description = "Azure region to deploy resources"
  type        = string
  default     = "eastus"
}

variable "environment" {
  description = "Environment name used as a prefix for all resources (e.g. dev, staging, prod)"
  type        = string
}

variable "vnet_address_space" {
  description = "Address space for the virtual network"
  type        = string
  default     = "10.0.0.0/8"
}

variable "system_subnet_prefix" {
  description = "CIDR prefix for the AKS system node pool subnet"
  type        = string
  default     = "10.240.0.0/16"
}

variable "app_subnet_prefix" {
  description = "CIDR prefix for the AKS user/app node pool subnet"
  type        = string
  default     = "10.241.0.0/16"
}

variable "ingress_subnet_prefix" {
  description = "CIDR prefix for the nginx ingress LoadBalancer subnet"
  type        = string
  default     = "10.242.0.0/24"
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default = {
    managed-by  = "terraform"
    layer       = "network"
  }
}
