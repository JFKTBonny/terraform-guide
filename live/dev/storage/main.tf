# A thin root stack: naming + module calls + environment-specific inputs.
# Compare with ../../prod/storage/main.tf: the structure is identical, only the inputs differ.

module "naming" {
  source = "../../../modules/naming"

  namespace   = "acme"
  project     = "platform"
  environment = "dev"
  owner       = "team-platform"
  repository  = "github.com/acme/infra//live/dev/storage"
  components  = ["logs", "artifacts", "exports"]
}

# The log bucket is its own module call: other buckets reference module.log_bucket.id,
# which gives Terraform a real dependency (it's created before anything logs into it).
module "log_bucket" {
  source = "../../../modules/s3-bucket"

  name               = module.naming.names["logs"]
  accept_access_logs = true
  force_destroy      = true # dev: tear down freely

  lifecycle_rules = {
    expire = {
      expiration_days            = 30
      noncurrent_expiration_days = 7
    }
  }
}

module "bucket" {
  source   = "../../../modules/s3-bucket"
  for_each = local.buckets

  name            = module.naming.names[each.key]
  force_destroy   = true # dev: tear down freely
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
        builds = { prefix = "builds/", expiration_days = 14, noncurrent_expiration_days = 7 }
      }
    }
    exports = {
      lifecycle_rules = {
        expire = { expiration_days = 7, noncurrent_expiration_days = 1 }
      }
    }
  }
}
