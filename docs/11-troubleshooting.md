# 11. Troubleshooting

Organized by **symptom**. Each entry: what you see → why → what to do.

## Debugging toolkit

```bash
export TF_LOG=DEBUG              # TRACE | DEBUG | INFO | WARN | ERROR | JSON
export TF_LOG_PATH=./tf.log      # write to a file instead of stderr
export TF_LOG_CORE=WARN          # quieter core...
export TF_LOG_PROVIDER=TRACE     # ...while seeing every provider API call

terraform console                # evaluate expressions against current state
terraform validate -json | jq    # structured diagnostics
terraform plan -out=p && terraform show -json p | jq '.resource_changes[] | select(.change.actions != ["no-op"]) | {address, actions: .change.actions}'
terraform providers              # which module needs which provider
terraform version                # exact CLI + provider versions for bug reports
```

**Delete `tf.log` afterwards**: trace logs contain request bodies and can include secrets.

## Init problems

### `Error: Failed to query available provider packages`

- No network / proxy: set `HTTPS_PROXY`, or use a provider mirror.
- Typo in `source`: it's `hashicorp/aws`, not `aws`.
- Constraint impossible: two modules require conflicting versions. `terraform providers` shows who requires what.

### `Error: Inconsistent dependency lock file`

The lock file doesn't satisfy the constraints (someone changed a constraint without updating the lock).

```bash
terraform init -upgrade                # pick new versions within constraints, update lock
make lock                              # re-add checksums for all platforms
```

### `the cached package ... does not match any of the checksums recorded in the dependency lock file`

The lock file has checksums only for another OS/architecture. Run `terraform providers lock -platform=...` for every platform your team and CI use.

### `Backend configuration changed`

You edited the backend block or switched `-backend-config` files.

- Moving state to the new location → `terraform init -migrate-state`
- Switching environment (Option B layout), not moving anything → `terraform init -reconfigure`

### `Error: Module not installed`

Run `terraform init` after adding or changing a `module` block or its `source`/`version`.

## Plan problems

### `Invalid for_each argument ... depends on resource attributes that cannot be determined until apply`

`for_each` keys must be known at plan time. You're keying on something computed (an ID, an ARN).

```hcl
# Bad: keys are IDs of subnets created in this apply
for_each = toset(aws_subnet.private[*].id)

# Good: keys from config; values can be unknown
for_each = aws_subnet.private          # map keyed by AZ, from a for_each resource
# or
for_each = { for k, s in aws_subnet.private : k => s.id }
```

If there's truly no static key, split into two stacks or two applies. As a last resort, use `-target` once to create the dependency first.

### `Invalid count argument ... cannot be determined until apply`

Same cause. Common trigger: `count = length(var.list_from_another_resource)`. Use a variable known at plan time, or `for_each` over a map with static keys.

### `Cycle: a → b → a`

Two things reference each other. Typical: two security groups that allow each other inline. Fix: separate rule resources (`aws_vpc_security_group_ingress_rule`) that reference both groups, so the groups themselves don't depend on each other.

### `Reference to undeclared resource` / `Unsupported attribute`

Typo, or the attribute was removed in a newer provider major. Check the resource's docs **for your provider version**.

### `Inconsistent conditional result types`

The two branches of `? :` have different types (often object literals with different attributes). Make both sides the same shape or use `null`.

### Perpetual diff: plan always shows the same change

| Cause | Fix |
|---|---|
| JSON documents (policies) formatted differently from what the API returns | Build with `jsonencode()` or `aws_iam_policy_document`, not raw strings |
| Case or format normalization by the API (`"Enabled"` vs `"enabled"`, CIDR formats) | Match the API's canonical form |
| Another system modifies the attribute | `ignore_changes` with a comment |
| Order of a list the API treats as a set | Sort in config, or check if the provider offers a set-typed argument |
| Provider bug | Check the provider's issue tracker; pin a fixed version |

### Plan wants to replace something you didn't touch

- Look for `# forces replacement` next to an attribute in the plan.
- Did a module's internal resource names change? (missing `moved`)
- Did a `for_each` key change (e.g. you changed how keys are built)?
- Did a data source return something new (e.g. `most_recent = true` AMI)? Pin it or use `ignore_changes` on that attribute.

## Apply problems

### `Error acquiring the state lock`

See [chapter 5](05-state-and-backends.md#locking). Wait (`-lock-timeout`), find the holder, `force-unlock` only if it's dead.

### `Error: Provider produced inconsistent final plan` / `inconsistent result after apply`

A provider bug, usually triggered by unknown values. Re-running apply often succeeds. Report it to the provider with a minimal reproduction; pin a working version meanwhile.

### `already exists` (e.g. `BucketAlreadyOwnedByYou`, `EntityAlreadyExists`)

The object exists but isn't in state: created by hand, created by another stack, or a previous apply crashed before recording it. `import` it (or rename yours).

### `AccessDenied` / `UnauthorizedOperation`

- Which identity is Terraform using? `aws sts get-caller-identity` (or the provider's equivalent).
- Is the right role assumed (`assume_role` in provider, or env vars)?
- SCPs/permissions boundaries/organization policies can deny even with an allow in IAM.
- For AWS, decode messages with `aws sts decode-authorization-message`.

### Timeouts

```hcl
resource "aws_db_instance" "main" {
  # ...
  timeouts {
    create = "90m"
    update = "90m"
    delete = "60m"
  }
}
```

### Throttling (`Rate exceeded`, `TooManyRequests`)

Lower `-parallelism`, split large states, configure provider retry settings (AWS provider: `max_retries`, `retry_mode = "adaptive"`).

## Destroy problems

### `Instance cannot be destroyed ... lifecycle.prevent_destroy`

Working as designed. If you really mean it: remove `prevent_destroy` in a reviewed PR, apply, then destroy.

### Destroy hangs or fails on dependencies

Something created outside Terraform depends on your resource (ENIs from Lambda in a subnet, objects in a bucket, images in a registry). Clean those up, or use `force_destroy` where it exists, but only with intent.

### `Provider configuration not present`

You removed a `provider` block (or a module that configured one) while resources that need it are still in state. Restore the provider block, apply a `removed`/destroy for those resources, then remove the provider.

## State problems

| Symptom | Fix |
|---|---|
| `state snapshot was created by Terraform vX, which is newer than current vY` | Upgrade your CLI to match (state upgrades are one-way) |
| Two stacks manage the same object | Decide the owner; `removed { destroy = false }` in the other |
| Resource in state but deleted in reality | `plan` shows a create. Apply to recreate, or `removed` to forget |
| State lost/corrupted | Restore a previous version from the bucket ([chapter 5](05-state-and-backends.md#disaster-recovery)) |

## Testing problems

### `terraform test` tries to use real credentials

You didn't mock the provider in that file, or a run uses a provider block. Add `mock_provider "aws" {}` at file level.

### Mocked values break logic (e.g. invalid JSON for a policy)

Generated mock values are random strings. Give `defaults` in `mock_resource` / `mock_data` for attributes your code parses.

### `expect_failures` test fails with "expected failure was not produced"

Your validation passed. Either the test input isn't actually invalid, or the check runs at apply time (conditions on unknown values). Use `command = plan` with known inputs or override values.

## When you're stuck

1. Reduce: reproduce in a tiny config (labs are a good template).
2. `TF_LOG_PROVIDER=TRACE` and read the actual API request/response.
3. Search the provider's GitHub issues with the exact error text.
4. Check whether the behaviour changed in a recent provider release (pin the previous version and compare).
