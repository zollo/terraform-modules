# ---------------------------------------------------------------------------
# Minimal example: ingestion path only, into an EXISTING workspace, with a
# bring-your-own identity (e.g. a user-assigned managed identity). No alerts,
# workbooks, or saved searches.
#
#   cd examples/minimal
#   terraform init
#   terraform apply \
#     -var 'location=eastus2' \
#     -var 'resource_group_name=rg-f5tel' \
#     -var 'existing_workspace_id=/subscriptions/.../workspaces/law-shared' \
#     -var 'existing_principal_object_id=00000000-0000-0000-0000-000000000000'
# ---------------------------------------------------------------------------

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = ">= 3.80, < 5.0" }
    azapi   = { source = "azure/azapi", version = ">= 2.0" }
    azuread = { source = "hashicorp/azuread", version = ">= 3.0" }
  }
}

provider "azurerm" {
  features {}
}

provider "azapi" {}
provider "azuread" {}

variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "existing_workspace_id" { type = string }
variable "existing_principal_object_id" { type = string }

module "f5_telemetry" {
  source = "../.."

  name_prefix         = "f5tel"
  location            = var.location
  resource_group_name = var.resource_group_name

  # Reuse existing infrastructure.
  create_workspace      = false
  existing_workspace_id = var.existing_workspace_id

  create_app_registration      = false
  existing_principal_object_id = var.existing_principal_object_id

  # Ingestion only — skip the observability layer.
  create_alerts         = false
  create_workbooks      = false
  create_saved_searches = false

  tags = { project = "logstash-azure-proxy" }
}

output "container_env" {
  value = module.f5_telemetry.container_env
}
