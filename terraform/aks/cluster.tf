resource "azurerm_kubernetes_cluster" "main" {
  name                = "aks-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  dns_prefix          = "aks-${var.environment}"

  # Security: OIDC + workload identity for secretless Azure service access
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  # Disable local accounts; all access via Entra ID RBAC
  local_account_disabled = true

  # Restrict kube-apiserver to caller's IP only
  api_server_access_profile {
    authorized_ip_ranges = ["${chomp(data.http.my_ip.response_body)}/32"]
  }

  azure_active_directory_role_based_access_control {
    azure_rbac_enabled = true
    tenant_id          = data.azurerm_client_config.current.tenant_id
  }

  default_node_pool {
    name           = "system"
    node_count     = var.system_node_count
    vm_size        = var.system_node_vm_size
    vnet_subnet_id = var.system_subnet_id

    # Only run system pods on the system pool
    only_critical_addons_enabled = true

    upgrade_settings {
      max_surge = "10%"
    }
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"  # VNET overlay — pods get IPs from the pod CIDR
    network_policy      = "cilium"   # eBPF-based policy enforcement
    network_data_plane  = "cilium"
    service_cidr        = var.service_cidr
    dns_service_ip      = var.dns_service_ip
  }

  identity {
    type = "SystemAssigned"
  }

  key_vault_secrets_provider {
    secret_rotation_enabled = true
  }

  node_os_upgrade_channel = "SecurityPatch"

  tags = var.tags
}

# User node pool for application workloads — separate from system pool
resource "azurerm_kubernetes_cluster_node_pool" "app" {
  name                  = "app"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.main.id
  vm_size               = var.app_node_vm_size
  node_count            = var.app_node_count
  vnet_subnet_id        = var.app_subnet_id
  mode                  = "User"

  upgrade_settings {
    max_surge = "10%"
  }

  tags = var.tags
}

# Grant the deploying principal Cluster Admin so CI/CD can apply manifests
resource "azurerm_role_assignment" "aks_cluster_admin" {
  scope                = azurerm_kubernetes_cluster.main.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_client_config.current.object_id
}
