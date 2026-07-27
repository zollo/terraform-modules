# Minimal example

Ingestion path **only**, deployed into an **existing** Log Analytics workspace
with a **bring-your-own identity** (e.g. a user-assigned managed identity). No
alerts, workbooks, or saved searches — useful when a central team already owns
the workspace and the observability layer.

```bash
export ARM_SUBSCRIPTION_ID=<your-sub>
terraform init
terraform apply \
  -var 'location=eastus2' \
  -var 'resource_group_name=rg-f5tel' \
  -var 'existing_workspace_id=/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.OperationalInsights/workspaces/law-shared' \
  -var 'existing_principal_object_id=<sp-or-mi-object-id>'
```

The identity referenced by `existing_principal_object_id` is granted
*Monitoring Metrics Publisher* on the created DCR so it can push telemetry.
