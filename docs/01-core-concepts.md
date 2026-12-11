# 1. Core concepts and mental model

Most Terraform problems come from a fuzzy mental model. This chapter is about **how Terraform thinks**, so that plans, errors and edge cases stop being surprising.

## Three sources of truth

```mermaid
flowchart LR
    C["Configuration<br/>*.tf files<br/><b>what you want</b>"]
    S["State<br/>terraform.tfstate<br/><b>what Terraform manages</b>"]
    R["Real infrastructure<br/>cloud APIs<br/><b>what exists</b>"]
    R -- "refresh (read)" --> S
    C -- "diff" --> P["Plan"]
    S -- "diff" --> P
    P -- "apply (create / update / delete)" --> R
    P -- "record results" --> S
```

- **Configuration** is desired state. It's code, reviewed in PRs.
- **State** maps each resource *address* in config (`aws_s3_bucket.logs`) to a real *object* (`acme-prod-logs`), plus the last-known attributes of that object.
- **Real infrastructure** is the truth on the ground, which may have **drifted** (someone clicked in the console).

Terraform only manages objects **in its state**. If an object exists in the cloud but not in state, Terraform doesn't know about it, and `apply` will try to create a duplicate (and usually fail with "already exists"). That's what `import` fixes.

## What `plan` actually does

1. **Load and validate** configuration; build the dependency graph.
2. **Refresh**: for every resource in state, ask the provider to read the real object. Update the in-memory state with what it finds (drift becomes visible here).
3. **Diff**: for each resource, compare config vs refreshed state; the provider decides whether a change is in-place (`~`) or requires replacement (`-/+`).
4. **Evaluate** checks, conditions and outputs.
5. Produce a **plan**: an ordered set of actions, plus the planned values (some of which are *unknown* until apply).

Variations:

| Command | Refresh? | Proposes changes? | Use for |
|---|---|---|---|
| `terraform plan` | yes | yes | normal work |
| `terraform plan -refresh-only` | yes | only state updates | see and accept drift without changing infra |
| `terraform plan -refresh=false` | **no** | yes | speed on huge states; risky since drift is invisible |
| `terraform plan -minimal-refresh` *(1.17)* | only resources with proposed changes | yes | faster plans on large states, safer than `-refresh=false` |
| `terraform plan -destroy` | yes | destroy everything | previewing teardown |

`apply` without a plan file runs a fresh plan first. **`apply tfplan` applies exactly the saved plan** and fails if state changed in between. That's why CI should always use saved plans.

## Resources, data sources, and the rest

| Block | What it does | Lifecycle |
|---|---|---|
| `resource` | Terraform owns the object: creates, updates, deletes it | full CRUD |
| `data` | Reads something that exists; Terraform doesn't own it | read each plan |
| `ephemeral` *(1.10)* | Opens something temporary (a secret, a token) during the run; never stored | open/renew/close per run |
| `module` | Groups resources behind an interface | n/a |
| `import` / `moved` / `removed` | Instructions about **state**, not infrastructure | one-off, reviewed in PRs |
| `check` *(1.5)* | Assertions that warn but don't block | evaluated every plan/apply |
| `action` *(1.14)* | Provider-defined imperative operation (invoke a Lambda, invalidate a CDN) | on demand or on lifecycle events |
| `list` *(1.14, `.tfquery.hcl`)* | Query existing infrastructure for discovery/bulk import | `terraform query` |

## Addresses

Every object in state has an address. You'll use them in `-target`, `moved`, `import`, `state` commands and test assertions.

```
aws_instance.web                          resource
aws_instance.web[0]                       count instance
aws_instance.web["blue"]                  for_each instance
data.aws_ami.ubuntu                       data source
module.network.aws_vpc.this               resource in a module
module.app["eu"].aws_lb.this              resource in a for_each module instance
module.a.module.b.aws_iam_role.this       nested modules
action.aws_lambda_invoke.warm             action (1.14+)
```

In shells, quote addresses with brackets: `terraform state show 'aws_instance.web["blue"]'`.

## The dependency graph

Terraform builds a directed acyclic graph (DAG) from **references** between blocks. It then walks the graph in parallel (default 10 concurrent operations), creating things before the things that depend on them, and destroying in reverse order.

```hcl
resource "aws_vpc" "main" { cidr_block = "10.0.0.0/16" }

resource "aws_subnet" "a" {
  vpc_id     = aws_vpc.main.id        # reference = implicit dependency
  cidr_block = "10.0.1.0/24"
}
```

- **Implicit dependencies** (references) are precise and preferred.
- **`depends_on`** is for dependencies Terraform can't see, such as "this Lambda needs that IAM policy attached before it runs", where nothing in the Lambda references the attachment. It's coarse: it makes the whole dependent wait, and on data sources and modules it defers reads to apply time (see [anti-patterns](12-patterns-and-anti-patterns.md#anti-patterns)).

Visualize: `terraform graph | dot -Tsvg > graph.svg`, or `terraform graph -format=mermaid` *(1.16)* to paste into GitHub Markdown.

## Known and unknown values

During planning, some values don't exist yet: the ID of a VPC that hasn't been created is **unknown** ("known after apply"). Unknown values propagate: anything computed from an unknown is also unknown.

This explains several rules that otherwise seem arbitrary:

- **`for_each` and `count` must be known at plan time**, because Terraform must know *how many* instances and *what keys* exist to build the graph. Key on names from your variables, not on IDs from resources.
- **Provider configuration** can't depend on resources created in the same apply, at least not reliably (classic example: configuring the Kubernetes provider from a cluster created in the same stack). Split the stacks.
- **Conditions** on unknown values are deferred to apply, so a postcondition can still fail after a "clean" plan.
- **`const` variables** *(1.15)* exist because module `source`, provider requirements *(1.17)* and backends are resolved during `init`, before anything else is known.

## Providers

A provider is a separate plugin binary that speaks gRPC to Terraform core. Core knows nothing about AWS; the provider knows nothing about your graph.

- **Source address**: `registry.terraform.io/hashicorp/aws`, usually written `hashicorp/aws`.
- **Version constraint** in `required_providers`; exact versions and checksums are recorded in `.terraform.lock.hcl`.
- **Configuration** (`provider "aws" { region = ... }`) belongs in root modules only.
- **Aliases** allow multiple configurations of the same provider (regions, accounts).

Providers decide whether a change is in-place or forces replacement, and how to normalize values. That's why "perpetual diffs" are usually provider quirks, not core bugs.

## State, in a bit more depth

The state file is JSON. Never edit it by hand, but it's worth knowing what's in it:

```json
{
  "version": 4,
  "terraform_version": "1.17.0",
  "serial": 42,
  "lineage": "8c3f...",
  "outputs": { "...": "..." },
  "resources": [
    {
      "mode": "managed",
      "type": "aws_s3_bucket",
      "name": "logs",
      "provider": "provider[\"registry.terraform.io/hashicorp/aws\"]",
      "instances": [ { "attributes": { "bucket": "acme-prod-logs", "...": "..." } } ]
    }
  ]
}
```

- **`serial`** increments on every write; backends use it to reject stale writes.
- **`lineage`** identifies "this state's history"; pushing a state with a different lineage is refused (protects you from overwriting another stack's state).
- **`attributes`** include *every* attribute, **including secrets in plain text**. This is the single most important security fact about Terraform.

## Lifecycle meta-arguments

```hcl
resource "aws_db_instance" "main" {
  # ...
  lifecycle {
    prevent_destroy       = true                           # any plan that destroys this errors out
    create_before_destroy = true                           # replacement creates new first (needs unique names)
    ignore_changes        = [tags["LastPatched"]]          # someone else manages this attribute
    replace_triggered_by  = [terraform_data.engine_bump]   # replace when another object changes (1.2)

    precondition {                                         # assumptions, checked before apply (1.2)
      condition     = var.multi_az || var.environment != "prod"
      error_message = "Prod databases must be Multi-AZ."
    }
    postcondition {                                        # guarantees, checked after apply (1.2)
      condition     = self.storage_encrypted
      error_message = "Storage must be encrypted."
    }
  }
}
```

Notes:

- `prevent_destroy` must be a literal in Terraform. You can't drive it from a variable (OpenTofu 1.12 can, see [chapter 14](14-opentofu.md)). It also doesn't help if you delete the whole resource block; then the protection is gone too. Pair it with the cloud-side flag (`deletion_protection = true`).
- `create_before_destroy` propagates: dependencies of a CBD resource also become CBD.
- `ignore_changes = all` turns Terraform into "create only" for that resource. Use it rarely and with a comment.

## Workspaces (CLI)

`terraform workspace new feature-x` creates a second state in the same backend, same code. Useful for **identical, short-lived copies** (PR preview environments). Not recommended for dev vs prod isolation, because the code, backend and credentials are shared, and the active workspace is invisible in code review. See [chapter 3](03-project-structure.md#environments-directories-vs-workspaces-vs-tfvars).

## Summary

- Terraform is a **diff engine** between config, state and reality.
- State is a **mapping plus a cache**, and it's **sensitive**.
- The **graph** comes from references; `depends_on` is a last resort.
- **Unknown values** explain most "why can't I do X" errors.
- **Saved plans** are the contract between review and apply.
