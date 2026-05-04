terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0.0, < 5.0.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
    http = {
      source  = "hashicorp/http"
      version = "= 3.4.3"
    }
  }

  backend "azurerm" {}
}

provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

data "azurerm_client_config" "current" {}
data "azurerm_subscription" "current" {}

# Detect the caller's public IP to allowlist the kube-apiserver
data "http" "my_ip" {
  url = "https://ipv4.icanhazip.com"
}

resource "random_string" "acr_suffix" {
  length  = 6
  special = false
  upper   = false
}
