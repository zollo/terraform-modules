# ---------------------------------------------------------------------------
# Azure Workbooks (SRE dashboards)
#
# The three `.workbook` files that shipped in logstash-azure-proxy/azure/
# workbooks/, deployed as Microsoft.Insights/workbooks bound to the workspace.
# This replaces the manual "Advanced Editor paste" import documented there.
#
# The workbook JSON hard-codes `F5Telemetry_*_CL` table names; we rewrite the
# `F5Telemetry` prefix to `var.table_prefix` so the panels resolve against the
# tables this module actually creates. The workbook resource `name` must be a
# GUID and is derived deterministically (uuidv5) so it stays stable across
# applies for a given name_prefix.
# ---------------------------------------------------------------------------

locals {
  workbooks = var.create_workbooks ? {
    ltm = {
      display = "F5 LTM — Traffic & Performance"
      file    = "f5-ltm-sre.workbook"
    }
    asm = {
      display = "F5 ASM — Security Operations"
      file    = "f5-asm-sre.workbook"
    }
    health = {
      display = "F5 Ingestion & Pipeline Health"
      file    = "f5-ingestion-health.workbook"
    }
  } : {}
}

resource "azurerm_application_insights_workbook" "this" {
  for_each = local.workbooks

  name                = uuidv5("url", "${var.name_prefix}-${each.key}-workbook")
  resource_group_name = local.resource_group_name
  location            = local.location
  display_name        = each.value.display
  source_id           = lower(local.workspace_id)
  category            = "workbook"

  data_json = replace(
    file("${path.module}/files/workbooks/${each.value.file}"),
    "F5Telemetry",
    var.table_prefix,
  )

  tags = var.tags
}
