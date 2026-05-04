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
  }

  # Configure via: terraform init -backend-config="resource_group_name=rg-tfstate" \
  #   -backend-config="storage_account_name=<sa>" -backend-config="container_name=tfstate" \
  #   -backend-config="key=network.tfstate"
  backend "azurerm" {}
}

provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

resource "random_pet" "suffix" {
  length    = 1
  separator = ""
  keepers = {
    location    = var.location
    environment = var.environment
  }
}

resource "azurerm_resource_group" "main" {
  name     = "rg-${var.environment}-${random_pet.suffix.id}"
  location = var.location

  tags = var.tags
}
