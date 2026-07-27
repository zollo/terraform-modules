# ---------------------------------------------------------------------------
# Azure Monitor scheduled-query (log) alert rules
#
# Ten SRE-focused rules, the Terraform-native equivalent of the ARM template
# that shipped in logstash-azure-proxy/azure/alerts/azuredeploy.json. Every rule
# query is generated from `local.table_names`, so the alerts always match the
# tables this module creates — no manual find-and-replace when `table_prefix`
# changes.
#
# Design notes carried over from the source:
#   - Low-ingestion / no-data rules use a bare `summarize count()` (always one
#     row, even on empty input) with a LessThan threshold, so genuine ZERO data
#     trips the alert. `union isfuzzy=true (...)` tolerates a table that has not
#     yet been physically created by its first write.
#   - skip_query_validation lets deployment succeed before a table exists.
#   - auto_mitigation self-resolves when the condition clears.
# ---------------------------------------------------------------------------

locals {
  t = local.table_names

  alerts = var.create_alerts ? {
    system_heartbeat = {
      name_suffix  = "System-Heartbeat-Lost"
      display      = "System Poller heartbeat lost (no data)"
      description  = "No (or too few) F5 System Poller snapshots reached Log Analytics in the last 10 minutes. The System Poller is periodic (~60s), so this is the most reliable signal that the proxy is down, the container lost Azure connectivity, or the BIG-IP stopped polling. Primary no-data alarm."
      severity     = 1
      frequency    = "PT5M"
      window       = "PT10M"
      measure      = "Count"
      operator     = "LessThan"
      threshold    = var.alert_thresholds.system_min_events
      eval_periods = 1
      min_failing  = 1
      dimensions   = []
      mute         = null
      query        = "union isfuzzy=true (${local.t.System})\n| summarize Count = count()"
    }

    ingestion_stopped = {
      name_suffix  = "Ingestion-Stopped"
      display      = "All F5 ingestion stopped (full outage)"
      description  = "No events of ANY F5 category (LTM/ASM/System/AFM/APM/AVR/fallback) reached Log Analytics in the last 15 minutes. Indicates a total data-path outage: proxy down, network path to Azure broken, or workspace credentials invalid."
      severity     = 0
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "Count"
      operator     = "LessThan"
      threshold    = 1
      eval_periods = 1
      min_failing  = 1
      dimensions   = []
      mute         = null
      query        = "union isfuzzy=true\n  (${local.t.LTM}),\n  (${local.t.ASM}),\n  (${local.t.System}),\n  (${local.t.AFM}),\n  (${local.t.APM}),\n  (${local.t.AVR}),\n  (${local.t.Event})\n| summarize Count = count()"
    }

    ltm_low_ingestion = {
      name_suffix  = "LTM-Low-Ingestion"
      display      = "LTM low ingestion"
      description  = "LTM request-log volume in Log Analytics dropped below the expected floor over the last 15 minutes. Indicates the BIG-IP request-logging profile stopped streaming, or the proxy is dropping LTM traffic, while other categories may still be flowing."
      severity     = 2
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "Count"
      operator     = "LessThan"
      threshold    = var.alert_thresholds.ltm_min_events
      eval_periods = 2
      min_failing  = 2
      dimensions   = []
      mute         = null
      query        = "union isfuzzy=true (${local.t.LTM})\n| summarize Count = count()"
    }

    asm_low_ingestion = {
      name_suffix  = "ASM-Low-Ingestion"
      display      = "ASM low ingestion"
      description  = "ASM/WAF event volume dropped below the expected floor over the last 60 minutes. ASM is event-driven and can be naturally sparse, so this rule uses a longer window and lower severity. Disable it or widen the window in environments with little WAF traffic."
      severity     = 3
      frequency    = "PT15M"
      window       = "PT60M"
      measure      = "Count"
      operator     = "LessThan"
      threshold    = var.alert_thresholds.asm_min_events
      eval_periods = 1
      min_failing  = 1
      dimensions   = []
      mute         = null
      query        = "union isfuzzy=true (${local.t.ASM})\n| summarize Count = count()"
    }

    ingestion_latency = {
      name_suffix  = "Ingestion-Latency-High"
      display      = "Ingestion latency high (queue backlog)"
      description  = "p95 lag between F5 event time and the time Azure indexed the record exceeded the threshold over the last 15 minutes. Indicates the proxy persistent queue (shock absorber) is draining slowly because Azure is throttling, or the proxy is CPU/network constrained. Data is arriving but stale."
      severity     = 2
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "P95LagSeconds"
      operator     = "GreaterThan"
      threshold    = var.alert_thresholds.ingestion_lag_p95_seconds
      eval_periods = 2
      min_failing  = 2
      dimensions   = []
      mute         = null
      query        = "union isfuzzy=true\n  (${local.t.LTM}),\n  (${local.t.ASM}),\n  (${local.t.System})\n| extend LagSeconds = (ingestion_time() - TimeGenerated) / 1s\n| summarize P95LagSeconds = percentile(LagSeconds, 95)"
    }

    ltm_5xx_error_rate = {
      name_suffix  = "LTM-5xx-Error-Rate"
      display      = "LTM 5xx error rate high"
      description  = "The share of LTM responses with a 5xx status exceeded the threshold over the last 15 minutes (with a built-in minimum-volume guard so low-traffic noise does not fire). Indicates backend/pool failure surfaced through the BIG-IP."
      severity     = 1
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "ErrorRatePct"
      operator     = "GreaterThan"
      threshold    = var.alert_thresholds.ltm_5xx_threshold_pct
      eval_periods = 2
      min_failing  = 2
      dimensions   = []
      mute         = null
      query        = "${local.t.LTM}\n| summarize Total = count(), Errors = countif(response_code >= 500)\n| where Total >= 50\n| extend ErrorRatePct = round(100.0 * Errors / Total, 2)"
    }

    ltm_latency_degraded = {
      name_suffix  = "LTM-Latency-Degraded"
      display      = "LTM p95 latency degraded"
      description  = "p95 LTM response time exceeded the threshold over the last 15 minutes (with a minimum-volume guard). Indicates backend slowness or BIG-IP saturation affecting end users."
      severity     = 2
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "P95Ms"
      operator     = "GreaterThan"
      threshold    = var.alert_thresholds.ltm_latency_p95_ms
      eval_periods = 2
      min_failing  = 2
      dimensions   = []
      mute         = null
      query        = "${local.t.LTM}\n| summarize P95Ms = percentile(response_ms, 95), Requests = count()\n| where Requests >= 50"
    }

    asm_critical_attack_spike = {
      name_suffix  = "ASM-Critical-Attack-Spike"
      display      = "ASM critical attack spike"
      description  = "Blocked, Critical-severity ASM events for a single WAF policy exceeded the threshold in a 5-minute window. Alerts split per policy via the ASMPolicy dimension. Indicates an active attack campaign against a protected application."
      severity     = 2
      frequency    = "PT5M"
      window       = "PT5M"
      measure      = "Count"
      operator     = "GreaterThan"
      threshold    = var.alert_thresholds.asm_critical_threshold
      eval_periods = 1
      min_failing  = 1
      dimensions   = [{ name = "ASMPolicy", operator = "Include", values = ["*"] }]
      mute         = "PT30M"
      query        = "${local.t.ASM}\n| where severity == 'Critical' and request_status == 'blocked'\n| summarize Count = count() by ASMPolicy = policy_name"
    }

    device_health_degraded = {
      name_suffix  = "Device-Health-Degraded"
      display      = "BIG-IP device health degraded"
      description  = "The most recent System Poller snapshot for a BIG-IP shows an unexpected failover state (not ACTIVE/STANDBY) or config-sync state (not In Sync/Standalone). Alerts split per device via the Host dimension. Catches failovers, FORCED_OFFLINE nodes, and pending/disconnected sync."
      severity     = 1
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "Count"
      operator     = "GreaterThan"
      threshold    = 0
      eval_periods = 1
      min_failing  = 1
      dimensions   = [{ name = "Host", operator = "Include", values = ["*"] }]
      mute         = null
      query        = "${local.t.System}\n| summarize arg_max(TimeGenerated, f5_device_failoverStatus, f5_device_syncStatus) by Host = f5_device_hostname\n| where f5_device_failoverStatus !in~ ('ACTIVE', 'STANDBY') or f5_device_syncStatus !in~ ('In Sync', 'Standalone')\n| summarize Count = count() by Host"
    }

    device_saturation = {
      name_suffix  = "Device-Saturation"
      display      = "BIG-IP device CPU/memory saturated"
      description  = "The most recent System Poller snapshot for a BIG-IP shows system CPU or memory utilization above the configured threshold. Alerts split per device via the Host dimension. Relies on the f5_device_cpu / f5_device_memory columns promoted by the proxy's System Poller parsing (40-system.conf). Indicates the device is resource-constrained and at risk of dropping connections or shedding telemetry."
      severity     = 2
      frequency    = "PT5M"
      window       = "PT15M"
      measure      = "Count"
      operator     = "GreaterThan"
      threshold    = 0
      eval_periods = 1
      min_failing  = 1
      dimensions   = [{ name = "Host", operator = "Include", values = ["*"] }]
      mute         = null
      query        = "${local.t.System}\n| summarize arg_max(TimeGenerated, f5_device_cpu, f5_device_memory) by Host = f5_device_hostname\n| where f5_device_cpu > ${var.alert_thresholds.device_cpu_threshold_pct} or f5_device_memory > ${var.alert_thresholds.device_mem_threshold_pct}\n| summarize Count = count() by Host"
    }
  } : {}
}

resource "azurerm_monitor_scheduled_query_rules_alert_v2" "this" {
  for_each = local.alerts

  name                = "${var.name_prefix}-${each.value.name_suffix}"
  resource_group_name = local.resource_group_name
  location            = local.location

  display_name = "${var.name_prefix} | ${each.value.display}"
  description  = each.value.description
  severity     = each.value.severity
  enabled      = true

  evaluation_frequency = each.value.frequency
  window_duration      = each.value.window
  scopes               = [local.workspace_id]

  # Deploy successfully even before a referenced table has physically been
  # created by its first write.
  skip_query_validation = true

  # Auto-mitigation self-resolves the alert when the condition clears. Azure
  # rejects it in combination with a mute window, so the storm-damped attack
  # rule (which sets `mute`) opts out of auto-mitigation instead.
  auto_mitigation_enabled           = each.value.mute == null
  mute_actions_after_alert_duration = each.value.mute

  criteria {
    query                   = each.value.query
    time_aggregation_method = "Total"
    metric_measure_column   = each.value.measure
    operator                = each.value.operator
    threshold               = each.value.threshold

    failing_periods {
      number_of_evaluation_periods             = each.value.eval_periods
      minimum_failing_periods_to_trigger_alert = each.value.min_failing
    }

    dynamic "dimension" {
      for_each = each.value.dimensions
      content {
        name     = dimension.value.name
        operator = dimension.value.operator
        values   = dimension.value.values
      }
    }
  }

  dynamic "action" {
    for_each = length(local.action_group_ids) > 0 ? [1] : []
    content {
      action_groups = local.action_group_ids
    }
  }

  tags = var.tags

  # Tables need not exist (skip_query_validation), but keep ordering sane.
  depends_on = [azapi_resource.table]
}
