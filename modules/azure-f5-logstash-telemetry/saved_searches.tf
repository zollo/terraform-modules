# ---------------------------------------------------------------------------
# Log Analytics saved searches (KQL cookbook)
#
# The reusable KQL that shipped in logstash-azure-proxy/azure/queries/, saved as
# workspace saved searches with a function alias so they can be called like a
# table (e.g. `F5_TopTalkers | take 10`). Table names in each query are rewritten
# to match `var.table_prefix`, as with the workbooks and alerts.
# ---------------------------------------------------------------------------

locals {
  saved_searches = var.create_saved_searches ? {
    ingestion_freshness = {
      file           = "ingestion-freshness.kql"
      display        = "F5 Ingestion Freshness"
      function_alias = "F5_IngestionFreshness"
    }
    top_talkers = {
      file           = "top-talkers.kql"
      display        = "F5 LTM Top Talkers"
      function_alias = "F5_TopTalkers"
    }
    ltm_error_budget = {
      file           = "ltm-error-budget.kql"
      display        = "F5 LTM Error Budget"
      function_alias = "F5_LtmErrorBudget"
    }
    ltm_latency_percentiles = {
      file           = "ltm-latency-percentiles.kql"
      display        = "F5 LTM Latency Percentiles"
      function_alias = "F5_LtmLatencyPercentiles"
    }
    asm_attack_triage = {
      file           = "asm-attack-triage.kql"
      display        = "F5 ASM Attack Triage"
      function_alias = "F5_AsmAttackTriage"
    }
    pivot_by_client_ip = {
      file           = "pivot-by-client-ip.kql"
      display        = "F5 Pivot by Client IP"
      function_alias = "F5_PivotByClientIp"
    }
    device_saturation = {
      file           = "device-saturation.kql"
      display        = "F5 Device Saturation"
      function_alias = "F5_DeviceSaturation"
    }
    dlq_health = {
      file           = "dlq-health.kql"
      display        = "F5 DLQ Health"
      function_alias = "F5_DlqHealth"
    }
  } : {}
}

resource "azurerm_log_analytics_saved_search" "this" {
  for_each = local.saved_searches

  name                       = "${var.name_prefix}-${each.key}"
  log_analytics_workspace_id = local.workspace_id
  category                   = var.saved_search_category
  display_name               = each.value.display
  function_alias             = each.value.function_alias

  query = replace(
    file("${path.module}/files/queries/${each.value.file}"),
    "F5Telemetry",
    var.table_prefix,
  )

  # The workspace must exist before saved searches can be created against it.
  depends_on = [azurerm_log_analytics_workspace.this]
}
