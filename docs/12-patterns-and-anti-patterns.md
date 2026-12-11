# 12. Patterns and anti-patterns

## Patterns

### Environment profiles

Put per-environment differences in **one map**, not in conditionals sprinkled everywhere.

```hcl
locals {
  profiles = {
    dev = {
      instance_type       = "t4g.small"
      min_size            = 1
      max_size            = 2
      multi_az            = false
      deletion_protection = false
      log_retention_days  = 7
    }
    prod = {
      instance_type       = "m7g.large"
      min_size            = 3
      max_size            = 12
      multi_az            = true
      deletion_protection = true
      log_retention_days  = 365
    }
  }
  p = local.profiles[var.environment]
}

resource "aws_db_instance" "main" {
  multi_az            = local.p.multi_az
  deletion_protection = local.p.deletion_protection
  # ...
}
```

### Data-driven configuration with YAML

When non-Terraform people maintain the inputs (users, DNS records, repositories), keep them in YAML and validate in Terraform.

```yaml
# users.yaml
alice: { team: platform, admin: true }
bob:   { team: data }
```

```hcl
locals {
  users = yamldecode(file("${path.module}/users.yaml"))
}

resource "github_membership" "this" {
  for_each = local.users
  username = each.key
  role     = try(each.value.admin, false) ? "admin" : "member"
}
```

Add a `check` or a `terraform_data` precondition to validate the YAML's shape.

### Feature toggles that leave no trace

```hcl
resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  count = var.enable_alarms ? 1 : 0
  # ...
}

output "alarm_arn" {
  value = one(aws_cloudwatch_metric_alarm.high_cpu[*].arn)   # null when disabled
}
```

### Optional nested block from an optional object

```hcl
variable "logging" {
  type = object({
    bucket = string
    prefix = optional(string, "")
  })
  default = null
}

resource "aws_s3_bucket_logging" "this" {
  count         = var.logging == null ? 0 : 1
  bucket        = aws_s3_bucket.this.id
  target_bucket = var.logging.bucket
  target_prefix = var.logging.prefix
}
```

### Separate rule resources instead of inline blocks

```hcl
resource "aws_security_group" "app" {
  name   = "${local.name}-app"
  vpc_id = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "app_from_lb" {
  security_group_id            = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.lb.id
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
}
```

Each rule has its own address and diff; no cycles between groups; other stacks can add rules without fighting over the group.

### Triggering replacement on purpose

```hcl
resource "terraform_data" "config_version" {
  input = var.bootstrap_version          # bump to force replacement of the instances below
}

resource "aws_instance" "worker" {
  # ...
  lifecycle {
    replace_triggered_by = [terraform_data.config_version]
  }
}
```

### Running something after a change: actions (1.14+) instead of provisioners

```hcl
# Illustrative: check the AWS provider docs for this action's exact config arguments
action "aws_cloudfront_create_invalidation" "site" {
  config {
    distribution_id = aws_cloudfront_distribution.site.id
    paths           = ["/*"]
  }
}

resource "terraform_data" "site_content" {
  input = sha256(join("", [for k, o in aws_s3_object.site : o.etag]))

  lifecycle {
    action_trigger {
      events  = [after_create, after_update]
      actions = [action.aws_cloudfront_create_invalidation.site]
    }
  }
}
```

Or on demand: `terraform apply -invoke=action.aws_cloudfront_create_invalidation.site`. Actions are provider-defined; check which ones your provider version offers. Since **1.16** `before_destroy`/`after_destroy` events and `on_failure = halt | continue | taint` are available.

### Publishing contracts between stacks

Producer writes SSM parameters / Key Vault secrets / outputs with **stable names**; consumers read by name. See [chapter 3](03-project-structure.md#sharing-data-between-stacks).

### Thin root stacks

A good root stack is mostly module calls and wiring:

```hcl
module "naming" { ... }
module "network" { ... }
module "database" { ... }
module "service" { ... }
```

If a root stack has 40 raw resources, there's probably a module waiting to be extracted.

## Anti-patterns

| Anti-pattern | Why it hurts | Instead |
|---|---|---|
| **One giant state** for everything | Slow plans, huge blast radius, lock contention | Split by environment × layer |
| **`count` over a list** of named things | Removing one item shifts indexes → recreations | `for_each` over a map/set with stable keys |
| **`depends_on` on modules or data sources** | Defers every read inside to apply time → `(known after apply)` cascades, replacements | Reference the specific attribute you depend on |
| **Provider blocks in reusable modules** | Breaks `for_each`/`count`/`depends_on` on the module; can't remove the module cleanly | `required_providers` + `configuration_aliases`; configure in root |
| **Branches as module refs** (`?ref=main`) | Same code, different plans on different days | Tags or SHAs |
| **Wrapper modules that rename every argument** | Indirection without value; lag behind provider features | Use the resource directly, or a module with real opinions |
| **`ignore_changes = all`** | Terraform stops managing the resource without telling you | Ignore specific attributes, with a comment |
| **Hardcoded IDs/ARNs/account numbers** | Breaks across environments; hides dependencies | References, data sources, variables |
| **`-target` as a workflow** | Partial applies leave state and code out of sync | Smaller stacks |
| **Manual state surgery** (`state mv/rm` in prod) | Unreviewed, unrepeatable, typo-prone | `moved` / `removed` / `import` blocks |
| **Provisioners for configuration management** | Not idempotent, not tracked, fail silently | Images (Packer), cloud-init, actions, config management tools |
| **`timestamp()` / `uuid()` in resource arguments** | Perpetual diffs (new value every plan) | `plantimestamp()` for checks, `random_*` resources, `terraform_data` |
| **Secrets in tfvars or defaults** | They end up in git and state | Cloud-managed secrets, ephemeral values ([ch. 9](09-security.md)) |
| **Huge `locals` doing everything** | Unreadable, untestable | Small locals; extract a utility module with tests |
| **Mega-variables of type `any`** | No validation, no docs, no type errors | Typed objects with `optional()` |
| **Copy-pasting stacks per environment with edits** | Environments drift structurally | Shared modules; environment differences only in inputs |
| **Applying from laptops** | No audit trail, local credentials, version skew | CI applies; humans have break-glass only |

## PR review checklist

Paste into your PR template (this repo's [template](../.github/pull_request_template.md) has it).

**Plan**
- [ ] Plan attached for every affected stack
- [ ] Every `destroy` and `-/+ replace` is explained in the PR description
- [ ] No unexpected changes in stacks the author didn't intend to touch

**Code**
- [ ] Renames/moves come with `moved` blocks; adoptions with `import`; removals with `removed`
- [ ] New variables have `type`, `description`, and `validation` where inputs can be wrong
- [ ] `for_each` keys are stable and known at plan time
- [ ] No hardcoded account IDs, ARNs, IDs, regions (unless intentionally global)
- [ ] Tags/labels present (default tags configured)

**Safety**
- [ ] No secrets in code; sensitive outputs marked; ephemeral/write-only used where appropriate
- [ ] Stateful resources have `prevent_destroy` and provider deletion protection
- [ ] IAM changes follow least privilege; no `*:*`
- [ ] Network changes don't open `0.0.0.0/0` unintentionally

**Hygiene**
- [ ] Provider/module versions pinned; lock file updated for all platforms if providers changed
- [ ] Module README regenerated (terraform-docs)
- [ ] Tests added/updated for module changes
