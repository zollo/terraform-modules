# azure-f5-logstash-telemetry

Terraform module that provisions **the complete Azure footprint** for the
[`logstash-azure-proxy`](https://github.com/zollo/logstash-azure-proxy) F5
telemetry pipeline — both the **ingestion path** the container needs and the
**SRE observability layer** (alerts, dashboards, saved queries) that operates it.

It consolidates what previously lived across three formats in that repo — a
Terraform config, an ARM alerts template, and hand-imported workbook / KQL files
— into one reusable, standardized module.

## What it creates

```
                    ┌───────────────────────────────────────────────────────┐
                    │                Resource group (optional)               │
   Logstash  ─POST─▶│  Data Collection Endpoint (DCE)                        │
  (SP auth) │       │        │ logs-ingestion URI                            │
            │       │        ▼                                               │
            │       │   Data Collection Rule (DCR) ─▶ Log Analytics workspace│
            │       │   • one stream per category      ┌──────────────────┐  │
            │       │   • identity transform (source)  │ F5Telemetry_*_CL  │  │
            │       │        └────────────────────────▶│ tables (×8)       │  │
            │       │   Entra ID app + SP + secret     └──────────────────┘  │
            └───────┤   └─ "Monitoring Metrics Publisher" on DCR             │
                    │                                                        │
                    │   Observability (toggleable):                          │
                    │   • 10 scheduled-query alert rules                      │
                    │   • 3 Azure Workbooks (LTM / ASM / Ingestion health)    │
                    │   • 8 saved searches (KQL cookbook, as functions)       │
                    │   • optional email Action Group                         │
                    └───────────────────────────────────────────────────────┘
```

| Resource | Terraform type | Notes |
| -------- | -------------- | ----- |
| Resource group *(optional)* | `azurerm_resource_group` | `create_resource_group` |
| Log Analytics workspace *(optional)* | `azurerm_log_analytics_workspace` | `create_workspace`, or bring your own |
| Custom `_CL` tables (×8) | `azapi_resource` | Explicitly-schema'd, one per F5 category + DLQ |
| Data Collection Endpoint | `azurerm_monitor_data_collection_endpoint` | The logs-ingestion endpoint |
| Data Collection Rule | `azurerm_monitor_data_collection_rule` | Stream + data-flow per table, identity transform |
| Entra ID app / SP / secret *(optional)* | `azuread_application` / `_service_principal` / `_application_password` | The plugin's identity |
| Role assignment | `azurerm_role_assignment` | *Monitoring Metrics Publisher* on the DCR |
| Alert rules (×10) *(optional)* | `azurerm_monitor_scheduled_query_rules_alert_v2` | `create_alerts` |
| Workbooks (×3) *(optional)* | `azurerm_application_insights_workbook` | `create_workbooks` |
| Saved searches (×8) *(optional)* | `azurerm_log_analytics_saved_search` | `create_saved_searches` |
| Action group *(optional)* | `azurerm_monitor_action_group` | `create_action_group` |

## Why this shape

The `logstash-azure-proxy` ships via the
`microsoft-sentinel-log-analytics-logstash-output-plugin`, which writes through
the **Logs Ingestion API with Data Collection Rules** — the modern replacement
for the retired HTTP Data Collector API. That drives the ingestion resource set:

- **DCE + DCR** replace the workspace-key endpoint. The DCR holds an *explicit,
  typed schema* per table (no `_s`/`_d` suffix guessing) and can transform at
  ingest.
- **Custom tables are pre-created with a schema** — the API will not auto-create
  columns. Fields the pipeline sends that aren't declared here are **dropped at
  ingestion**, so extend `locals.tf` when you extend the pipeline.
- **An Entra ID service principal** replaces the shared key; it needs
  *Monitoring Metrics Publisher* on the DCR to push data.

The **observability layer** used to be deployed by hand (ARM `az deployment`,
"paste JSON into the workbook Advanced Editor", `az monitor ... saved-search`).
This module standardizes all of it into Terraform and — importantly — **generates
every alert query, workbook, and saved search from `table_prefix`**, so changing
the prefix no longer means find-and-replacing table names across a dozen files.

## Usage

```hcl
module "f5_telemetry" {
  source = "github.com/zollo/terraform-modules//modules/azure-f5-logstash-telemetry"

  name_prefix         = "f5tel"
  location            = "eastus2"
  resource_group_name = "rg-f5tel"

  # Tier the high-volume LTM request log down to Basic logs.
  table_plan = { LTM = "Basic" }

  # Create a notifying action group and wire it into the alert rules.
  create_action_group          = true
  action_group_email_receivers = { oncall = "sre-oncall@example.com" }

  tags = { project = "logstash-azure-proxy" }
}
```

Runnable examples: [`examples/complete`](examples/complete) (full stack) and
[`examples/minimal`](examples/minimal) (ingestion only, into an existing
workspace with a bring-your-own identity).

```bash
cd examples/complete
export ARM_SUBSCRIPTION_ID=<your-sub>    # or `az login` context
terraform init
terraform apply -var 'location=eastus2' -var 'resource_group_name=rg-f5tel'
```

### Wire the outputs into the container

```bash
terraform output container_env          # AZURE_TENANT_ID / CLIENT_ID / DCE_URI / DCR_IMMUTABLE_ID
terraform output -raw client_secret     # AZURE_CLIENT_SECRET (sensitive)
```

Drop those into the container's `.env`. The `AZURE_STREAM_*` variables already
default to the stream names this module creates, so you only need to set them if
you changed `table_prefix`.

> **Secret handling.** `client_secret` is a Terraform output and lands in state —
> keep state in a secured remote backend. For production prefer a **user-assigned
> managed identity** (`create_app_registration = false` + `existing_principal_object_id`)
> or load the secret into the **Logstash keystore** rather than a plaintext `.env`.

## Bring-your-own (BYO) options

| Want to reuse… | Set | And provide |
| -------------- | --- | ----------- |
| An existing resource group | `create_resource_group = false` | `resource_group_name` (must exist) |
| An existing workspace | `create_workspace = false` | `existing_workspace_id` |
| An existing identity (e.g. UAMI) | `create_app_registration = false` | `existing_principal_object_id` |
| An existing action group | *(leave `create_action_group = false`)* | `action_group_ids = [".../actionGroups/..."]` |

## Inputs

| Name | Type | Default | Description |
| ---- | ---- | ------- | ----------- |
| `name_prefix` | string | `f5tel` | Prefix for all resource names. |
| `location` | string | — | Azure region (**required**). |
| `resource_group_name` | string | — | Resource group to deploy into (**required**). |
| `create_resource_group` | bool | `true` | Create the RG or use existing. |
| `create_workspace` | bool | `true` | Create a workspace or attach to `existing_workspace_id`. |
| `existing_workspace_id` | string | `null` | Workspace resource ID when `create_workspace = false`. |
| `dce_public_network_access_enabled` | bool | `true` | Allow public-network ingestion to the DCE (set `false` for Private Link). |
| `workspace_sku` | string | `PerGB2018` | SKU for a new workspace. |
| `workspace_retention_in_days` | number | `30` | Default retention for a new workspace. |
| `table_prefix` | string | `F5Telemetry` | Base name → `<prefix>_<Category>_CL`; also rewrites alert/workbook/query table names. |
| `table_plan` | map(string) | `{}` | Per-category plan (`Analytics`/`Basic`). |
| `table_retention_in_days` | map(number) | `{}` | Per-category interactive retention. |
| `table_total_retention_in_days` | map(number) | `{}` | Per-category total (archive) retention. |
| `create_app_registration` | bool | `true` | Create the Entra ID app/SP/secret. |
| `app_display_name` | string | `null` | App display name (defaults to `<name_prefix>-logstash-ingest`). |
| `client_secret_expiration_hours` | number | `8760` | Client-secret lifetime. |
| `existing_principal_object_id` | string | `null` | SP/MI object id when BYO identity. |
| `create_alerts` | bool | `true` | Deploy the 10 scheduled-query alert rules. |
| `action_group_ids` | list(string) | `[]` | Existing action groups to notify from every alert. |
| `alert_thresholds` | object | `{}` | Per-rule tunable thresholds (see below). |
| `create_action_group` | bool | `false` | Create a basic email action group and wire it into the alerts. |
| `action_group_short_name` | string | `f5sre` | Short name (≤12 chars) for the created action group. |
| `action_group_email_receivers` | map(string) | `{}` | `name => email` receivers for the created action group. |
| `create_workbooks` | bool | `true` | Deploy the 3 SRE workbooks. |
| `create_saved_searches` | bool | `true` | Deploy the KQL cookbook as saved searches/functions. |
| `saved_search_category` | string | `F5 Telemetry` | Category for the saved searches. |
| `tags` | map(string) | `{}` | Tags on all created resources. |

### `alert_thresholds` keys

| Key | Default | Rule |
| --- | ------- | ---- |
| `system_min_events` | `1` | #1 System heartbeat |
| `ltm_min_events` | `1` | #3 LTM low ingestion |
| `asm_min_events` | `1` | #4 ASM low ingestion |
| `ingestion_lag_p95_seconds` | `300` | #5 Ingestion latency |
| `ltm_5xx_threshold_pct` | `5` | #6 LTM 5xx error rate |
| `ltm_latency_p95_ms` | `1000` | #7 LTM p95 latency |
| `asm_critical_threshold` | `25` | #8 ASM attack spike |
| `device_cpu_threshold_pct` | `85` | #10 Device saturation (CPU) |
| `device_mem_threshold_pct` | `90` | #10 Device saturation (memory) |

## Outputs

| Name | Sensitive | Maps to container var |
| ---- | --------- | --------------------- |
| `tenant_id` | no | `AZURE_TENANT_ID` |
| `client_id` | no | `AZURE_CLIENT_ID` |
| `client_secret` | **yes** | `AZURE_CLIENT_SECRET` |
| `data_collection_endpoint_uri` | no | `AZURE_DCE_URI` |
| `dcr_immutable_id` | no | `AZURE_DCR_IMMUTABLE_ID` |
| `stream_names` | no | `AZURE_STREAM_*` (only if `table_prefix` changed) |
| `table_names` | no | — (informational) |
| `workspace_id` | no | — (informational) |
| `alert_rule_ids` / `alert_rule_names` | no | — (map, empty if alerts disabled) |
| `workbook_ids` | no | — (map, empty if workbooks disabled) |
| `saved_search_ids` | no | — (map, empty if saved searches disabled) |
| `action_group_id` | no | — (null unless created) |
| `container_env` | no | paste-ready `.env` fragment (secret excluded) |

## Alert catalog

All rules use the reliable no-data pattern (a bare `summarize count()` returns
one row even on empty input, so genuine zero data trips a `LessThan` threshold)
and `skip_query_validation` so deployment succeeds before a table's first write.

| # | Rule (`alerts` key) | Sev | Window | Fires when |
| - | ------------------- | --- | ------ | ---------- |
| 1 | `system_heartbeat` | 1 | 10m | No periodic System Poller data — primary "proxy/F5 down" signal |
| 2 | `ingestion_stopped` | 0 | 15m | No events of any category — full outage |
| 3 | `ltm_low_ingestion` | 2 | 15m | LTM volume below floor |
| 4 | `asm_low_ingestion` | 3 | 60m | ASM volume below floor (sparse-tolerant) |
| 5 | `ingestion_latency` | 2 | 15m | p95 event→index lag too high |
| 6 | `ltm_5xx_error_rate` | 1 | 15m | 5xx share over threshold (volume-guarded) |
| 7 | `ltm_latency_degraded` | 2 | 15m | p95 `response_ms` over threshold |
| 8 | `asm_critical_attack_spike` | 2 | 5m | Blocked-Critical events per policy over threshold (30m mute) |
| 9 | `device_health_degraded` | 1 | 15m | Failover/sync state abnormal (per device) |
| 10 | `device_saturation` | 2 | 15m | Latest snapshot CPU/mem over threshold (per device) |

> Rule #8 sets a mute window; Azure disallows a mute window together with
> auto-mitigation, so that single rule runs with `auto_mitigation_enabled = false`
> while the rest auto-resolve.

## Saved searches (functions)

Each KQL file is saved as a workspace function you can call like a table:

| Function alias | Source | Answers |
| -------------- | ------ | ------- |
| `F5_IngestionFreshness` | `ingestion-freshness.kql` | Last event + lag per table |
| `F5_TopTalkers` | `top-talkers.kql` | Busiest client IPs / VS / URIs |
| `F5_LtmErrorBudget` | `ltm-error-budget.kql` | Success rate vs. SLO |
| `F5_LtmLatencyPercentiles` | `ltm-latency-percentiles.kql` | p50/p95/p99 `response_ms` |
| `F5_AsmAttackTriage` | `asm-attack-triage.kql` | Top attackers / types / signatures |
| `F5_PivotByClientIp` | `pivot-by-client-ip.kql` | One IP across LTM/ASM/AFM |
| `F5_DeviceSaturation` | `device-saturation.kql` | Latest CPU/mem per BIG-IP |
| `F5_DlqHealth` | `dlq-health.kql` | Failed-to-process events |

## Table schemas

Column definitions live in [`locals.tf`](locals.tf) and mirror the pipeline:
every table gets `TimeGenerated` + the normalized cross-module `f5_*` columns;
per-category columns add module-native fields (LTM request attributes, ASM
violation arrays as `dynamic`, System saturation metrics + nested `dynamic`
snapshots); the DLQ table has its own `f5_dlq_*` shape. Adding a field to a
module in the pipeline? Add it to the matching list in `locals.tf` and
`terraform apply` — the DCR stream and the table update together.

## Notes & caveats

- **`terraform validate` requires provider downloads** from the public registry.
- The observability assets in [`files/`](files) are copied verbatim from
  `logstash-azure-proxy/azure/`; table names within them are rewritten to
  `table_prefix` at plan time via `replace()`.
- Workbook resource names are deterministic GUIDs (`uuidv5`) derived from
  `name_prefix`, so they stay stable across applies.
- Deleting a table in Terraform deletes it in Azure (and its data). Review plans
  carefully.
