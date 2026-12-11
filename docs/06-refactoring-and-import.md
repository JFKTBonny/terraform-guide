# 6. Refactoring and importing

Code evolves: names improve, resources move into modules, stacks split, hand-made infrastructure gets adopted. Terraform has **config-driven** tools for all of it. They're reviewed in PRs, shown in plans, and applied by CI like any other change.

| Tool | Since | Does |
|---|---|---|
| `moved` | 1.1 | Changes an object's **address** without touching the object |
| `import` | 1.5 (root), 1.7 (`for_each`), 1.12 (`identity`), 1.16 (inside child modules) | Brings an existing object **under management** |
| `removed` | 1.7 | Takes an object **out of management**, optionally without destroying it |
| `terraform query` + `list` | 1.14 | **Discovers** existing objects and can generate import config |

**Golden rule:** a refactor PR's plan should say `0 to add, 0 to change, 0 to destroy` (plus "N moved/imported/removed"). If it doesn't, you're not refactoring; you're changing infrastructure.

## `moved` blocks

### Rename a resource

```hcl
resource "aws_s3_bucket" "logs" {   # was: aws_s3_bucket.bucket
  bucket = "acme-prod-logs"
}

moved {
  from = aws_s3_bucket.bucket
  to   = aws_s3_bucket.logs
}
```

Plan output:

```
  # aws_s3_bucket.bucket has moved to aws_s3_bucket.logs
    resource "aws_s3_bucket" "logs" { ... }

Plan: 0 to add, 0 to change, 0 to destroy.
```

### Move into a module

```hcl
module "logs_bucket" {
  source = "../../modules/s3-bucket"
  name   = "acme-prod-logs"
}

moved {
  from = aws_s3_bucket.logs
  to   = module.logs_bucket.aws_s3_bucket.this
}
moved {
  from = aws_s3_bucket_versioning.logs
  to   = module.logs_bucket.aws_s3_bucket_versioning.this
}
# ...one moved block per resource that moves
```

### Rename a module call

```hcl
moved {
  from = module.buckets
  to   = module.bucket
}
```

All resources inside move with it.

### `count` → `for_each`

```hcl
# before: count = length(var.azs) with azs = ["eu-south-1a", "eu-south-1b"]
# after:  for_each = toset(var.azs)

moved {
  from = aws_subnet.private[0]
  to   = aws_subnet.private["eu-south-1a"]
}
moved {
  from = aws_subnet.private[1]
  to   = aws_subnet.private["eu-south-1b"]
}
```

### Rules and tips

- `moved` blocks live **where the `to` address is declared**: in the module for internal renames, in the root for moves across module boundaries.
- Inside a **shared module**, keep `moved` blocks for at least one major version so every caller gets migrated. They're harmless once applied.
- In a **root stack**, delete them after the change is applied in every environment that uses the code.
- You can chain moves (A → B, B → C); Terraform resolves them.
- `moved` can't move objects **between states**. That needs `removed` + `import` (see the playbook below).
- Since **1.8**, `moved` can change resource **type** (e.g. `aws_s3_bucket_object` → `aws_s3_object`), but only if the provider implements state moves for that pair. The provider's upgrade guide will say so. Otherwise use `removed` + `import`.

Try it: [`labs/04-refactor-with-moved`](../labs/04-refactor-with-moved).

## `import` blocks

### Basic

```hcl
import {
  to = aws_s3_bucket.legacy
  id = "acme-legacy-bucket"    # the provider-specific import ID (see each resource's docs)
}

resource "aws_s3_bucket" "legacy" {
  bucket = "acme-legacy-bucket"
}
```

`terraform plan` shows `1 to import`. Fix config until the plan shows **no other changes** for that resource (or only changes you want), then apply.

### Generate the configuration

```bash
terraform plan -generate-config-out=generated.tf
```

Terraform writes resource blocks for every `import` whose target doesn't exist in config yet. The output is verbose and literal (every attribute, computed values hardcoded). **Always clean it up**: remove defaults and computed attributes, replace literals with references and variables, then move it into the right file.

### Bulk import with `for_each` (1.7)

```hcl
locals {
  existing_buckets = {
    logs      = "acme-prod-logs"
    artifacts = "acme-prod-artifacts"
  }
}

import {
  for_each = local.existing_buckets
  to       = aws_s3_bucket.this[each.key]
  id       = each.value
}

resource "aws_s3_bucket" "this" {
  for_each = local.existing_buckets
  bucket   = each.value
}
```

### Import by identity (1.12)

Some resources have composite IDs that are awkward strings. Providers that support **resource identity** accept structured attributes instead of `id`:

```hcl
import {
  to = aws_ssm_maintenance_window_target.patching
  identity = {
    window_id = "mw-0c50858d01EXAMPLE"
    id        = "e32eecb2-646c-4f4b-8ed1-205fbEXAMPLE"
  }
}
```

`id` and `identity` are mutually exclusive. The attribute names come from each resource type's **identity schema**, so check the resource's docs ("Import" section) for which attributes it expects.

### Import blocks inside modules (1.16)

Before 1.16, `import` blocks had to live in the root module. Now a module can adopt its own objects:

```hcl
# modules/log-bucket/main.tf
variable "existing_bucket_name" { type = string }

resource "aws_s3_bucket" "this" {
  bucket = var.existing_bucket_name
}

import {
  to = aws_s3_bucket.this
  id = var.existing_bucket_name
}
```

Callers just pass the name. The identity must be known at plan time, and the resource configuration must match the real object. Review plans carefully.

### CLI import (legacy)

```bash
terraform import 'aws_s3_bucket.legacy' acme-legacy-bucket
```

Works, but it changes state immediately, isn't reviewable and doesn't generate config. Use `import` blocks.

## `removed` blocks

### Stop managing, keep the object

```hcl
removed {
  from = aws_s3_bucket.legacy

  lifecycle {
    destroy = false
  }
}
```

Delete the `resource` block in the same change. Plan shows `will no longer be managed by Terraform`.

### Remove and destroy (explicitly)

```hcl
removed {
  from = module.old_service

  lifecycle {
    destroy = true
  }
}
```

Mostly useful to document intent; deleting the block has the same effect.

## Discovering infrastructure with `terraform query` (1.14)

List resources let you search existing infrastructure through a provider, then optionally generate `import` + `resource` config for the results. Query definitions live in `*.tfquery.hcl` files:

```hcl
# discover.tfquery.hcl
list "aws_instance" "untracked" {
  provider = aws

  config {
    filter {
      name   = "tag:ManagedBy"
      values = ["console"]
    }
  }
}
```

```bash
terraform query                                   # show results
terraform query -generate-config-out=adopted.tf   # write import + resource blocks
```

The block above is illustrative. Which resource types support `list`, and what goes inside `config`, depends on the provider and its version, so check the provider docs for "list resources". This is the modern path for "we have 300 hand-made resources, help".

## Playbooks

### Playbook: rename without downtime

1. Rename in code; add `moved`.
2. Open PR → plan must show only moves.
3. Merge → apply in each environment.
4. (Root stacks) remove `moved` blocks in a follow-up PR once all environments are applied.

### Playbook: adopt click-ops infrastructure

1. Inventory: `terraform query` (if supported) or cloud console/CLI listing.
2. Write `import` blocks (use `for_each` for many).
3. `terraform plan -generate-config-out=generated.tf`.
4. Clean the generated code into proper resources/modules. Replace literals with references.
5. Iterate on `plan` until it shows only imports (and intentional changes).
6. Apply; delete the `import` blocks; add tags such as `ManagedBy = terraform`.

### Playbook: split a stack in two

Goal: move `module.database` from `live/prod/app` to a new `live/prod/data` stack.

1. **New stack** (`live/prod/data`): add the module and `import` blocks for each object (IDs from `terraform state show` in the old stack).
2. **Old stack**: replace the module with a `removed { from = module.database  lifecycle { destroy = false } }`.
3. Open **one PR** with both changes. Check both plans: old stack shows "no longer managed", new stack shows only imports.
4. Apply the **new stack first** (now two states reference the objects briefly, which is harmless), then the old stack.
5. Wire consumers to the new stack's outputs (or SSM parameters).

### Playbook: provider resource type rename

When a provider deprecates a resource type for a new one (e.g. `aws_s3_bucket_object` → `aws_s3_object`):

1. Check if the provider supports `moved` across types (upgrade guide says so). If yes, use `moved`.
2. Otherwise: `removed` (destroy = false) for the old type + `import` for the new type, in the same PR.

### Playbook: merge two stacks

Reverse of split: `import` in the destination, `removed` (destroy = false) in the source, apply destination first.

## Anti-patterns

- `terraform state mv` on a laptop against prod: not reviewed, not repeatable, easy to typo.
- Deleting a resource block to "stop managing it": that **destroys** it. Use `removed`.
- Using `-target` to apply "just the import": imports are safe in a full plan; `-target` hides other drift.
- Leaving `generated.tf` uncleaned: hardcoded computed values cause perpetual diffs and replacements later.
