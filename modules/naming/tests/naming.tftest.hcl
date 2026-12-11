# Pure logic: no provider, no credentials, runs anywhere in under a second.
#   terraform init && terraform test

variables {
  namespace   = "acme"
  project     = "checkout"
  environment = "prod"
  owner       = "platform"
  components  = ["api", "logs"]
}

run "builds_prefix_and_names" {
  command = plan

  assert {
    condition     = output.prefix == "acme-checkout-prod"
    error_message = "Unexpected prefix: ${output.prefix}"
  }

  assert {
    # Compare via jsonencode: `==` between a map and an object literal is always false (different types).
    condition     = jsonencode(output.names) == jsonencode({ api = "acme-checkout-prod-api", logs = "acme-checkout-prod-logs" })
    error_message = "Unexpected names: ${jsonencode(output.names)}"
  }

  assert {
    condition     = output.is_production
    error_message = "prod must be flagged as production."
  }
}

run "standard_tags_cannot_be_overridden" {
  command = plan

  variables {
    extra_tags = {
      Environment = "dev" # attempt to override: must be ignored
      Team        = "payments"
    }
  }

  assert {
    condition     = output.tags["Environment"] == "prod"
    error_message = "extra_tags must not override standard tags."
  }

  assert {
    condition     = output.tags["Team"] == "payments"
    error_message = "extra_tags must be included."
  }

  assert {
    condition     = output.tags["ManagedBy"] == "terraform"
    error_message = "ManagedBy tag missing."
  }
}

run "optional_tags_only_when_set" {
  command = plan

  assert {
    condition     = !contains(keys(output.tags), "CostCenter")
    error_message = "CostCenter must be absent when not set."
  }
}

run "optional_tags_present_when_set" {
  command = plan

  variables {
    cost_center = "cc-1234"
    repository  = "github.com/acme/infra//live/prod/storage"
  }

  assert {
    condition     = output.tags["CostCenter"] == "cc-1234" && output.tags["Repository"] == "github.com/acme/infra//live/prod/storage"
    error_message = "Optional tags must be set when provided."
  }
}

run "rejects_unknown_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "rejects_bad_component" {
  command = plan

  variables {
    components = ["Api_Gateway"]
  }

  expect_failures = [var.components]
}

run "enforces_max_length" {
  command = plan

  variables {
    max_length = 20
  }

  expect_failures = [output.names]
}
