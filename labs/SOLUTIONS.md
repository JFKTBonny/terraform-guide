# Lab solutions (01–06)

Try each challenge before reading on. Every answer here was checked by running it against the lab with Terraform 1.17. Where the output matters, the real output is shown.

Labs 07–08 have open-ended challenges that depend on your Docker or kind setup, so they aren't covered here.

**Contents:** [01](#lab-01-expressions) · [02](#lab-02-for_each) · [03](#lab-03-validation) · [04](#lab-04-refactor-with-moved) · [05](#lab-05-testing) · [06](#lab-06-sensitive-vs-ephemeral)

---

## Lab 01: expressions

### 1. Replicas per team

```hcl
output "team_replicas" {
  value = {
    for team, names in local.services_by_team :
    team => sum([for n in names : var.services[n].replicas])
  }
}
# => { checkout = 5, data = 1, discovery = 2 }
```

### 2. Add `admin` with `-var`: the trap

```bash
terraform plan -var 'services={admin={team="ops",public=true}}'
```

```
  # terraform_data.service["admin"] will be created
  # terraform_data.service["api"] will be destroyed
  # terraform_data.service["reporter"] will be destroyed
  # terraform_data.service["search"] will be destroyed
  # terraform_data.service["worker"] will be destroyed
Plan: 1 to add, 0 to change, 4 to destroy.
```

**`-var` replaces the whole value. It never merges into the default.** The same is true for tfvars files: the last source that sets a variable wins, and maps and objects aren't deep-merged.

Precedence, lowest to highest: `default` → `TF_VAR_name` environment variables → `terraform.tfvars` → `terraform.tfvars.json` → `*.auto.tfvars` / `*.auto.tfvars.json` (in lexical order) → `-var` and `-var-file`, in the order given on the command line.

If you want to add entries without restating everything, use a second variable and merge them:

```hcl
variable "extra_services" {
  type    = map(object({ port = optional(number, 8080), replicas = optional(number, 2), public = optional(bool, false), team = string }))
  default = {}
}

locals {
  all_services = merge(var.services, var.extra_services) # use this in for_each and the locals
}
```

### 3. A `/26` VPC

`public_subnets` uses `cidrsubnet(var.vpc_cidr, 8, 200 + i)`. A `/26` plus 8 bits would be a `/34`, and IPv4 stops at `/32`:

```
Call to function "cidrsubnet" failed: insufficient address space to extend prefix of 26 by 8.
```

`private_subnets` adds only 4 bits (`/30`), so it still fits. The bug is **hard-coded absolute sizes**. Make the sizes relative to the VPC instead:

```hcl
# Quarters 0-2: private, one per AZ. Quarter 3: split into 4 again for public.
private_subnets = { for i, az in var.azs : az => cidrsubnet(var.vpc_cidr, 2, i) }
public_block    = cidrsubnet(var.vpc_cidr, 2, 3)
public_subnets  = { for i, az in var.azs : az => cidrsubnet(local.public_block, 2, i) }
```

| VPC | private | public |
|---|---|---|
| `10.20.0.0/16` | `/18` (`10.20.0.0`, `.64.0`, `.128.0`) | `/20` (`10.20.192.0`, `.208.0`, `.224.0`) |
| `10.20.0.0/26` | `/28` | `/30` |

Real clouds have minimum sizes (AWS: `/28`), so you'd also add a validation on `vpc_cidr`, the way lab 03 does.

### 4. Remove `worker`

```
  # terraform_data.service["worker"] will be destroyed
Plan: 0 to add, 0 to change, 1 to destroy.
```

Only one, because `for_each` identifies instances by **key**, not position. With `count` over a list, removing an item from the middle shifts every later index, so those resources get updated or replaced too.

---

## Lab 02: `for_each`

### 1. `flatten` instead of `merge(...)`

The solution is in the [lab README](02-for-each/README.md#challenges).

### 2. Reject duplicate members

```hcl
variable "teams" {
  # ...type as before...

  validation {
    condition     = alltrue([for t in values(var.teams) : length(distinct(t.members)) == length(t.members)])
    error_message = "A member is listed twice in the same team: ${join(", ", [for name, t in var.teams : name if length(distinct(t.members)) != length(t.members)])}."
  }
}
```

```
Error: Invalid value for variable
A member is listed twice in the same team: platform.
```

Without it, Terraform still fails, but with `Error: Duplicate object key` pointing at the `locals` block, deep inside the module. The validation moves the failure to the input and names the team. A good module reports bad input at the interface, not as an internal error.

### 3. `toset([for u in var.users : upper(u)])` with `"alice"` and `"Alice"`

```
> toset([for u in ["alice", "Alice", "bob"] : upper(u)])
toset(["ALICE", "BOB"])
```

**No error. The set silently collapses them**, and one person gets no resource. A set can't hold duplicates, and transformations like `upper`, `lower` and `trimspace` can create them.

Build a map instead, because duplicate map keys are a loud error:

```
> { for u in ["alice", "Alice", "bob"] : upper(u) => u }
Error: Duplicate object key
```

Rule of thumb: when you derive `for_each` keys, make collisions fail, either with a map or with a `distinct()` length validation.

### 4. `user_by_index` to `for_each` with no destroys

```hcl
resource "terraform_data" "user_by_index" {
  for_each         = toset(var.users)
  triggers_replace = each.key
}

moved {
  from = terraform_data.user_by_index[0]
  to   = terraform_data.user_by_index["alice"]
}
moved {
  from = terraform_data.user_by_index[1]
  to   = terraform_data.user_by_index["bob"]
}
moved {
  from = terraform_data.user_by_index[2]
  to   = terraform_data.user_by_index["carol"]
}
```

```
Plan: 0 to add, 0 to change, 0 to destroy.
```

`moved` blocks can't use `for` or `for_each`, so you need one block per instance. For long lists, generate them with a script, or use `terraform state mv` in a reviewed one-off run.

---

## Lab 03: validation

### 1. `owner_email` on `example.com`, in prod only

```hcl
variable "owner_email" {
  # ...existing validation...

  validation {
    condition     = var.environment != "prod" || endswith(lower(var.owner_email), "@example.com")
    error_message = "In prod, owner_email must be an @example.com address."
  }
}
```

Referring to `var.environment` inside another variable's validation needs **Terraform 1.9+**.

### 2. Move the quorum rule into a validation

```hcl
variable "instance_count" {
  # ...existing validation...

  validation {
    condition     = var.environment != "prod" || var.instance_count >= 3
    error_message = "prod needs at least 3 instances for quorum."
  }
}
```

| Put it in... | When |
|---|---|
| **Variable validation** | The rule is only about inputs. It fails earliest (before any resource is planned), and the error points at the caller's argument. This is the best choice for a module's interface. |
| **Precondition** | The rule involves things that aren't variables, such as data sources or other resources' attributes. Or it's an assumption of *one* resource, and you want the error attached to that resource. Before 1.9 it was also the only way to compare two variables. |

### 3. Warn about long names

```hcl
check "name_length" {
  assert {
    condition     = length([for n in local.instance_names : n if length(n) > 13]) == 0
    error_message = "Names longer than 13 characters: ${join(", ", [for n in local.instance_names : n if length(n) > 13])}."
  }
}
```

```bash
terraform plan -var environment=staging -var instance_count=2
```

```
Warning: Check block assertion failed
Names longer than 13 characters: app-staging-01, app-staging-02.
```

The plan still succeeds. `check` warns but never blocks.

### 4. Make the postcondition fail

Changing the condition to `length(self.output.names) == var.instance_count + 1` makes it fail, and it fails **at plan time**:

```
Error: Resource postcondition failed
  on main.tf line 92, in resource "terraform_data" "cluster":
    │ self.output.names is a tuple
    │ var.instance_count is 1
```

It's hard to trigger honestly because `terraform_data.output` is just a copy of `input`, which Terraform already knows during plan. Nothing outside your code can surprise you. With a real provider, postconditions check **values the provider computes**, for example "the AMI found is `x86_64`" or "the bucket ended up in region X". Those are often unknown until apply, so the check runs then.

---

## Lab 04: refactor with `moved`

Each answer starts from an applied stage 3.

### 1. Move into a module

`modules/subnets/main.tf`:

```hcl
variable "subnets" {
  type = map(string)
}

resource "terraform_data" "this" {
  for_each = var.subnets

  triggers_replace = {
    az   = each.key
    cidr = each.value
  }
}
```

In `main.tf`, replace the resource with:

```hcl
module "network" {
  source  = "./modules/subnets"
  subnets = local.private_subnets
}

moved {
  from = terraform_data.private
  to   = module.network.terraform_data.this
}
```

Run `terraform init` (it's a new module), then plan:

```
  # terraform_data.private["eu-south-1a"] has moved to module.network.terraform_data.this["eu-south-1a"]
  # terraform_data.private["eu-south-1b"] has moved to module.network.terraform_data.this["eu-south-1b"]
  # terraform_data.private["eu-south-1c"] has moved to module.network.terraform_data.this["eu-south-1c"]
Plan: 0 to add, 0 to change, 0 to destroy.
```

One `moved` block for the whole resource moves every instance. You only need per-key blocks when the keys change.

### 2. Chained moves

Rename the resource, keep the three stage-3 blocks, and add one more:

```hcl
moved {
  from = terraform_data.private
  to   = terraform_data.private_subnet
}
```

Yes, Terraform follows the chain. From stage-3 state it shows `private[...] → private_subnet[...]`. From a state still at stage 1 (an environment that never applied stage 3), it resolves the whole chain in one step:

```
  # terraform_data.subnet[0] has moved to terraform_data.private_subnet["eu-south-1a"]
Plan: 0 to add, 0 to change, 0 to destroy.
```

That's why shared modules keep old `moved` blocks around: you can't know which version a consumer is upgrading from.

### 3. The wrong move

With `subnet[0] → "eu-south-1b"` and `subnet[1] → "eu-south-1a"`:

```
  # terraform_data.private["eu-south-1a"] must be replaced
  # (moved from terraform_data.subnet[1])
  # terraform_data.private["eu-south-1b"] must be replaced
  # (moved from terraform_data.subnet[0])
Plan: 2 to add, 0 to change, 2 to destroy.
```

Terraform does exactly what you said: it moves the objects, then finds each one's attributes don't match its new key's config. Here that means replacement, which is at least visible. With a real resource whose differing attribute is **updatable in place**, the plan shows a harmless-looking `~ update`, and you've quietly swapped two live objects' identities. That could mean the wrong DNS name, the wrong security group or the wrong subnet. **Read every "has moved to" line** and check that the pairs make sense.

### 4. Remove without destroying

Replace the resource (and its `moved` blocks) with:

```hcl
removed {
  from = terraform_data.private

  lifecycle {
    destroy = false
  }
}
```

```
 # terraform_data.private["eu-south-1a"] will no longer be managed by Terraform, but will not be destroyed
 ...
Plan: 0 to add, 0 to change, 0 to destroy.
```

After applying, `terraform state list` is empty. Delete the `removed` block once every environment has applied it. This is the reviewed, code-based replacement for `terraform state rm`.

---

## Lab 05: testing

### 1. Every subnet is inside the VPC

```hcl
run "every_subnet_is_inside_the_vpc" {
  command = plan

  variables {
    azs = ["eu-south-1a", "eu-south-1b", "eu-south-1c", "eu-south-1d"]
  }

  # Mask each subnet's address to the VPC prefix length: inside means it equals the VPC.
  assert {
    condition = alltrue([
      for cidr in concat(values(output.private_subnets), values(output.public_subnets)) :
      cidrsubnet("${split("/", cidr)[0]}/${split("/", var.vpc_cidr)[1]}", 0, 0) == var.vpc_cidr
    ])
    error_message = "A subnet falls outside ${var.vpc_cidr}."
  }
}
```

### 2. `public_subnet_newbits` with validation

In `main.tf`:

```hcl
variable "public_subnet_newbits" {
  description = "Newbits for public subnets. Private subnets use 3, so public ones need more to be smaller."
  type        = number
  default     = 6

  validation {
    # > 3 keeps public subnets smaller than private ones. >= 5 also leaves room for 4 AZs
    # in the last /19, which holds 2^(n-3) slots. So 5 is the real minimum.
    condition     = var.public_subnet_newbits >= 5 && floor(var.public_subnet_newbits) == var.public_subnet_newbits
    error_message = "public_subnet_newbits must be a whole number >= 5."
  }
}

locals {
  # The first slots of the last /19. With the default (6) that's 56 + i, same as before.
  public = var.create_public_subnets ? {
    for i, az in distinct(var.azs) :
    az => cidrsubnet(var.vpc_cidr, var.public_subnet_newbits, 7 * pow(2, var.public_subnet_newbits - 3) + i)
  } : {}
}
```

Tests:

```hcl
run "default_newbits_keeps_old_layout" {
  command = plan
  assert {
    condition     = output.public_subnets["eu-south-1a"] == "10.0.224.0/22"
    error_message = "Default public layout changed: ${output.public_subnets["eu-south-1a"]}."
  }
}

run "rejects_public_larger_than_private" {
  command = plan
  variables {
    public_subnet_newbits = 2
  }
  expect_failures = [var.public_subnet_newbits]
}
```

Notice the "keeps old layout" test. When you parameterise something, pin the default behaviour so that a refactor can't silently renumber live subnets.

### 3. `parallel = true`

It's accepted, and every run passes. But **none of these runs actually run at the same time.** The documented rule is that two runs execute in parallel only if both have `parallel = true`, neither references the other's outputs, **and they don't share a state file**. The state file is chosen by `state_key`, or by the module source when that isn't set. Every run here targets the main configuration, so they all share one state and run one after another.

To parallelise the plan-only runs, give each one its own `state_key`:

```hcl
run "private_subnets_are_planned_per_az" {
  command   = plan
  parallel  = true
  state_key = "private_per_az"
  # ...
}
```

`apply_creates_everything` should keep the shared default state. It creates resources, and the file's teardown destroys them. A run with `parallel = false` acts as a barrier: every run before it finishes first.

### 4. File `variables` vs `-var`

**The test file wins.** With `vpc_cidr` set in the file's `variables` block, `terraform test -var 'vpc_cidr=172.16.0.0/16'` has no effect. Delete it from the file and the `-var` value is used.

The documented order, highest first: `run` block `variables` → file-level `variables` → everything else (`-var`, `-var-file`, tfvars, `TF_VAR_*`) in the normal precedence. `*.tfvars` files in the test directory override the ones in the main directory, but only for tests in that directory.

So to make a value overridable from CI, leave it out of the test file.

---

## Lab 06: sensitive vs ephemeral

### 1. The `leak` block

```
Error: Invalid use of ephemeral value
  with terraform_data.leak,
  on main.tf line 52, in resource "terraform_data" "leak":
  52:   input = var.session_token
```

Ephemeral values can only flow into places that are never persisted: locals, provider configuration, **write-only** arguments (`*_wo`), ephemeral outputs of child modules, and provisioner or connection blocks. `input` gets stored in state, so Terraform refuses at plan time rather than leaking it.

### 2. Secrets in plan files

```bash
terraform plan -out=tfplan
unzip -p tfplan | grep -ac sk-lab                        # 7
terraform show -json tfplan | grep -o 'sk-lab[^"]*'      # sk-lab-0000-not-a-real-key
```

A saved plan is a zip containing the config, the **prior state** and the planned values. `strings tfplan` finds nothing only because the zip is compressed. Treat plan files exactly like state: don't upload them as public CI artifacts, encrypt them, expire them quickly. The repo's `.gitignore` already excludes `tfplan`, `plan.json` and `plan.txt`.

### 3. Length 24 → 32

```
  # random_password.stored must be replaced
      ~ length      = 24 -> 32 # forces replacement
Plan: 1 to add, 0 to change, 1 to destroy.
```

The managed password is stored in state. Changing an argument the provider marks `ForceNew` means "destroy the old one and create a new one", and every consumer of the old value would break. The ephemeral password has no state to compare against. It's generated fresh on every run and never appears in a plan, so there's nothing to show. That's also why an ephemeral value **can't** be something that must stay stable between runs, like a database password you set once. For that, use a managed secret, ideally sent through a write-only argument.

### 4. `nonsensitive()`

`terraform console` prints the plain value. `nonsensitive()` only removes the *redaction marker*: the value was already in state in plain text.

It's appropriate when you've **derived something that's genuinely not secret** from a sensitive value and Terraform can't tell. Examples: `nonsensitive(length(var.password) >= 16)` in an output, or a resource ID that a provider over-cautiously marks sensitive. It's never appropriate for printing the secret itself in a pipeline, because CI logs last longer than you think.
