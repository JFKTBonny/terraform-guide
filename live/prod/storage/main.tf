# A thin root stack: naming + module calls + environment-specific inputs.
# Compare with ../../dev/storage/main.tf: the structure is identical, only the inputs differ.

module "naming" {
  source = "../../../modules/naming"

  namespace   = "acme"
  project     = "platform"
  environment = "prod"
  owner       = "team-platform"
  repository  = "github.com/acme/infra//live/prod/storage"
  components  = ["logs", "artifacts", "exports"]
}

# The log bucket is its own module call: other buckets reference module.log_bucket.id,
# which gives Terraform a real dependency (it's created before anything logs into it).
module "log_bucket" {
  source = "../../../modules/s3-bucket"

  name               = module.naming.names["logs"]
  accept_access_logs = true
  force_destroy      = false # prod: AWS refuses to delete non-empty buckets

  lifecycle_rules = {
    tiering = {
      transition_to_ia_days      = 30
      expiration_days            = 365
      noncurrent_expiration_days = 30
    }
  }
}

module "bucket" {
  source   = "../../../modules/s3-bucket"
  for_each = local.buckets

  name            = module.naming.names[each.key]
  force_destroy   = false # prod: AWS refuses to delete non-empty buckets
  lifecycle_rules = each.value.lifecycle_rules

  access_logging = {
    target_bucket = module.log_bucket.id
    target_prefix = "${each.key}/"
  }
}

locals {
  # Environment-specific settings live here, in one place.
  buckets = {
    artifacts = {
      lifecycle_rules = {
        builds = { prefix = "builds/", transition_to_ia_days = 30, expiration_days = 180 }
      }
    }
    exports = {
      lifecycle_rules = {
        expire = { transition_to_ia_days = 30, expiration_days = 90 }
      }
    }
  }
}
