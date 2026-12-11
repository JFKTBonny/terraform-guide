# Lab 04: Refactor with `moved`

**Goal:** rename a resource and convert `count` → `for_each` with a plan that says **0 to add, 0 to change, 0 to destroy**.

The lab directory's `main.tf` is swapped between three stages in [`stages/`](stages).

## Stage 1: deploy the original

```bash
cp stages/1-original.tf main.tf
terraform init
terraform apply -auto-approve
terraform state list
```

```
terraform_data.subnet[0]
terraform_data.subnet[1]
terraform_data.subnet[2]
```

## Stage 2: the naive refactor

```bash
cp stages/2-naive-refactor.tf main.tf
terraform plan
```

### Observe

```
Plan: 3 to add, 0 to change, 3 to destroy.
```

Terraform has no way to know that `terraform_data.subnet[0]` and `terraform_data.private["eu-south-1a"]` are the same thing. For real subnets, this plan would delete every subnet (and fail, or take down everything in them). **Don't apply it.**

## Stage 3: refactor with `moved`

```bash
cp stages/3-refactor-with-moved.tf main.tf
terraform plan
```

### Observe

```
  # terraform_data.subnet[0] has moved to terraform_data.private["eu-south-1a"]
  # terraform_data.subnet[1] has moved to terraform_data.private["eu-south-1b"]
  # terraform_data.subnet[2] has moved to terraform_data.private["eu-south-1c"]

Plan: 0 to add, 0 to change, 0 to destroy.
```

Apply it, then check the new addresses:

```bash
terraform apply -auto-approve
terraform state list
```

In a root stack you'd now delete the `moved` blocks in a follow-up PR (after every environment has applied). In a shared module, you'd keep them for at least one major version.

## Challenges

Worked, verified answers: [SOLUTIONS.md](../SOLUTIONS.md#lab-04-refactor-with-moved).

1. **Move into a module.** Create `modules/subnets/` containing the `for_each` resource, call it as `module "network"`, and write the `moved` blocks that make the plan show only moves. (Address: `module.network.terraform_data.this["eu-south-1a"]`.)
2. **Chained moves.** Rename `terraform_data.private` to `terraform_data.private_subnet` while keeping the stage-3 `moved` blocks. Does Terraform handle `subnet[0] → private[...] → private_subnet[...]`?
3. **The wrong move.** Swap two keys in the `moved` blocks (`[0]` → `eu-south-1b`). What does the plan show, and why is this dangerous with real resources?
4. **Remove without destroying.** Replace the resource with a `removed` block (`lifecycle { destroy = false }`) and check that state becomes empty while the plan destroys nothing.
