# terraform-modules

A monorepo of **reusable, standardized Terraform modules** for zollo
infrastructure. Every module follows one predictable shape — see
[`docs/module-standards.md`](docs/module-standards.md) — so consumers, reviewers,
and tooling always know where to look.

## Module catalog

| Module | Provider(s) | What it deploys |
| ------ | ----------- | --------------- |
| [`azure-f5-logstash-telemetry`](modules/azure-f5-logstash-telemetry) | azurerm, azapi, azuread | The full Azure footprint for the `logstash-azure-proxy` F5 telemetry pipeline: Log Analytics workspace, custom `_CL` tables, Data Collection Endpoint/Rule, Entra ID ingest identity, plus the SRE observability layer (10 alert rules, 3 workbooks, 8 saved-search functions, optional action group). |

## Using a module

Reference a module by subdirectory and pin it to a released tag:

```hcl
module "f5_telemetry" {
  source = "github.com/zollo/terraform-modules//modules/azure-f5-logstash-telemetry?ref=v1.0.0"

  name_prefix         = "f5tel"
  location            = "eastus2"
  resource_group_name = "rg-f5tel"
}
```

Each module documents its inputs, outputs, and runnable examples in its own
`README.md`.

## Repository layout

```
terraform-modules/
├── README.md                 # you are here — repo overview + module catalog
├── CONTRIBUTING.md           # how to author / change a module
├── docs/
│   └── module-standards.md   # the standard structure every module follows
├── .editorconfig
├── .gitignore
└── modules/
    └── azure-f5-logstash-telemetry/
        ├── README.md
        ├── versions.tf  variables.tf  locals.tf  outputs.tf
        ├── main.tf  tables.tf  dcr.tf  identity.tf
        ├── alerts.tf  workbooks.tf  saved_searches.tf  action_group.tf
        ├── files/                # workbook JSON + KQL assets
        └── examples/{complete,minimal}/
```

## Conventions at a glance

- **One directory per module** under `modules/`; modules are versioned by git
  tag, not separate repos.
- **No `provider` blocks inside modules** — they declare *required* providers in
  `versions.tf` and inherit configured ones from the root. Provider config lives
  in `examples/` and consumer roots.
- **`terraform fmt -recursive` clean**, every variable/output described, secrets
  marked `sensitive`, names derived from an input prefix.
- **Bring-your-own** support (`create_* = false` + `existing_*_id`) guarded by
  `precondition`s.

See [`CONTRIBUTING.md`](CONTRIBUTING.md) to add a module.

## Development

```bash
# Format everything
terraform fmt -recursive

# Validate a module through one of its examples (downloads providers)
cd modules/<module-name>/examples/complete
terraform init -backend=false && terraform validate
```
