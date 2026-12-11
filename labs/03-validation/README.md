# Lab 03: Validation, conditions and checks

**Goal:** learn which tool to use for which kind of rule, and what each failure looks like.

| Tool | When it runs | On failure | Use for |
|---|---|---|---|
| `validation` | plan (first thing) | error | Rules about **one input** (or, since 1.9, inputs together) |
| `precondition` | plan/apply, before the resource | error | **Assumptions** a resource makes |
| `postcondition` | after the resource is planned/applied | error | **Guarantees** about the result |
| `check` | end of plan/apply | **warning** | Health and hygiene you want to see but not block on |

## Steps

```bash
terraform init
terraform apply -auto-approve
```

Now break things on purpose and read each message:

```bash
terraform plan -var environment=production                    # validation
terraform plan -var instance_count=2.5                         # validation
terraform plan -var cidr_block=10.0.0.0/24                     # second validation
terraform plan -var cidr_block=banana                          # first validation (second is guarded)
terraform plan -var environment=prod                           # cross-variable validation (multi_az)
terraform plan -var environment=prod -var multi_az=true        # precondition (instance_count)
terraform plan -var environment=staging -var instance_count=12 # check block → WARNING, plan still succeeds
```

### Observe

- Validation errors appear **before** any resource is evaluated.
- The `cidr_block=banana` case: the second validation wraps its parsing in `try(..., true)`, so only the first (clear) error appears. Always guard validations that parse input.
- The `check` warning doesn't stop `apply`. In CI you'd surface it (drift workflow) rather than block on it.

## Challenges

Worked, verified answers: [SOLUTIONS.md](../SOLUTIONS.md#lab-03-validation).

1. Add a validation that `owner_email` must be on the `example.com` domain in `prod` only.
2. Move the "prod needs ≥ 3 instances" rule from the precondition into a variable validation. When is each placement better?
3. Write a `check` that warns when any instance name is longer than 13 characters, listing the offending names.
4. Make the postcondition fail on purpose. What do you have to change, and why is it hard to trigger here? (Hint: postconditions catch *provider* surprises.)
