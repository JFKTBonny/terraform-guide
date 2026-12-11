# Integration tests: real API calls against Floci, the local AWS emulator. No AWS account.
#   make floci-up
#   terraform -chdir=modules/s3-bucket init -test-directory=tests-floci && terraform -chdir=modules/s3-bucket test -test-directory=tests-floci
# (or simply: make floci-test)
#
# Unlike the mocked unit tests in ../tests, every value asserted here was returned by the
# emulated S3 API, so this also catches wrong argument combinations the mock would accept.

provider "aws" {
  region                      = "eu-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    s3  = "http://localhost:4566"
    sts = "http://localhost:4566"
  }
}

variables {
  name          = "acme-floci-it-data"
  force_destroy = true
}

run "setup" {
  command = apply

  module {
    source = "./tests-floci/setup"
  }

  assert {
    condition     = output.log_bucket == "acme-floci-it-logs"
    error_message = "Log bucket name not returned by the emulator."
  }
}

run "creates_secure_bucket" {
  command = apply

  variables {
    lifecycle_rules = {
      archive = {
        prefix                = "archive/"
        transition_to_ia_days = 30
        expiration_days       = 365
      }
    }
    access_logging = {
      target_bucket = run.setup.log_bucket
    }
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning should be Enabled."
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "Block Public Access must be fully on."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "SSE-S3 expected."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this.rule) == 2
    error_message = "Expected the multipart-abort rule plus 'archive'."
  }

  assert {
    condition     = strcontains(aws_s3_bucket_policy.this.policy, "DenyInsecureTransport")
    error_message = "TLS-only policy missing."
  }

  assert {
    condition     = aws_s3_bucket_logging.this[0].target_bucket == "acme-floci-it-logs"
    error_message = "Access logging should target the log bucket."
  }
}

run "versioning_can_be_suspended_in_place" {
  command = apply

  variables {
    versioning_enabled = false
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Suspended"
    error_message = "Versioning should now be Suspended."
  }
}
