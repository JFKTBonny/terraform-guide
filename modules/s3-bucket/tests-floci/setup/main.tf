# Test fixture: a log-target bucket, built with the module under test.
terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

module "logs" {
  source = "../.."

  name               = "acme-floci-it-logs"
  accept_access_logs = true
  force_destroy      = true
}

output "log_bucket" {
  description = "Name of the log-target bucket."
  value       = module.logs.id
}
