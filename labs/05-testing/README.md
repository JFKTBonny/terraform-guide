# Lab 05: Testing with `terraform test`

**Goal:** write assertions, test validation failures with `expect_failures`, and let a test catch a real bug.

`main.tf` is a small module that plans private and public subnets for a VPC. [`tests/subnets.tftest.hcl`](tests/subnets.tftest.hcl) tests it.

## Steps

```bash
terraform init
terraform test
terraform test -verbose     # shows the plan/state of each run
```

```
tests/subnets.tftest.hcl... in progress
  run "private_subnets_are_planned_per_az"... pass
  run "public_subnets_are_optional"... pass
  run "subnets_do_not_overlap_with_four_azs"... pass
  run "apply_creates_everything"... pass
  run "rejects_small_vpc"... pass
  run "rejects_duplicate_azs"... pass
tests/subnets.tftest.hcl... tearing down
tests/subnets.tftest.hcl... pass

Success! 6 passed, 0 failed.
```

### Anatomy (read the test file alongside this)

- A file-level `variables` block sets defaults for every `run`.
- `command = plan` is fast and creates nothing; `command = apply` creates for real (here: only `terraform_data`) and **destroys at the end of the file**.
- `expect_failures = [var.vpc_cidr]` makes a run **pass** when that validation fails.
- Assertions can reference outputs (`output.x`), resources, and variables.

## Let a test catch a bug

In `main.tf`, change the private subnets to use **newbits 2** (`/18` each) instead of 3:

```hcl
private = { for i, az in distinct(var.azs) : az => cidrsubnet(var.vpc_cidr, 2, i) }
```

Run `terraform test` again. With 4 AZs, the 4th private `/18` (`10.0.192.0/18`) now swallows the public subnets in `10.0.224.0/19`. `subnets_do_not_overlap_with_four_azs` fails and tells you why. Revert the change.

## Challenges

Worked, verified answers: [SOLUTIONS.md](../SOLUTIONS.md#lab-05-testing).

1. Add a run that checks every subnet is inside the VPC (hint: mask each subnet's address to the VPC prefix length and compare).
2. Add a variable `public_subnet_newbits` with a validation, and a test that rejects values that would make public subnets larger than private ones.
3. Add `parallel = true` to the plan-only runs (1.12+) and run `terraform test -parallelism=4`. Which runs can't be parallel, and why?
4. Write a test that uses `-var` from the command line: `terraform test -var 'vpc_cidr=172.16.0.0/16'`. What wins: the file's `variables` block or `-var`?
