# 7. Testing and policy

Testing infrastructure code is about catching mistakes **as early and as cheaply as possible**. Layer your checks so that most problems die on a laptop in seconds, not in prod at 2 a.m.

## The test pyramid for Terraform

| Layer | Tool | Speed | Needs cloud? | Catches |
|---|---|---|---|---|
| Format | `terraform fmt -check` | ms | no | style noise |
| Static validation | `terraform validate` | s | no | syntax, types, bad references |
| Lint | TFLint (+ provider rulesets) | s | no | invalid instance types, deprecated syntax, unused declarations |
| Security scan | Checkov, Trivy | s | no | public buckets, open security groups, missing encryption |
| Contracts | `validation`, pre/postconditions | at plan | no* | bad inputs, broken assumptions |
| Unit tests | `terraform test` + `mock_provider` | s | **no** | module logic, defaults, toggles, validation |
| Plan tests | `terraform test` with `command = plan` | s–min | read-only | config vs real provider schemas, data lookups |
| Emulator tests | `terraform test` / full stack apply against [Floci](18-local-aws-with-floci.md) | s | **no** (emulated) | API-level errors, convergence, destroy order |
| Integration tests | `terraform test` with `command = apply` | min | **yes** | real API behaviour |
| Policy on plans | OPA/Conftest, Sentinel, Terraform Policy | s | no | org rules on what's about to change |
| Continuous checks | `check` blocks, drift detection | ongoing | yes | regressions in live infra |

\* Contracts that reference data sources need provider access.

## Contracts in code

### Input validation

```hcl
variable "retention_days" {
  type = number
  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1827, 3653], var.retention_days)
    error_message = "retention_days must be a CloudWatch-supported value."
  }
}
```

### Preconditions: assumptions about inputs or the environment

```hcl
data "aws_vpc" "selected" {
  id = var.vpc_id
}

resource "aws_lb" "this" {
  # ...
  lifecycle {
    precondition {
      condition     = data.aws_vpc.selected.enable_dns_hostnames
      error_message = "VPC ${var.vpc_id} must have DNS hostnames enabled."
    }
  }
}
```

### Postconditions: guarantees about results

```hcl
data "aws_ami" "app" {
  most_recent = true
  owners      = ["self"]
  filter {
    name   = "name"
    values = ["app-*"]
  }

  lifecycle {
    postcondition {
      condition     = self.architecture == "arm64"
      error_message = "Expected an arm64 AMI; got ${self.architecture}."
    }
  }
}
```

### `check` blocks: non-blocking assertions (1.5)

```hcl
check "api_health" {
  data "http" "health" {
    url = "https://${aws_lb.this.dns_name}/healthz"
  }

  assert {
    condition     = data.http.health.status_code == 200
    error_message = "API health endpoint returned ${data.http.health.status_code}."
  }
}

check "certificate_not_expiring" {
  assert {
    condition     = timecmp(aws_acm_certificate.this.not_after, timeadd(plantimestamp(), "720h")) > 0
    error_message = "Certificate expires within 30 days."
  }
}
```

Failures are **warnings**. Run plans on a schedule (drift workflow) and alert on them.

## `terraform test` (1.6+)

Test files (`*.tftest.hcl`) live in `tests/` (default) or next to the module. Each file runs its `run` blocks **in order**, sharing state between them; everything created with `command = apply` is destroyed at the end.

### Anatomy

```hcl
# tests/defaults.tftest.hcl

variables {                         # file-level defaults for all runs
  name = "acme-test-bucket"
}

provider "aws" {                    # optional: configure providers for real runs
  region = "eu-south-1"
}

run "creates_with_secure_defaults" {
  command = plan                    # plan (fast, read-only) or apply (default)

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning must be enabled by default."
  }
}

run "rejects_uppercase_names" {
  command = plan
  variables {
    name = "Not_Valid"
  }
  expect_failures = [var.name]      # the test PASSES if this validation fails
}
```

### Unit tests with mocks (1.7): no cloud, no credentials

```hcl
mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::mocked-bucket"
    }
  }
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

run "unit" {
  command = apply                    # "applies" against the mock, instantly
  assert {
    condition     = output.arn == "arn:aws:s3:::mocked-bucket"
    error_message = "arn output must come from the bucket."
  }
}
```

Unset computed attributes get generated fake values. Use `defaults` when your logic depends on their shape (e.g. a JSON document or an ARN format).

### Overrides: replace one thing, keep the rest real

```hcl
run "with_fake_vpc" {
  override_data {
    target = data.aws_vpc.selected
    values = { enable_dns_hostnames = false }
  }
  command         = plan
  expect_failures = [aws_lb.this]    # precondition should fail
}

run "with_stubbed_module" {
  override_module {
    target  = module.network
    outputs = { vpc_id = "vpc-123", private_subnet_ids = ["subnet-a", "subnet-b"] }
  }
  command = plan
}
```

Also available: `override_resource`, and the same blocks at file level or inside `mock_provider`.

### Testing examples and helper modules

```hcl
run "setup" {
  module {
    source = "./tests/setup"         # e.g. create a KMS key the module needs
  }
}

run "example_complete" {
  module {
    source = "./examples/complete"   # run the published example as a test
  }
  assert {
    condition     = output.bucket_arn != ""
    error_message = "Example must output an ARN."
  }
}
```

Reference earlier runs' outputs: `run.setup.kms_key_arn`.

### Useful options

```bash
terraform test                                   # all tests
terraform test -filter=tests/defaults.tftest.hcl # one file
terraform test -verbose                          # print plans/state for each run
terraform test -junit-xml=results.xml            # CI reports (GA in 1.11)
terraform test -parallelism=4                    # 1.12
```

- `parallel = true` on run blocks *(1.12)* lets independent runs execute concurrently.
- `state_key = "x"` on a run gives it a separate state, for testing several independent instances in one file.
- `plan_options { refresh = false, replace = [...], mode = refresh-only }` on a run.
- Since **1.13**, declare `variable` blocks inside test files for externally supplied variables (otherwise complex external values may error).
- Since **1.17**, `mock_provider` also covers ephemeral resources.

### What to test in a module

- Defaults are secure (encryption, versioning, public access).
- Each feature toggle: on produces the resources, off produces none (`length(x) == 0`).
- Every validation rule: one passing case, one `expect_failures` case.
- Outputs are wired correctly.
- Pre/postconditions fire when they should (use overrides to provoke them).

See [`modules/s3-bucket/tests`](../modules/s3-bucket/tests) and [`modules/naming/tests`](../modules/naming/tests).

### Integration tests

Before paying for a sandbox run, rehearse against a local emulator: this repo keeps `tests-floci/` next to `tests/` for that ([chapter 18](18-local-aws-with-floci.md)).

Run `command = apply` tests against a **sandbox account**, on a schedule or before tagging a module release, not on every PR (they cost money and time). Use unique names (`run.setup.suffix` from a `random_id`) to avoid collisions between parallel runs.

## Linting with TFLint

```hcl
# .tflint.hcl
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  version = "0.44.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
```

```bash
tflint --init          # download plugins
tflint --recursive     # lint every module directory
```

What it catches that `validate` doesn't: invalid instance types/regions, deprecated interpolation, unused variables, missing `required_providers`, naming conventions, undocumented variables/outputs.

## Security scanning

```bash
checkov -d . --framework terraform --quiet
trivy config --severity HIGH,CRITICAL .
```

- Run on **code** in pre-commit and CI; optionally also on **plan JSON** (`checkov -f plan.json`) to evaluate resolved values.
- Suppress findings **inline with a reason** so suppressions are reviewed:

```hcl
resource "aws_s3_bucket" "public_site" {
  #checkov:skip=CKV_AWS_20:Public website bucket by design, served via CloudFront OAC
  bucket = "acme-www"
}
```

## Policy as code on plans

Policies answer "is this change allowed?" using the **plan**, which includes resolved values and the actions about to happen.

### OPA / Conftest (vendor-neutral)

```bash
terraform plan -out=tfplan
terraform show -json tfplan > plan.json
conftest test plan.json --policy policy/
```

```rego
# policy/deny_destroy_prod_data.rego
package main

import rego.v1

protected_types := {"aws_db_instance", "aws_rds_cluster", "aws_s3_bucket", "aws_dynamodb_table"}

deny contains msg if {
  some rc in input.resource_changes
  rc.type in protected_types
  "delete" in rc.change.actions
  msg := sprintf("%s would be deleted. Protected types need a manual approval path.", [rc.address])
}
```

```rego
# policy/require_tags.rego
package main

import rego.v1

required := {"Project", "Environment", "Owner"}

deny contains msg if {
  some rc in input.resource_changes
  some action in rc.change.actions
  action in {"create", "update"}
  tags := rc.change.after.tags_all          # undefined for untaggable types → rule doesn't fire
  is_object(tags)
  missing := required - {k | some k, _ in tags}
  count(missing) > 0
  msg := sprintf("%s is missing tags: %v", [rc.address, missing])
}
```

### HCP Terraform: Sentinel or OPA policy sets

Policies are evaluated between plan and apply, with advisory / soft-mandatory / hard-mandatory enforcement levels.

### Terraform Policy (GA in 1.17)

Terraform 1.17 made **Terraform Policy** generally available: the `-policies` flag on `plan`, `apply` and `query` evaluates policies as part of the run without an experimental build. Check the Terraform Policy documentation for the policy language and file layout before adopting it.

## Pre-commit

Wire the fast layers into every commit. See [`.pre-commit-config.yaml`](../.pre-commit-config.yaml):

```bash
pre-commit install
pre-commit run --all-files
```

## Recommended setup by repo type

| Repo | On every commit | On every PR | Nightly / release |
|---|---|---|---|
| Module | fmt, validate, tflint, checkov, terraform-docs | + `terraform test` (mocked) + Floci integration tests | integration tests in sandbox before tagging |
| Live stacks | fmt, tflint, checkov | + Floci rehearsal (apply → re-plan → destroy) + plan per changed stack, policy on plan JSON | drift detection (plan with `-detailed-exitcode`), `check` block warnings |
