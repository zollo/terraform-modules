# Contributing a module

This repo is a **monorepo of reusable Terraform modules**. Read
[`docs/module-standards.md`](docs/module-standards.md) first — it defines the
structure every module must follow. This file is the practical checklist.

## Adding a new module

1. **Create the directory** under `modules/<module-name>/` (lower-case,
   hyphenated, provider-prefixed — e.g. `azure-…`).

2. **Scaffold the required files:**

   ```
   modules/<module-name>/
   ├── README.md
   ├── versions.tf          # terraform{} + required_providers
   ├── variables.tf
   ├── main.tf
   ├── locals.tf            # if you have derived values
   ├── outputs.tf
   ├── <domain>.tf          # group extra resources by concern
   ├── files/ | templates/  # static assets / templatefile templates
   └── examples/
       └── complete/
           ├── main.tf      # provider blocks + a module {} call
           └── README.md
   ```

3. **Do not put `provider` blocks in the module.** Declare required providers in
   `versions.tf`; configure them only in `examples/` and consumer roots.

4. **Write at least one runnable example** in `examples/complete` that exercises
   the common path.

5. **Update the module catalog** in the root [`README.md`](README.md).

## Before you open a PR

```bash
cd modules/<module-name>

# 1. Formatting (must be clean)
terraform fmt -recursive

# 2. Validate the module via an example (downloads providers)
cd examples/complete
terraform init -backend=false
terraform validate
```

- Every variable and output has a `description`.
- Secrets are `sensitive = true`.
- Names derive from an input prefix; nothing environment-specific is hard-coded.
- BYO paths (`create_* = false` + `existing_*_id`) are guarded by a
  `precondition`.
- README inputs/outputs tables match the code.

## Versioning

Consumers pin a module by git ref:

```hcl
source = "github.com/zollo/terraform-modules//modules/<module-name>?ref=v1.2.0"
```

Tag releases `vMAJOR.MINOR.PATCH`. A breaking change to any module's inputs,
outputs, or created resources is a MAJOR bump — call it out in the PR.
