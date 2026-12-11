# s3-bucket

A secure-by-default S3 bucket. Use it for any bucket that isn't a public website.

## What you get without asking

| Control | Setting | Can callers turn it off? |
|---|---|---|
| Block Public Access | all four on | no |
| ACLs | disabled (`BucketOwnerEnforced`) | no |
| Encryption at rest | SSE-S3, or SSE-KMS with bucket keys if `kms_key_arn` is set | no (only choose which) |
| TLS-only access | bucket policy denies `aws:SecureTransport = false` | no |
| Incomplete multipart uploads | aborted after 7 days | no |
| Versioning | on | yes (`versioning_enabled = false`) |
| Noncurrent versions | expire after 90 days per custom rule (default) | yes, per rule |
| `force_destroy` | off | yes, for sandboxes |
| Access-log target | off | yes: `accept_access_logs = true` adds the policy grant S3 log delivery needs (same account only) |

The "no" column is deliberate: a module's value is in the guarantees it keeps. If you need a public website bucket, that's a different module with a different review.

## Usage

```hcl
module "artifacts" {
  source = "../../../modules/s3-bucket"

  name        = module.naming.names["artifacts"]
  kms_key_arn = aws_kms_key.data.arn

  lifecycle_rules = {
    old-builds = {
      prefix                = "builds/"
      transition_to_ia_days = 30
      expiration_days       = 180
    }
  }

  access_logging = {
    target_bucket = "acme-log-archive-prod"
  }
}
```

A full runnable example is in [`examples/complete`](examples/complete).

## Protecting important buckets

`prevent_destroy` can't be set from a variable in Terraform, so it isn't in this module. For buckets you can't lose, wrap the call or add protection in the stack:

- Leave `force_destroy = false` (the default): AWS refuses to delete a non-empty bucket.
- Add a policy-as-code rule that blocks deletes of `aws_s3_bucket` in prod ([docs/07](../../docs/07-testing-and-policy.md#policy-as-code-on-plans)).
- Turn on S3 Object Lock or AWS Backup for data that must survive anything.

## Tests

```bash
terraform init
terraform test                    # unit + validation tests, mocked provider, ~seconds
```

- [`tests/unit.tftest.hcl`](tests/unit.tftest.hcl): defaults, KMS, lifecycle, logging, the real bucket policy JSON, versioning toggle.
- [`tests/validation.tftest.hcl`](tests/validation.tftest.hcl): one failing case per validation rule.

## Changelog discipline

Any change to resource names inside this module must ship with `moved` blocks ([docs/06](../../docs/06-refactoring-and-import.md#moved-blocks)), or every caller's bucket gets replaced.

## Integration tests on a local AWS emulator

[`tests-floci/`](tests-floci) applies the module for real against [Floci](../../docs/18-local-aws-with-floci.md) and asserts on what the emulated API returned:

```bash
make floci-up
terraform init -test-directory=tests-floci && terraform test -test-directory=tests-floci
```

<!-- BEGIN_TF_DOCS -->
<!-- Run `make docs` to generate the inputs/outputs tables here. -->
<!-- END_TF_DOCS -->
