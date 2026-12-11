# Integration tests against Floci (emulated IAM). Run with: make floci-test

provider "aws" {
  region                      = "eu-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true

  endpoints {
    iam = "http://localhost:4566"
    sts = "http://localhost:4566"
  }
}

run "setup_oidc_provider" {
  command = apply

  module {
    source = "./tests-floci/setup"
  }
}

run "creates_scoped_role" {
  command = apply

  variables {
    name                = "gh-floci-apply"
    oidc_provider_arn   = run.setup_oidc_provider.oidc_provider_arn
    repository          = "acme/infra"
    subjects            = ["environment:prod"]
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
  }

  assert {
    condition     = can(regex("^arn:aws:iam::\\d{12}:role/gh-floci-apply$", output.arn))
    error_message = "Unexpected role ARN: ${output.arn}"
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]
      == "repo:acme/infra:environment:prod"
      ||
      jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]
      == ["repo:acme/infra:environment:prod"]
    )
    error_message = "Trust policy subject did not round-trip through IAM."
  }
}
