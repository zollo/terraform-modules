# Terraform Module Standards

Every module in this repository follows the same structure and conventions so
that consumers, reviewers, and tooling can rely on a predictable shape. This
document is the contract; [`CONTRIBUTING.md`](../CONTRIBUTING.md) is the
step-by-step for adding one.

## Repository layout

```
terraform-modules/
├── README.md                 # repo overview + module catalog
├── CONTRIBUTING.md           # how to author / change a module
├── docs/
│   └── module-standards.md   # this file
├── .editorconfig
├── .gitignore
└── modules/
    └── <module-name>/        # one directory per module (the reusable unit)
```

Modules are **not** versioned in separate repos; they live here and are
referenced with a subdirectory source and a git ref:

```hcl
module "example" {
  source = "github.com/zollo/terraform-modules//modules/<module-name>?ref=v1.2.0"
}
```

## Module naming

- Lower-case, hyphen-separated.
- Prefixed by cloud/provider when provider-specific: `azure-…`, `aws-…`.
- Describe the *thing deployed*, not the implementation:
  `azure-f5-logstash-telemetry`, not `azure-dcr-and-tables`.

## Required files in every module

| File | Purpose | Required |
| ---- | ------- | -------- |
| `README.md` | What it creates, usage, inputs, outputs, caveats. | ✅ |
| `versions.tf` | `terraform` block: `required_version` + `required_providers` (with version constraints). | ✅ |
| `variables.tf` | All input variables, each with `description` and `type`; `validation` where it prevents foot-guns. | ✅ |
| `outputs.tf` | All outputs, each with a `description`; `sensitive = true` where appropriate. | ✅ |
| `main.tf` | Primary resources / entry point. | ✅ |
| `locals.tf` | Derived values and computed data structures. | when non-trivial |
| `<domain>.tf` | Additional resources grouped by concern (e.g. `dcr.tf`, `identity.tf`, `alerts.tf`). | as needed |
| `examples/` | At least one runnable example (`examples/complete`). | ✅ |
| `files/` or `templates/` | Static assets (`file()`) or `templatefile()` templates. | as needed |

> **No `provider` blocks inside a module.** A module declares *required*
> providers in `versions.tf` and inherits *configured* providers from the root.
> Provider blocks belong only in `examples/` and consumer root modules.

## Conventions

### Variables
- Every variable has a `description` and an explicit `type`.
- Prefer typed objects with `optional(...)` defaults over loose `map(any)` for
  structured settings (see `alert_thresholds` in `azure-f5-logstash-telemetry`).
- Use `validation` blocks to reject bad input early (name lengths, regex, enum).
- Boolean feature toggles are named `create_<thing>` / `enable_<thing>` and
  default to the most common choice.

### Naming resources
- Resource names derive from a `name_prefix` (or `name`) input, never hard-coded.
- Use `for_each` (keyed maps) over `count` for sets of similar resources so
  additions/removals don't churn unrelated instances.

### Bring-your-own
- Support reusing existing infrastructure via `create_* = false` +
  `existing_*_id`, guarded by a `precondition` that fails fast on an
  inconsistent combination.

### Outputs
- Surface every id/name a consumer might wire into other systems.
- Mark secrets `sensitive = true`.
- Provide convenience outputs (e.g. a paste-ready env fragment) where they save
  the consumer real work.

### Assets & templating
- Static assets referenced by `file()` live under `files/`; parameterized
  templates rendered by `templatefile()` live under `templates/`.
- When an asset embeds environment-specific values (e.g. table names), rewrite
  them from a variable at plan time rather than committing multiple copies.

### Formatting & validation
- `terraform fmt -recursive` must be clean.
- `terraform validate` must pass in each `examples/*` directory (requires
  provider download from the public registry).
- Keep provider version constraints in a supported, tested range.

## Documentation

Each module README documents, in order: what it creates (table + diagram),
why the resource shape is what it is, usage, BYO options, a full inputs table,
a full outputs table, and notes/caveats. Keep the inputs/outputs tables in sync
with the code (or generate them with `terraform-docs`).
