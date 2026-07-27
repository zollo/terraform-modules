# ---------------------------------------------------------------------------
# Input variables
# ---------------------------------------------------------------------------

variable "name_prefix" {
  description = <<-EOT
    Prefix applied to every resource name (workspace, DCE, DCR, app
    registration, alert rules, workbooks). Keep it short and lower-case; Azure
    resource-name rules apply. Example: "f5tel-prod".
  EOT
  type        = string
  default     = "f5tel"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,20}$", var.name_prefix))
    error_message = "name_prefix must be 2-21 chars, lower-case letters/digits/hyphens, and start alphanumeric."
  }
}

variable "location" {
  description = "Azure region for all regional resources (e.g. \"eastus2\")."
  type        = string
}

variable "resource_group_name" {
  description = "Name of the resource group to deploy into."
  type        = string
}

variable "create_resource_group" {
  description = "Create the resource group (true) or use an existing one (false)."
  type        = bool
  default     = true
}

# --- Log Analytics workspace ------------------------------------------------

variable "create_workspace" {
  description = <<-EOT
    Create a new Log Analytics workspace (true) or attach to an existing one
    (false). When false you must set `existing_workspace_id`.
  EOT
  type        = bool
  default     = true
}

variable "existing_workspace_id" {
  description = <<-EOT
    Resource ID of an existing Log Analytics workspace to use when
    `create_workspace = false`. Ignored when creating a workspace.
  EOT
  type        = string
  default     = null
}

variable "dce_public_network_access_enabled" {
  description = <<-EOT
    Allow ingestion to the Data Collection Endpoint over public networks. Set to
    false and attach a Private Link scope (AMPLS) for private-only ingestion —
    the container must then reach the DCE over the private endpoint.
  EOT
  type        = bool
  default     = true
}

variable "workspace_sku" {
  description = "Pricing SKU for a newly-created workspace."
  type        = string
  default     = "PerGB2018"
}

variable "workspace_retention_in_days" {
  description = "Default interactive-retention (days) for a newly-created workspace."
  type        = number
  default     = 30
}

# --- Custom tables ----------------------------------------------------------

variable "table_prefix" {
  description = <<-EOT
    Base name for the F5 custom tables. Each category becomes
    <table_prefix>_<Category>_CL (e.g. F5Telemetry_LTM_CL). The matching DCR
    stream is Custom-<table_prefix>_<Category>_CL. The alert rules, workbooks
    and saved searches this module deploys are automatically rewritten to use
    this prefix, so changing it here keeps the whole stack consistent. Change it
    only if you also update AZURE_STREAM_* in the container environment to match.
  EOT
  type        = string
  default     = "F5Telemetry"
}

variable "table_plan" {
  description = <<-EOT
    Per-table Log Analytics plan. Map keyed by the category suffix (LTM, ASM,
    System, AFM, APM, AVR, Event, DLQ). Valid values: "Analytics" or "Basic".
    Any category omitted defaults to "Analytics". The high-volume LTM request
    log is a common candidate for "Basic".
  EOT
  type        = map(string)
  default     = {}
}

variable "table_retention_in_days" {
  description = <<-EOT
    Optional per-table interactive retention (days), keyed by category suffix.
    Omit a category to inherit the workspace default. `Basic`-plan tables have a
    fixed short interactive retention regardless of this value.
  EOT
  type        = map(number)
  default     = {}
}

variable "table_total_retention_in_days" {
  description = <<-EOT
    Optional per-table total retention (interactive + archive, in days), keyed
    by category suffix. Omit to inherit the workspace default.
  EOT
  type        = map(number)
  default     = {}
}

# --- Identity (service principal) ------------------------------------------

variable "create_app_registration" {
  description = <<-EOT
    Create the Microsoft Entra ID application, service principal and client
    secret the Logstash plugin uses (true). Set false to bring your own
    identity, in which case you provide `existing_principal_object_id` and wire
    its credentials into the container yourself.
  EOT
  type        = bool
  default     = true
}

variable "app_display_name" {
  description = "Display name for the created Entra ID application. Defaults to \"<name_prefix>-logstash-ingest\"."
  type        = string
  default     = null
}

variable "client_secret_expiration_hours" {
  description = "Lifetime of the generated client secret, in hours (default 1 year). Rotate before expiry."
  type        = number
  default     = 8760
}

variable "existing_principal_object_id" {
  description = <<-EOT
    Object (principal) ID of an existing service principal / managed identity to
    grant "Monitoring Metrics Publisher" on the DCR, used when
    `create_app_registration = false`.
  EOT
  type        = string
  default     = null
}

# --- Observability: alerts --------------------------------------------------

variable "create_alerts" {
  description = <<-EOT
    Deploy the ten SRE scheduled-query (log) alert rules (heartbeat, no-data,
    low-ingestion, ingestion latency, LTM 5xx / latency, ASM attack spike,
    device health / saturation). The rule queries are generated from
    `table_prefix` so they always match the tables this module creates.
  EOT
  type        = bool
  default     = true
}

variable "action_group_ids" {
  description = <<-EOT
    Resource IDs of existing Action Groups to notify from every alert rule
    (PagerDuty / email / webhook / Teams). Any action group created by this
    module (`create_action_group = true`) is added automatically. Leave empty
    to create the rules without notifications and wire them up later.
  EOT
  type        = list(string)
  default     = []
}

variable "alert_thresholds" {
  description = <<-EOT
    Tunable thresholds for the alert rules. Any key omitted keeps its default.

      system_min_events         Min System Poller events / 10-min window (#1).
      ltm_min_events            Min LTM events / 15-min window (#3).
      asm_min_events            Min ASM events / 60-min window (#4).
      ingestion_lag_p95_seconds p95 event->index lag threshold, seconds (#5).
      ltm_5xx_threshold_pct     LTM 5xx error-rate threshold, percent (#6).
      ltm_latency_p95_ms        LTM p95 latency threshold, ms (#7).
      asm_critical_threshold    Blocked-Critical events per policy / 5-min (#8).
      device_cpu_threshold_pct  BIG-IP system CPU % threshold (#10).
      device_mem_threshold_pct  BIG-IP system memory % threshold (#10).
  EOT
  type = object({
    system_min_events         = optional(number, 1)
    ltm_min_events            = optional(number, 1)
    asm_min_events            = optional(number, 1)
    ingestion_lag_p95_seconds = optional(number, 300)
    ltm_5xx_threshold_pct     = optional(number, 5)
    ltm_latency_p95_ms        = optional(number, 1000)
    asm_critical_threshold    = optional(number, 25)
    device_cpu_threshold_pct  = optional(number, 85)
    device_mem_threshold_pct  = optional(number, 90)
  })
  default = {}
}

# --- Observability: optional action group -----------------------------------

variable "create_action_group" {
  description = <<-EOT
    Create a basic Azure Monitor Action Group (email receivers) and wire it into
    every alert rule. Set false to only use pre-existing `action_group_ids`.
  EOT
  type        = bool
  default     = false
}

variable "action_group_short_name" {
  description = "Short name (<= 12 chars) for the created action group. Required when create_action_group = true."
  type        = string
  default     = "f5sre"

  validation {
    condition     = length(var.action_group_short_name) <= 12
    error_message = "action_group_short_name must be 12 characters or fewer (Azure limit)."
  }
}

variable "action_group_email_receivers" {
  description = <<-EOT
    Email receivers for the created action group, as a map of receiver name to
    email address (e.g. { oncall = "sre-oncall@example.com" }). Used only when
    create_action_group = true.
  EOT
  type        = map(string)
  default     = {}
}

# --- Observability: workbooks & saved searches ------------------------------

variable "create_workbooks" {
  description = <<-EOT
    Deploy the three SRE Azure Workbooks (LTM traffic & performance, ASM security
    operations, ingestion & pipeline health), bound to the workspace. Table names
    inside the workbook JSON are rewritten to match `table_prefix`.
  EOT
  type        = bool
  default     = true
}

variable "create_saved_searches" {
  description = <<-EOT
    Deploy the reusable KQL cookbook as Log Analytics saved searches / functions
    (top talkers, error budget, latency percentiles, attack triage, cross-module
    pivot, device saturation, DLQ health, ingestion freshness).
  EOT
  type        = bool
  default     = true
}

variable "saved_search_category" {
  description = "Category assigned to the saved searches (groups them in the Logs blade)."
  type        = string
  default     = "F5 Telemetry"
}

variable "tags" {
  description = "Tags applied to all created resources."
  type        = map(string)
  default     = {}
}
