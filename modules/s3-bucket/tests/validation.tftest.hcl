# Every validation rule gets a failing case. These only plan, against a mock.

mock_provider "aws" {}

variables {
  name = "acme-test-bucket"
}

run "rejects_uppercase_name" {
  command = plan
  variables {
    name = "Acme-Bucket"
  }
  expect_failures = [var.name]
}

run "rejects_dots_in_name" {
  command = plan
  variables {
    name = "acme.test.bucket"
  }
  expect_failures = [var.name]
}

run "rejects_reserved_prefix" {
  command = plan
  variables {
    name = "xn--acme-bucket"
  }
  expect_failures = [var.name]
}

run "rejects_invalid_kms_arn" {
  command = plan
  variables {
    kms_key_arn = "my-key"
  }
  expect_failures = [var.kms_key_arn]
}

run "rejects_early_ia_transition" {
  command = plan
  variables {
    lifecycle_rules = {
      logs = { transition_to_ia_days = 10 }
    }
  }
  expect_failures = [var.lifecycle_rules]
}

run "rejects_expiration_before_transition" {
  command = plan
  variables {
    lifecycle_rules = {
      logs = {
        transition_to_ia_days = 60
        expiration_days       = 30
      }
    }
  }
  expect_failures = [var.lifecycle_rules]
}
