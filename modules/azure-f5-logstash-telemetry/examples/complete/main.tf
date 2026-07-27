# ---------------------------------------------------------------------------
# Complete example: provision the full F5 telemetry stack — ingestion path
# (workspace, tables, DCE/DCR, identity) plus the observability layer (alerts,
# workbooks, saved searches) and a notifying action group.
#
#   cd examples/complete
#   terraform init
#   terraform apply -var 'location=eastus2' -var 'resource_group_name=rg-f5tel'
#
# Then wire the outputs into the container:
#   terraform output container_env            # non-sensitive lines
#   terraform output -raw client_secret       # the secret, on its own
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
  # subscription_id is read from ARM_SUBSCRIPTION_ID / az login context.
}

provider "azapi" {}
provider "azuread" {}

variable "location" { type = string }
variable "resource_group_name" { type = string }

module "f5_telemetry" {
  source = "../.."

  name_prefix         = "f5tel"
  location            = var.location
  resource_group_name = var.resource_group_name

  # Tier the high-volume LTM request log down to Basic; keep the rest on
  # Analytics.
  table_plan = {
    LTM = "Basic"
  }

  # Observability layer (all default to true; shown here for clarity).
  create_alerts         = true
  create_workbooks      = true
  create_saved_searches = true

  # Create a notifying action group and wire it into every alert rule.
  create_action_group     = true
  action_group_short_name = "f5sre"
  action_group_email_receivers = {
    oncall = "sre-oncall@example.com"
  }

  # Tune a couple of thresholds to a quieter environment.
  alert_thresholds = {
    ltm_5xx_threshold_pct = 3
    ltm_latency_p95_ms    = 800
  }

  tags = {
    project = "logstash-azure-proxy"
    owner   = "sre"
  }
}

output "container_env" {
  value = module.f5_telemetry.container_env
}

output "client_secret" {
  value     = module.f5_telemetry.client_secret
  sensitive = true
}

output "alert_rule_names" {
  value = module.f5_telemetry.alert_rule_names
}
