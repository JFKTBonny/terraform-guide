# Terraform cheat sheet

One page. Details live in [`docs/`](docs/).

## Workflow

```bash
terraform init                          # -upgrade | -reconfigure | -migrate-state | -backend-config=F
terraform fmt -recursive && terraform validate
terraform plan -out=tfplan              # -var-file=F | -detailed-exitcode | -refresh-only | -replace=ADDR
terraform apply tfplan
terraform test                          # -filter=F | -verbose | -junit-xml=F
terraform console                       # try expressions
```

## Plan symbols

`+` create · `-` destroy · `~` update in place · `-/+` replace (destroy first) · `+/-` replace (create first) · `<=` read · `# forces replacement` → read twice

## Variables

```hcl
variable "x" {
  type        = object({ a = string, b = optional(number, 3) })
  description = "..."
  default     = null
  nullable    = true        # false: null → default
  sensitive   = false       # redact in output (still in state)
  ephemeral   = false       # 1.10: never in state/plan
  const       = false       # 1.15: usable during init (module source/version)
  deprecated  = null        # 1.15: "use y instead"
  validation {
    condition     = var.x == null || length(var.x.a) > 0
    error_message = "x.a must not be empty."
  }
}
```

Precedence: default < `TF_VAR_` < `terraform.tfvars` < `*.auto.tfvars` < `-var-file` / `-var`

## Collections

```hcl
[for v in list : upper(v)]                    # list → list
{for k, v in map : k => v if v.enabled}       # map → filtered map
{for o in objs : o.name => o}                 # list → map
{for k, v in map : v.group => k...}           # group into lists
merge([for t, c in teams : {for u in c.members : "${t}/${u}" => {team = t, user = u}}]...)  # flatten nested
values(aws_x.this)[*].id                      # for_each → ids
one(aws_x.this[*].id)                         # count 0/1 → value or null
try(var.cfg.db.port, 5432)                    # safe nested access
can(regex("^[a-z-]+$", var.name))             # validation helper
cidrsubnet("10.0.0.0/16", 4, 2)               # → 10.0.32.0/20
```

## Meta-arguments

```hcl
count      = var.enabled ? 1 : 0              # on/off only
for_each   = var.map_or_set_of_strings        # keys known at plan time
depends_on = [aws_iam_role_policy.x]          # hidden deps only
provider   = aws.us_east_1
lifecycle {
  prevent_destroy       = true
  create_before_destroy = true
  ignore_changes        = [tags["Owner"]]
  replace_triggered_by  = [terraform_data.v]
  precondition {
    condition     = var.x != ""
    error_message = "..."
  }
  postcondition {
    condition     = self.encrypted
    error_message = "..."
  }
  action_trigger {                                 # 1.14
    events  = [after_create, after_update]
    actions = [action.aws_lambda_invoke.warm]
  }
}
```

## State operations (config-driven)

```hcl
moved {
  from = aws_s3_bucket.old
  to   = aws_s3_bucket.new
}

import {
  to = aws_s3_bucket.x
  id = "bucket-name"
}

import {
  for_each = local.buckets
  to       = aws_s3_bucket.x[each.key]
  id       = each.value
}

removed {
  from = aws_s3_bucket.x
  lifecycle {
    destroy = false
  }
}
```

```bash
terraform plan -generate-config-out=generated.tf     # write config for imports
terraform state pull > backup.tfstate                # before any manual surgery
terraform force-unlock LOCK_ID                       # only if the holder is dead
```

## Testing

```hcl
mock_provider "aws" {}
variables { name = "test" }
run "defaults" {
  command = plan
  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "versioning off"
  }
}
run "bad_name" {
  command         = plan
  variables {
    name = "Bad!"
  }
  expect_failures = [var.name]
}
```

## S3 backend

```hcl
terraform {
  backend "s3" {
    bucket       = "acme-tfstate"
    key          = "prod/app/terraform.tfstate"
    region       = "eu-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
```

## Local AWS (Floci)

```bash
make floci-up                                  # emulator on http://localhost:4566
make floci-apply STACK=live/dev/storage        # real stack, local state, fake creds
make floci-test                                # module tests in tests-floci/
make floci-rehearsal                           # apply → re-plan (no changes) → destroy, every stack
make floci-down
```

## Docker / Kubernetes / Helm

```hcl
provider "docker" {}                                   # or host = "ssh://user@host"
provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "kind-tf-lab"
}
provider "helm" {
  kubernetes = {                                       # v3: attribute, not block
    config_path = "~/.kube/config"
  }
}

resource "helm_release" "x" {
  name    = "x"
  chart   = "x"
  version = "1.2.3"                                    # always pin
  atomic  = true
  values  = [yamlencode({ replicaCount = 2 })]
  set     = [{ name = "service.type", value = "ClusterIP" }]   # v3: list of objects
}
```

Use `*_v1`/`_v2` Kubernetes resources · cluster and in-cluster config in **separate stacks** · apps that deploy daily → GitOps ([ch. 19](docs/19-docker-and-kubernetes.md))

## Debug

```bash
TF_LOG=DEBUG TF_LOG_PATH=tf.log terraform plan
terraform show -json tfplan | jq -r '.resource_changes[] | select(.change.actions != ["no-op"]) | "\(.change.actions|join(",")) \(.address)"'
```

## Never

Commit state · commit secrets · `?ref=main` · `count` over named lists · provider blocks in modules · laptop applies to prod · `ignore_changes = all` without a comment
