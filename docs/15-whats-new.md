# 15. What's new, by version

The features that change how you write Terraform, version by version. Use it to decide your minimum `required_version` and to spot code written for older releases.

> Latest stable when this guide was written: **Terraform 1.17** (October 2026). Check the [Terraform changelog](https://github.com/hashicorp/terraform/blob/main/CHANGELOG.md) for patch releases and anything newer.

## Timeline

| Version | Released | Highlights |
|---|---|---|
| **1.17** | Oct 2026 | Variables and locals in **provider requirements**; `plan -minimal-refresh` (refresh only resources with proposed changes); **Terraform Policy GA** (`-policies` on plan/apply/query); `mock_provider` for ephemeral resources in tests |
| **1.16** | Aug 2026 | **`import` blocks inside child modules**; actions on `before_destroy`/`after_destroy` with `on_failure = halt \| continue \| taint`; `terraform graph -format=mermaid`; `state show -json`, `workspace list -json` |
| **1.15** | Apr 2026 | **`const` variables** → variables in module `source`/`version`; **`deprecated`** on variables and outputs; **typed outputs** (`type` on `output`); `convert()` function; S3 backend auth via `aws login`; Windows ARM64 builds |
| **1.14** | Nov 2025 | **Actions** (`action` block, `action_trigger` on create/update, `apply -invoke`); **list resources** in `*.tfquery.hcl` + **`terraform query`** (with `-generate-config-out`) |
| **1.13** | Aug 2025 | `terraform stacks` CLI; `variable` blocks in test files for external variables; test teardown in parallel; performance for high-cardinality resources |
| **1.12** | May 2025 | **Import by `identity`**; `&&`/`\|\|` **short-circuit**; `terraform test -parallelism` and `parallel = true` runs; OCI Object Storage backend |
| **1.11** | Feb 2025 | **Write-only arguments** (`*_wo`); S3 native locking (`use_lockfile`) GA, DynamoDB locking deprecated; `test -junit-xml` GA |
| **1.10** | Nov 2024 | **Ephemeral values**: `ephemeral` resources, ephemeral variables/outputs, `ephemeralasnull()`; S3 native locking (experimental) |
| **1.9** | Jun 2024 | **Cross-object references in variable validation**; `templatestring()` |
| **1.8** | Apr 2024 | **Provider-defined functions** (`provider::aws::arn_parse(...)`); cross-type `moved` (with provider support) |
| **1.7** | Jan 2024 | **`removed` block**; **`import` with `for_each`**; **mocking in tests** (`mock_provider`, `override_*`) |
| **1.6** | Oct 2023 | **`terraform test`** (`*.tftest.hcl`); S3 backend overhaul. *Also: license change to BSL (Aug 2023) → OpenTofu fork* |
| **1.5** | Jun 2023 | **`import` blocks** + `-generate-config-out`; **`check` blocks**; `plantimestamp()`, `strcontains()` |
| **1.4** | Mar 2023 | **`terraform_data`** (replaces `null_resource`); `workspace select -or-create` |
| **1.3** | Sep 2022 | **`optional()` object attributes with defaults**; `startswith`/`endswith` |
| **1.2** | May 2022 | **Pre/postconditions**; **`replace_triggered_by`** |
| **1.1** | Dec 2021 | **`moved` blocks**; `nullable` on variables; `cloud` block for HCP Terraform |
| **1.0** | Jun 2021 | Compatibility promises for the 1.x series |

## Minimum version recommendations

| You use... | `required_version` |
|---|---|
| `optional()` with defaults | `>= 1.3` |
| `import` / `check` blocks | `>= 1.5` |
| `terraform test` | `>= 1.6` |
| Mocks, `removed`, `import` `for_each` | `>= 1.7` |
| Ephemeral values | `>= 1.10` |
| Write-only arguments, S3 `use_lockfile` GA | `>= 1.11` |
| `const`/`deprecated`/typed outputs | `>= 1.15` |
| Child-module `import` | `>= 1.16` |

This repo's examples use `>= 1.11` so they can show ephemeral values and write-only arguments while staying usable by teams a few versions behind.

## Spotting legacy code

| You see | Modern replacement |
|---|---|
| `"${var.x}"` alone as a value | `var.x` |
| `null_resource` + `triggers` | `terraform_data` + `triggers_replace` |
| `terraform taint` | `terraform apply -replace=ADDR` |
| `terraform import` CLI in docs/runbooks | `import` blocks |
| `terraform state mv` in runbooks | `moved` blocks |
| `terraform state rm` | `removed` blocks |
| `dynamodb_table` in S3 backend | `use_lockfile = true` |
| Inline `ingress {}` / `egress {}` on security groups | `aws_vpc_security_group_*_rule` resources |
| `lookup(map, key)` without default | `map[key]` |
| `list(...)` / `map(...)` functions | `tolist()` / `tomap()` or literals |
| Variables with `type = any` and lots of `lookup`/`try` | Typed `object()` with `optional()` |
| Secrets passed through `sensitive` variables to resources | Cloud-managed secrets, ephemeral + write-only |
| `depends_on` for ordering simple references | Implicit references |
