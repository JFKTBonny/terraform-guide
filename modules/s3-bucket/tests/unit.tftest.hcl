# Unit tests: mocked AWS provider, so no credentials and no cost.
#   terraform init && terraform test

mock_provider "aws" {
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::acme-test-bucket"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

variables {
  name = "acme-test-bucket"
}

run "secure_defaults" {
  command = apply

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "All four Block Public Access settings must be on."
  }

  assert {
    condition     = aws_s3_bucket_ownership_controls.this.rule[0].object_ownership == "BucketOwnerEnforced"
    error_message = "ACLs must be disabled (BucketOwnerEnforced)."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning must be enabled by default."
  }

  assert {
    condition     = output.encryption == "AES256"
    error_message = "Default encryption must be SSE-S3."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this.rule) == 1
    error_message = "Only the multipart-abort rule should exist by default."
  }

  assert {
    condition     = length(aws_s3_bucket_logging.this) == 0
    error_message = "Access logging must be off unless configured."
  }

  assert {
    condition     = aws_s3_bucket.this.force_destroy == false
    error_message = "force_destroy must default to false."
  }

  assert {
    condition     = output.arn == "arn:aws:s3:::acme-test-bucket"
    error_message = "arn output must come from the bucket."
  }
}

run "kms_encryption" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:eu-south-1:123456789012:alias/data"
  }

  assert {
    condition     = output.encryption == "aws:kms"
    error_message = "SSE-KMS expected when kms_key_arn is set."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).bucket_key_enabled
    error_message = "Bucket keys must be enabled with SSE-KMS (cuts KMS cost)."
  }
}

run "lifecycle_rules" {
  command = apply

  variables {
    lifecycle_rules = {
      logs = {
        prefix                = "logs/"
        transition_to_ia_days = 30
        expiration_days       = 365
      }
      tmp = {
        prefix          = "tmp/"
        expiration_days = 7
      }
    }
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this.rule) == 3
    error_message = "Expected the default rule plus two custom rules."
  }

  assert {
    condition     = contains([for r in aws_s3_bucket_lifecycle_configuration.this.rule : r.id], "logs")
    error_message = "Rule ids must come from the map keys."
  }
}

run "access_logging" {
  command = apply

  variables {
    access_logging = {
      target_bucket = "acme-log-archive"
    }
  }

  assert {
    condition     = aws_s3_bucket_logging.this[0].target_prefix == "acme-test-bucket/"
    error_message = "target_prefix should default to '<bucket name>/'."
  }
}

run "policy_enforces_tls_only" {
  command = apply

  assert {
    condition = anytrue([
      for st in jsondecode(aws_s3_bucket_policy.this.policy).Statement :
      st.Effect == "Deny" && try(st.Condition.Bool["aws:SecureTransport"], "") == "false"
    ])
    error_message = "Bucket policy must deny non-TLS requests."
  }

  assert {
    condition     = length(jsondecode(aws_s3_bucket_policy.this.policy).Statement) == 1
    error_message = "Only the TLS statement is expected by default."
  }
}

run "log_target_bucket" {
  command = apply

  variables {
    accept_access_logs = true
  }

  assert {
    condition = anytrue([
      for st in jsondecode(aws_s3_bucket_policy.this.policy).Statement :
      st.Effect == "Allow" && try(st.Principal.Service, "") == "logging.s3.amazonaws.com"
    ])
    error_message = "Log target buckets must allow the S3 logging service to write."
  }

  assert {
    condition = anytrue([
      for st in jsondecode(aws_s3_bucket_policy.this.policy).Statement :
      try(st.Condition.StringEquals["aws:SourceAccount"], "") == "123456789012"
    ])
    error_message = "Log delivery must be restricted to the bucket's own account."
  }
}

run "versioning_can_be_suspended" {
  command = apply

  variables {
    versioning_enabled = false
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Suspended"
    error_message = "Versioning should be Suspended when disabled."
  }
}
