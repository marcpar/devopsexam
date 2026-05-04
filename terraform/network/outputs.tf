output "resource_group_name" {
  description = "Name of the resource group — consumed by the aks and apps layers"
  value       = azurerm_resource_group.main.name
}

output "resource_group_location" {
  description = "Location of the resource group"
  value       = azurerm_resource_group.main.location
}

output "vnet_id" {
  description = "ID of the virtual network"
  value       = azurerm_virtual_network.main.id
}

output "vnet_name" {
  description = "Name of the virtual network"
  value       = azurerm_virtual_network.main.name
}

output "system_subnet_id" {
  description = "Subnet ID for the AKS system node pool"
  value       = azurerm_subnet.system.id
}

output "app_subnet_id" {
  description = "Subnet ID for the AKS app node pool"
  value       = azurerm_subnet.app.id
}

output "ingress_subnet_id" {
  description = "Subnet ID reserved for the nginx ingress LoadBalancer"
  value       = azurerm_subnet.ingress.id
}
