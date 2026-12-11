# A complete, runnable example. It doubles as an integration test fixture:
#   cd examples/complete && terraform init && terraform apply   (needs AWS credentials; creates two buckets)

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

provider "aws" {
  region = "eu-south-1"
}

resource "random_id" "suffix" {
  byte_length = 3
}

module "log_bucket" {
  source = "../.."

  name               = "example-logs-${random_id.suffix.hex}"
  force_destroy      = true # example only
  accept_access_logs = true

  lifecycle_rules = {
    expire-logs = {
      expiration_days = 30
    }
  }
}

module "data_bucket" {
  source = "../.."

  name          = "example-data-${random_id.suffix.hex}"
  force_destroy = true # example only

  access_logging = {
    target_bucket = module.log_bucket.id
  }

  lifecycle_rules = {
    archive = {
      prefix                = "archive/"
      transition_to_ia_days = 30
      expiration_days       = 365
    }
  }
}

output "data_bucket_arn" {
  value = module.data_bucket.arn
}

output "log_bucket_arn" {
  value = module.log_bucket.arn
}
