# Complete example

Provisions the **full F5 telemetry stack**: the ingestion path (workspace,
custom tables, DCE/DCR, Entra ID identity) plus the observability layer (10
alert rules, 3 workbooks, 8 saved-search functions) and a notifying email
action group.

```bash
export ARM_SUBSCRIPTION_ID=<your-sub>   # or an `az login` context
terraform init
terraform apply \
  -var 'location=eastus2' \
  -var 'resource_group_name=rg-f5tel'
```

Then wire the container:

```bash
terraform output container_env          # non-sensitive AZURE_* lines
terraform output -raw client_secret     # the secret, on its own
terraform output alert_rule_names       # what got created
```
