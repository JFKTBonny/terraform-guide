# The trust policy is the security boundary of this module, so it's tested precisely.

mock_provider "aws" {}

variables {
  name              = "gh-prod-apply"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
  repository        = "acme/infra"
  subjects          = ["environment:prod"]
}

run "trust_policy_is_scoped" {
  command = plan

  assert {
    condition = (
      jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]
      == ["repo:acme/infra:environment:prod"]
    )
    error_message = "The sub condition must list exactly the allowed subjects."
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:aud"] == "sts.amazonaws.com"
    error_message = "The aud condition must be sts.amazonaws.com."
  }

  assert {
    condition     = !strcontains(aws_iam_role.this.assume_role_policy, "StringLike")
    error_message = "Trust policy must not use StringLike (wildcards)."
  }
}

run "multiple_subjects" {
  command = plan

  variables {
    name     = "gh-dev-plan"
    subjects = ["pull_request", "ref:refs/heads/main"]
  }

  assert {
    condition     = output.allowed_subjects == ["repo:acme/infra:pull_request", "repo:acme/infra:ref:refs/heads/main"]
    error_message = "allowed_subjects output is wrong."
  }
}

run "attaches_policies" {
  command = plan

  variables {
    managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    inline_policy_json  = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.managed) == 1 && length(aws_iam_role_policy.inline) == 1
    error_message = "Expected one managed attachment and one inline policy."
  }
}

run "rejects_wildcard_subject" {
  command = plan
  variables {
    subjects = ["environment:*"]
  }
  expect_failures = [var.subjects]
}

run "rejects_wildcard_repository" {
  command = plan
  variables {
    repository = "acme/*"
  }
  expect_failures = [var.repository]
}

run "rejects_wrong_oidc_provider" {
  command = plan
  variables {
    oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/accounts.google.com"
  }
  expect_failures = [var.oidc_provider_arn]
}
