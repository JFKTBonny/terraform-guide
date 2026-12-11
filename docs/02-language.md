# 2. The language in depth

Terraform's language (HCL plus Terraform semantics) is small, but its corners matter. Try every snippet in `terraform console` or in [`labs/01-expressions`](../labs/01-expressions).

## Files and blocks

Terraform loads **every `*.tf` file in a directory** as one module; file names are just for humans. Order of blocks doesn't matter. Override files (`override.tf`, `*_override.tf`) merge on top. Avoid them except for local experiments.

`*.tftest.hcl` are test files ([ch. 7](07-testing-and-policy.md)); `*.tfquery.hcl` are query files *(1.14)*; `*.tfvars` hold variable values.

## Variables

```hcl
variable "environment" {
  description = "Deployment environment. Drives sizing and protection."
  type        = string
  default     = "dev"
  nullable    = false          # 1.1: passing null uses the default instead of null

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "db_password" {
  type      = string
  sensitive = true             # redacted in CLI output; STILL in state if it reaches a resource
  ephemeral = true             # 1.10: never written to state or plan; only usable in ephemeral contexts
}

variable "module_version" {
  type  = string
  const = true                 # 1.15: resolvable at init; usable in module source/version
}

variable "legacy_name" {
  type       = string
  default    = null
  deprecated = "Use 'name' instead; 'legacy_name' will be removed in v3."   # 1.15
}
```

### Where values come from (lowest → highest precedence)

1. `default` in the declaration
2. Environment variables `TF_VAR_<name>`
3. `terraform.tfvars`, then `terraform.tfvars.json`
4. `*.auto.tfvars` / `*.auto.tfvars.json`, in lexical order
5. `-var-file=...` and `-var 'x=y'`, in the order given on the command line

Root variables with no default and no value → interactive prompt (or error with `-input=false`).

### `null`, `nullable` and defaults

A module input with a default has three distinct states that people mix up:

| Caller writes | `nullable = true` (default) | `nullable = false` |
|---|---|---|
| *(omits the argument)* | default | default |
| `x = null` | **null** | default |
| `x = "value"` | `"value"` | `"value"` |

Use `nullable = false` for inputs where null makes no sense; it lets callers pass `null` to mean "use your default", which is great for pass-through wrappers.

### Validation

```hcl
variable "cidr_block" {
  type = string
  validation {
    condition     = can(cidrhost(var.cidr_block, 0))
    error_message = "cidr_block must be a valid IPv4 CIDR, e.g. 10.0.0.0/16."
  }
  validation {
    condition     = tonumber(split("/", var.cidr_block)[1]) <= 24
    error_message = "cidr_block must be /24 or larger."
  }
}

# 1.9+: conditions can reference other variables, locals and data
variable "max_size" { type = number }
variable "min_size" {
  type = number
  validation {
    condition     = var.min_size <= var.max_size
    error_message = "min_size (${var.min_size}) must be <= max_size (${var.max_size})."
  }
}
```

Validation runs during `plan`/`validate`, so feedback is instant and costs nothing. It's the cheapest test you'll ever write.

## Types

| Type | Literal | Notes |
|---|---|---|
| `string` | `"x"`, heredoc | Numbers and bools convert automatically |
| `number` | `42`, `3.14` | Arbitrary precision |
| `bool` | `true` | `"true"` converts |
| `list(T)` | `["a", "b"]` | Ordered, duplicates allowed |
| `set(T)` | `toset(["a","b"])` | Unordered, unique; **no indexing** |
| `map(T)` | `{ a = 1 }` | String keys, same value type |
| `object({...})` | `{ name = "x", port = 80 }` | Fixed attributes, mixed types |
| `tuple([...])` | `["x", 80]` | Fixed length, mixed types |
| `any` | | Type decided by the value. Avoid in interfaces |

### `optional()` (1.3): the most useful type feature

```hcl
variable "services" {
  type = map(object({
    image         = string
    port          = optional(number, 8080)
    replicas      = optional(number, 2)
    public        = optional(bool, false)
    env           = optional(map(string), {})
    health_check  = optional(object({
      path     = optional(string, "/healthz")
      interval = optional(number, 30)
    }), {})                                  # default {} → nested defaults apply
  }))
}
```

Callers only write what differs from the defaults:

```hcl
services = {
  api    = { image = "acme/api:1.4.2", public = true }
  worker = { image = "acme/worker:1.4.2", replicas = 4 }
}
```

### Type conversion

Terraform converts automatically where it can (`"5"` ↔ `5`, tuple → list). Explicit functions: `tostring`, `tonumber`, `tobool`, `tolist`, `toset`, `tomap`, and `convert(value, type)` *(1.15)* for precise inline conversions, e.g. a typed empty collection:

```hcl
locals {
  empty_rules = convert([], list(object({ port = number, cidr = string })))
}
```

## Locals

Locals name intermediate values. Good locals make resources read like prose.

```hcl
locals {
  name_prefix = "${var.project}-${var.environment}"
  is_prod     = var.environment == "prod"

  # Derived configuration in one place
  sizing = {
    dev  = { instance_type = "t3.small",  min = 1, max = 2,  multi_az = false }
    prod = { instance_type = "m7i.large", min = 3, max = 12, multi_az = true }
  }
  size = local.sizing[var.environment]
}
```

Don't overdo it: a local used once that just renames a variable adds indirection without meaning.

## Outputs

```hcl
output "bucket" {
  description = "The bucket's identifiers, for other stacks and humans."
  type        = object({ id = string, arn = string })   # 1.15: typed outputs
  value = {
    id  = aws_s3_bucket.this.id
    arn = aws_s3_bucket.this.arn
  }
}

output "connection_string" {
  value     = local.connection_string
  sensitive = true          # required if the value is derived from sensitive data
}

output "old_name" {
  value      = aws_s3_bucket.this.id
  deprecated = "Use output 'bucket.id'."   # 1.15
}
```

Outputs of root modules are stored in state and shown after apply; outputs of child modules are how modules talk to their callers.

## Expressions

### References

`var.x`, `local.x`, `module.m.out`, `aws_vpc.main.id`, `data.aws_ami.ubuntu.id`, `each.key`/`each.value`, `count.index`, `self` (in conditions/provisioners), `path.module`, `path.root`, `terraform.workspace`.

### Operators

Arithmetic `+ - * / %`, comparison `== != < <= > >=`, logical `&& || !`. Since **1.12**, `&&` and `||` short-circuit, so `var.x != null && var.x.enabled` is safe.

### Conditionals

```hcl
instance_type = local.is_prod ? "m7i.large" : "t3.small"
```

Both branches must have a common type. A classic error is `var.enabled ? { a = 1, b = "x" } : {}`. The two object literals have different attributes, so you get "Inconsistent conditional result types". Fix it by making both sides the same shape (`tomap(...)`, `convert(...)`), or return `null` for the empty case.

### `for` expressions

```hcl
# list → list
upper_names = [for n in var.names : upper(n)]

# map → map, with filter
public_subnets = { for k, s in var.subnets : k => s if s.public }

# list → map (keys must be unique)
by_name = { for u in var.users : u.name => u }

# grouping: values with the same key collect into a list ("..." operator)
names_by_az = { for k, s in var.subnets : s.az => k... }

# index and value
indexed = [for i, v in var.list : "${i}:${v}"]
```

### Splat

```hcl
aws_instance.web[*].id                  # count → list of ids
values(aws_instance.web)[*].id          # for_each → list of ids
[for k, i in aws_instance.web : i.id]   # same, explicit
var.maybe_object[*]                     # null → [], object → [object]  (handy for dynamic blocks)
```

### Strings and templates

```hcl
"Hello, ${var.name}"                                  # interpolation
"%{ if var.name != "" }Hi ${var.name}%{ else }Hi%{ endif }"   # directive
<<-EOT
  indented heredoc; leading whitespace stripped
  ${var.value}
EOT
```

For anything longer than a few lines, use a template file:

```hcl
user_data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
  hostname = local.name
  packages = var.packages
})
```

Use `jsonencode()` / `yamlencode()` to build JSON/YAML. **Never concatenate JSON strings by hand.**

## Meta-arguments

### `for_each` vs `count`

```hcl
# count: a switch
resource "aws_cloudwatch_log_group" "debug" {
  count = var.debug ? 1 : 0
  name  = "/acme/${local.name_prefix}/debug"
}

# for_each: a collection with identity
resource "aws_iam_user" "this" {
  for_each = toset(var.usernames)
  name     = each.key
}
```

Why `for_each` for collections: with `count = length(var.usernames)` and `["alice", "bob", "carol"]`, removing `"alice"` shifts `bob` from `[1]` to `[0]` and `carol` from `[2]` to `[1]`. Terraform sees two changes and one destroy, and may **recreate** objects. With `for_each`, instances are keyed by name, so only `"alice"` is destroyed.

Rules for `for_each`:

- Value must be a **map** or a **set of strings**.
- Keys must be **known at plan time**. Use names from variables, not IDs of resources being created.
- Keys become part of the address; changing a key = destroy + create (unless you add a `moved` block).
- Can't use both `count` and `for_each` on the same block.
- Sensitive values can't be used as keys.

### Flattening nested data for `for_each`

The most common real-world pattern: you have a nested structure and need one resource per leaf.

```hcl
variable "teams" {
  type = map(object({ members = list(string), role = string }))
  # { platform = { members = ["ana","bo"], role = "maintain" }, data = { members = ["cy"], role = "push" } }
}

locals {
  memberships = merge([
    for team, cfg in var.teams : {
      for user in cfg.members : "${team}/${user}" => {
        team = team
        user = user
        role = cfg.role
      }
    }
  ]...)
  # { "platform/ana" = {...}, "platform/bo" = {...}, "data/cy" = {...} }
}

resource "github_team_membership" "this" {
  for_each = local.memberships
  team_id  = github_team.this[each.value.team].id
  username = each.value.user
  role     = each.value.role == "maintain" ? "maintainer" : "member"
}
```

`merge([...]...)` spreads a list of maps into `merge`'s arguments. Alternative: `flatten` to a list, then `{ for x in list : x.key => x }`.

Try it: [`labs/02-for-each`](../labs/02-for-each).

### `dynamic` blocks

```hcl
resource "aws_security_group" "this" {
  name   = local.name
  vpc_id = var.vpc_id

  dynamic "ingress" {
    for_each = var.ingress_rules            # list or map
    iterator = rule                         # optional rename (default: block name)
    content {
      description = rule.value.description
      from_port   = rule.value.port
      to_port     = rule.value.port
      protocol    = "tcp"
      cidr_blocks = rule.value.cidrs
    }
  }
}

# Optional single nested block
dynamic "logging" {
  for_each = var.log_bucket == null ? [] : [var.log_bucket]
  content {
    target_bucket = logging.value
  }
}
```

Use dynamic blocks to **generate** nested blocks from data, not to hide simple config. If the provider offers separate resources (e.g. `aws_vpc_security_group_ingress_rule`), those are usually better: each rule gets its own address and its own diff.

### `depends_on`, `provider`, `lifecycle`

See [chapter 1](01-core-concepts.md#lifecycle-meta-arguments) for `lifecycle`. `provider = aws.us_east_1` picks an aliased configuration.

## Functions worth knowing cold

| Category | Functions |
|---|---|
| Collections | `merge`, `concat`, `flatten`, `distinct`, `keys`, `values`, `lookup`, `contains`, `length`, `slice`, `zipmap`, `setproduct`, `setunion`, `setintersection`, `setsubtract`, `transpose`, `chunklist`, `one`, `range`, `reverse`, `sort` |
| Safety | `try`, `can`, `coalesce`, `coalescelist`, `nonsensitive`, `sensitive`, `ephemeralasnull` *(1.10)* |
| Strings | `format`, `formatlist`, `join`, `split`, `replace`, `regex`, `regexall`, `lower`, `upper`, `title`, `trimspace`, `trimprefix`, `trimsuffix`, `substr`, `startswith`, `endswith`, `strcontains` |
| Encoding | `jsonencode`, `jsondecode`, `yamlencode`, `yamldecode`, `base64encode`, `base64decode`, `urlencode`, `csvdecode` |
| Files | `file`, `fileexists`, `fileset`, `templatefile`, `templatestring` *(1.9)*, `filebase64`, `filesha256` |
| Network | `cidrsubnet`, `cidrsubnets`, `cidrhost`, `cidrnetmask` |
| Hashing / IDs | `md5`, `sha256`, `uuid` *(changes every run. Avoid)*, `uuidv5` |
| Time | `timestamp` *(changes every run)*, `timeadd`, `formatdate`, `plantimestamp` *(1.5)* |
| Types | `tostring`, `tonumber`, `tobool`, `tolist`, `toset`, `tomap`, `type` *(console only)*, `convert` *(1.15)* |

### Recipes

```hcl
# Subnets: split a /16 into /20s per AZ
locals {
  azs     = ["eu-south-1a", "eu-south-1b", "eu-south-1c"]
  private = { for i, az in local.azs : az => cidrsubnet(var.vpc_cidr, 4, i) }
  public  = { for i, az in local.azs : az => cidrsubnet(var.vpc_cidr, 4, i + 8) }
}

# Read optional nested config safely
port = try(var.config.database.port, 5432)

# Validate a value is parseable
condition = can(regex("^arn:aws:iam::\\d{12}:role/.+$", var.role_arn))

# Exactly-one-or-null from a conditional resource
output "nat_ip" { value = one(aws_eip.nat[*].public_ip) }

# Every combination of two lists
pairs = setproduct(var.environments, var.regions)

# Load config from YAML (great for large, non-engineer-edited inputs)
locals { users = yamldecode(file("${path.module}/users.yaml")) }
```

### Provider-defined functions (1.8)

Providers can ship functions, called as `provider::<name>::<function>(...)`:

```hcl
locals {
  arn_parts = provider::aws::arn_parse(var.role_arn)   # { partition, service, region, account_id, resource }
  account   = local.arn_parts.account_id
}
```

Check each provider's docs for what's available.

## Sensitive, ephemeral, const: what each really does

| Marker | Hides in CLI output | Kept out of state/plan | Usable during `init` | Introduced |
|---|---|---|---|---|
| `sensitive = true` | ✅ | ❌ | ❌ | 0.14 |
| `ephemeral = true` | ✅ | ✅ | ❌ | 1.10 |
| `const = true` | ❌ | n/a | ✅ | 1.15 |

Ephemeral values can only flow into ephemeral contexts: provider configuration blocks, write-only arguments, other ephemeral variables/outputs, locals, and provisioner/connection blocks. Terraform errors if you try to put one into a normal resource argument. See [chapter 9](09-security.md).

## Style conventions

- `terraform fmt` decides formatting. Don't argue with it.
- `snake_case` for everything Terraform-side; resource names describe **purpose** (`aws_s3_bucket.logs`), not type.
- Use `this` for the one primary resource of a module.
- Every variable and output has a `description`. Every variable has a `type`.
- Booleans start with `enable_`, `create_`, `is_`. Units go in names (`retention_days`, `timeout_seconds`).
- One concept per file when files get long: `network.tf`, `iam.tf`, `dns.tf`.
