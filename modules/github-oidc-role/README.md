# github-oidc-role

An IAM role that GitHub Actions assumes through OIDC. There are no access keys to store or rotate. The trust policy is pinned to **one repository** and an **explicit list of subjects**, and the module refuses wildcards.

## Typical pair per environment

```hcl
module "plan_role" {
  source            = "../../modules/github-oidc-role"
  name              = "gh-prod-plan"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "acme/infra"
  subjects          = ["pull_request"]                  # any PR in this repo can PLAN
  inline_policy_json = data.aws_iam_policy_document.prod_read.json
}

module "apply_role" {
  source            = "../../modules/github-oidc-role"
  name              = "gh-prod-apply"
  oidc_provider_arn = aws_iam_openid_connect_provider.github.arn
  repository        = "acme/infra"
  subjects          = ["environment:prod"]             # only jobs gated by the 'prod' Environment can APPLY
  inline_policy_json        = data.aws_iam_policy_document.prod_write.json
  permissions_boundary_arn  = aws_iam_policy.boundary.arn
}
```

Store the ARNs as **Environment variables** in GitHub (`AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN`). See [`live/bootstrap`](../../live/bootstrap) for a complete setup and [docs/08](../../docs/08-cicd-github-actions.md#authentication-oidc-never-static-keys) for the reasoning.

## Why the plan role must be read-only

A pull request can change the code that runs during `plan` (data sources, provider configuration, `external` programs). Treat the plan role as if an untrusted contributor holds it.

## Tests

```bash
terraform init && terraform test
```

Tests assert the exact `sub` and `aud` conditions and that wildcards are rejected.

## Integration tests on a local AWS emulator

[`tests-floci/`](tests-floci) applies the module for real against [Floci](../../docs/18-local-aws-with-floci.md) and asserts on what the emulated API returned:

```bash
make floci-up
terraform init -test-directory=tests-floci && terraform test -test-directory=tests-floci
```

<!-- BEGIN_TF_DOCS -->
<!-- Run `make docs` to generate the inputs/outputs tables here. -->
<!-- END_TF_DOCS -->
