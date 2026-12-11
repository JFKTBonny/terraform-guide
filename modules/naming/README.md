# naming

A utility module with **no resources and no providers**. It turns a handful of inputs into consistent names and tags for every stack.

```
<namespace>-<project>-<environment>-<component>
acme-checkout-prod-api
```

## Why a module for this?

- One convention, enforced by validation, instead of string interpolation copy-pasted across stacks.
- Standard tags that callers **can't** accidentally override (e.g. `Environment`).
- Length checks fail at plan time, not when the cloud API rejects a 70-character bucket name.
- It's a good first example of a fully tested module: the tests need no provider at all.

## Usage

```hcl
module "naming" {
  source = "../../../modules/naming"

  namespace   = "acme"
  project     = "checkout"
  environment = "prod"
  owner       = "team-payments"
  repository  = "github.com/acme/infra//live/prod/storage"
  components  = ["logs", "artifacts"]
}

provider "aws" {
  default_tags {
    tags = module.naming.tags
  }
}

resource "aws_s3_bucket" "logs" {
  bucket = module.naming.names["logs"]   # acme-checkout-prod-logs
}
```

## Test

```bash
terraform init
terraform test
```

<!-- BEGIN_TF_DOCS -->
<!-- Run `make docs` to generate the inputs/outputs tables here. -->
<!-- END_TF_DOCS -->
