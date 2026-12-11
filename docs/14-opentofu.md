# 14. OpenTofu

[OpenTofu](https://opentofu.org) is the open-source (MPL-2.0) fork of Terraform created in 2023 after HashiCorp moved Terraform to the Business Source License. It's governed under the Linux Foundation and was accepted into the CNCF in 2025. It reads the same HCL, uses the same providers, and writes a compatible state format. **Most of this guide applies unchanged**; this chapter covers where the two differ.

## When the differences matter

| You care about... | Consider |
|---|---|
| Open-source license, vendor neutrality | OpenTofu |
| HCP Terraform / Terraform Enterprise, Stacks, Sentinel, HashiCorp support | Terraform |
| State encryption without a wrapper | OpenTofu |
| Newest HashiCorp-only features (actions, list resources/`terraform query`, Terraform Policy) | Terraform |
| Provider `for_each`, dynamic `prevent_destroy` | OpenTofu |

## OpenTofu-only features (selection)

| Version | Feature |
|---|---|
| 1.7 | **Client-side state and plan encryption** (`terraform { encryption { ... } }`) with PBKDF2, AWS KMS, GCP KMS, OpenBao keys |
| 1.7 | Provider-defined functions (also in Terraform 1.8), `removed` block, loopable `import` blocks |
| 1.8 | Early variable/local evaluation in `backend`, module `source`/`version` (Terraform got `const` variables in 1.15); `.tofu` file extension overrides `.tf` |
| 1.9 | **Provider `for_each`**: one provider configuration per region/account from a map; `-exclude` flag (inverse of `-target`) |
| 1.10 | OCI registries for providers and modules; native S3 locking; OpenTelemetry tracing |
| 1.11 | `enabled` meta-argument (cleaner alternative to `count = x ? 1 : 0`); ephemeral resources and write-only attributes |
| 1.12 | `prevent_destroy` from variables; `lifecycle { destroy = false }`; import by identity; `init` records checksums for all platforms automatically |
| 1.13 | `convert`/`assume*` planning functions; experimental built-in linting and symbol libraries; Windows ARM64 |

### State encryption example

```hcl
terraform {
  encryption {
    key_provider "aws_kms" "main" {
      kms_key_id = "alias/tofu-state"
      region     = "eu-south-1"
      key_spec   = "AES_256"
    }
    method "aes_gcm" "main" {
      keys = key_provider.aws_kms.main
    }
    state {
      method   = method.aes_gcm.main
      enforced = true
    }
    plan {
      method   = method.aes_gcm.main
      enforced = true
    }
  }
}
```

Encryption is client-side: the backend only ever sees ciphertext. Plan migrations carefully (there's a `fallback` mechanism for rotating keys or enabling encryption on existing state).

### Provider `for_each` example

```hcl
variable "regions" {
  type    = set(string)
  default = ["eu-south-1", "eu-west-1"]
}

provider "aws" {
  alias    = "by_region"
  for_each = var.regions
  region   = each.key
}

module "baseline" {
  source   = "./modules/baseline"
  for_each = var.regions
  providers = {
    aws = aws.by_region[each.key]
  }
}
```

## Terraform-only features (selection)

- `cloud` block / HCP Terraform integration, Stacks, Sentinel, `terraform stacks` CLI *(1.13)*
- Actions (`action` block, `action_trigger`, `-invoke`) *(1.14, destroy events 1.16)*
- List resources and `terraform query` *(1.14)*
- `import` blocks inside child modules *(1.16)*
- `deprecated` on variables/outputs, typed outputs *(1.15)*
- Variables in provider requirements, `-minimal-refresh`, Terraform Policy GA *(1.17)*

The two projects also implement some features **with different syntax** (early evaluation vs `const` variables, for example), so check before copying snippets between them.

## Compatibility notes

- **Providers**: the same provider binaries work with both. OpenTofu uses its own registry (`registry.opentofu.org`) that mirrors providers; `hashicorp/aws` resolves on both.
- **State**: OpenTofu can read Terraform state from the versions it forked from and later ones in most cases; moving back from OpenTofu to Terraform is possible as long as you haven't used OpenTofu-only features (especially state encryption) and Terraform's version isn't older than what wrote the state.
- **Lock file**: provider hashes are the same; the registry host differs in some fields. Re-lock after switching.
- **Files**: `.tofu` files are read by OpenTofu only and override `.tf` files with the same name, which is a clean way to keep tool-specific code side by side.
- **Tests**: both have `test` commands with similar syntax, including mock providers and overrides; details and version support differ, so run your test suite under both if you support both.

## Migrating Terraform → OpenTofu

1. Check your Terraform version: migrating from the same or an older minor than OpenTofu's supported baseline is smoothest. Read OpenTofu's migration guide for your exact version.
2. Back up state (`terraform state pull > backup.tfstate`).
3. Install `tofu`; in a branch, run `tofu init -upgrade` in one stack.
4. `tofu plan` → must show **no changes**.
5. `tofu apply` (writes state with OpenTofu) only when plan is clean.
6. Update CI (`opentofu/setup-opentofu` action), pre-commit hooks (`pre-commit-terraform` supports OpenTofu), and docs.
7. Roll out stack by stack.

## Version-agnostic writing tips

If you maintain modules used by both tools:

- Stick to features both support (most of this guide).
- Put tool-specific code in `.tofu` files (OpenTofu) and keep `.tf` Terraform-compatible.
- Test with both CLIs in CI (`matrix: tool: [terraform, tofu]`).
