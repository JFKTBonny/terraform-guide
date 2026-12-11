# 4. Module design

A module is an **interface** around an opinion. Good modules make the right thing easy and the wrong thing hard; bad modules are thin wrappers that rename arguments and add a layer of indirection.

## When to write a module

Write one when at least one is true:

- The same **combination** of resources appears in several places (bucket + encryption + policy + public access block).
- You want to **encode a standard** (all buckets encrypted, all roles with a permissions boundary).
- A concept has a clear **boundary** and a small interface (a service = task definition + service + target group + alarms).

Don't write one to wrap a single resource with the same arguments, or to "organize" a stack that's only used once. Use files for that.

## Kinds of modules

| Kind | Purpose | Example in this repo |
|---|---|---|
| **Resource module** | Secure, opinionated version of one concept | [`modules/s3-bucket`](../modules/s3-bucket) |
| **Utility module** | No resources, just logic (naming, tagging, CIDR math) | [`modules/naming`](../modules/naming) |
| **Composition module** | Wires resource modules into a product (network + db + service) | a `live/*` stack is effectively one |
| **Identity module** | Roles/policies for a specific actor | [`modules/github-oidc-role`](../modules/github-oidc-role) |

Keep nesting shallow: **compositions call resource modules; resource modules rarely call other modules.** Deep trees are hard to refactor and hard to read in plans.

## Designing the interface

### Inputs

- **Required inputs**: only what the module can't reasonably decide (`name`, `vpc_id`).
- **Optional inputs** with **secure defaults**: encryption on, public access off, deletion protection on in prod.
- Prefer **one structured object** over ten loosely related scalars, using `optional()` for defaults:

```hcl
variable "lifecycle_rules" {
  description = "Object lifecycle rules, keyed by rule id."
  type = map(object({
    prefix                    = optional(string, "")
    expiration_days           = optional(number)
    noncurrent_expiration_days = optional(number, 90)
    transition_to_ia_days     = optional(number)
  }))
  default = {}
}
```

- **Validate** everything a caller could get wrong; error messages should say what to do.
- Avoid "escape hatches" that pass raw blocks through (`extra_settings = any`). They destroy the module's guarantees and its type checking.
- Don't expose toggles for security controls you never want off. If you must, name them honestly: `allow_public_access_i_know_what_im_doing = false` is better than `public = false`.

### Outputs

- Output **identifiers** (`id`, `arn`, `name`) and anything a caller needs to wire the next thing (security group id, role arn, DNS name).
- It's fine to output the whole resource for flexibility (`output "bucket" { value = aws_s3_bucket.this }`), but then every attribute becomes part of your API.
- Mark outputs `sensitive` when they derive from sensitive data. Terraform errors if you forget.

### Providers in modules

- **Declare** requirements in `versions.tf` with a **minimum**, not a pessimistic pin, so callers have room to upgrade:

```hcl
terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}
```

- **Never configure** providers (`provider "aws" { region = ... }`) inside a reusable module. A module with its own provider block can't be used with `for_each`/`count`/`depends_on`, and it can't be removed from config without breaking destroys.
- For multiple configurations (two regions, two accounts), declare **configuration aliases** and let the caller pass them:

```hcl
# modules/cdn/versions.tf
terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      version               = ">= 6.0"
      configuration_aliases = [aws.us_east_1]   # ACM certs for CloudFront live in us-east-1
    }
  }
}

# caller
module "cdn" {
  source = "../../modules/cdn"
  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }
}
```

> AWS provider 6.x adds a `region` argument on most resources, so one provider configuration can manage several regions. For simple multi-region modules that's now often cleaner than aliases.

## Sources and versioning

```hcl
module "a" { source = "../../modules/naming" }                         # local path: versioned with the repo

module "b" {                                                           # public or private registry
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"
}

module "c" {                                                           # git over HTTPS, pinned to a tag
  source = "git::https://github.com/acme/terraform-modules.git//s3-bucket?ref=s3-bucket/v2.3.1"
}

module "d" {                                                           # git pinned to a commit (immutable)
  source = "git::https://github.com/acme/terraform-modules.git//s3-bucket?ref=4f1c2ab9e0d3..."
}
```

- `//subdir` selects a directory inside the repo.
- **Never** reference a branch (`?ref=main`). The same code can then produce different plans on different days.
- Registry modules support `version` constraints; git sources don't (the `ref` *is* the version).
- **1.15+**: with `const` variables, `source` and `version` can come from variables, useful for platform teams rolling out module versions per environment:

```hcl
variable "s3_module_version" {
  type  = string
  const = true
}

module "bucket" {
  source  = "app.terraform.io/acme/s3-bucket/aws"
  version = var.s3_module_version
}
```

### Version constraint cheat sheet

| Constraint | Allows | Use in |
|---|---|---|
| `= 2.3.1` | exactly 2.3.1 | rarely: when you must freeze |
| `~> 2.3` | `>= 2.3, < 3.0` | **root modules**: safe minor upgrades |
| `~> 2.3.1` | `>= 2.3.1, < 2.4.0` | root modules, conservative |
| `>= 2.3` | anything newer | **reusable modules**: give callers room |
| `>= 2.3, < 4.0` | explicit range | modules tested against two majors |

## Composition patterns

### Pass outputs to inputs

```hcl
module "network" {
  source = "../../modules/network"
  name   = module.naming.prefix
  cidr   = "10.20.0.0/16"
}

module "database" {
  source     = "../../modules/postgres"
  name       = module.naming.prefix
  vpc_id     = module.network.vpc_id
  subnet_ids = module.network.private_subnet_ids
}
```

### Module `for_each`

```hcl
module "service" {
  source   = "../../modules/service"
  for_each = var.services          # map(object(...)) with optional() defaults

  name   = "${module.naming.prefix}-${each.key}"
  image  = each.value.image
  public = each.value.public
}

output "service_urls" {
  value = { for k, m in module.service : k => m.url }
}
```

### Dependency inversion

Let the caller create shared things and pass them in, instead of having every module create its own:

```hcl
# Not this: every module creates its own KMS key and log bucket
# This: the composition creates them once and passes ARNs in
module "bucket" {
  source      = "../../modules/s3-bucket"
  kms_key_arn = aws_kms_key.data.arn
  log_bucket  = module.log_archive.id
}
```

## Evolving a module without breaking callers

| Change | Breaking? | How to ship it safely |
|---|---|---|
| Add optional input with default | no | minor release |
| Add output | no | minor release |
| Rename a resource inside | **yes** (destroy/create) unless... | add a `moved` block in the module; minor release |
| Switch `count` → `for_each` inside | **yes** unless... | `moved` blocks for each index → key; minor release |
| Rename input | yes | add new input, keep old one with `deprecated` *(1.15)*, map old → new, remove in next major |
| Remove output | yes | `deprecated` *(1.15)* for one minor, remove in next major |
| Change default to something stricter | behaviour change | major, or minor with loud changelog |
| Bump minimum provider major | yes for callers on older majors | major |

```hcl
# Graceful input rename (1.15+)
variable "bucket_name" {
  type       = string
  default    = null
  deprecated = "Use 'name' instead. 'bucket_name' will be removed in v3.0.0."
}

variable "name" {
  type    = string
  default = null
}

locals {
  name = coalesce(var.name, var.bucket_name)
}
```

Since **1.16**, modules can also carry their own `import` blocks, so a module can adopt existing objects without the caller writing addresses (see [chapter 6](06-refactoring-and-import.md#import-blocks-inside-modules-116)).

## Documentation

- Generate inputs/outputs with `terraform-docs`; keep a handwritten intro, usage example and design notes above the generated section.
- Ship a runnable `examples/` directory (also great as an integration test fixture).
- Keep a `CHANGELOG.md` with breaking changes called out.

```bash
terraform-docs markdown table --output-file README.md --output-mode inject .
```

## Releasing

- **One module per repo** (`terraform-aws-s3-bucket`) if you publish to a registry: the registry expects that naming and tags like `v2.3.1`.
- **Monorepo of modules**: tag per module (`s3-bucket/v2.3.1`) and reference with `?ref=s3-bucket/v2.3.1`. Release tooling: release-please (monorepo mode) or a small tag script.
- Test before tagging: `terraform test` (unit, mocked), plus an integration run of `examples/` in a sandbox account for resource modules.

## Module review checklist

- [ ] Clear single purpose; README explains when *not* to use it
- [ ] Every input has `type`, `description`; required inputs are truly required
- [ ] Secure defaults; risky options are explicit and validated
- [ ] No provider configuration; `required_providers` with minimum versions
- [ ] Outputs cover IDs/ARNs/names needed for wiring; sensitive outputs marked
- [ ] `moved` blocks for any internal renames
- [ ] Tests for defaults, validation failures and each feature toggle
- [ ] terraform-docs section up to date; example runs
