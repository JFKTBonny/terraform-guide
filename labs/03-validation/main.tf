terraform {
  required_version = ">= 1.11"
}

variable "environment" {
  type    = string
  default = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be dev, staging or prod (got '${var.environment}')."
  }
}

variable "instance_count" {
  type    = number
  default = 1

  validation {
    condition     = var.instance_count >= 1 && var.instance_count <= 20 && floor(var.instance_count) == var.instance_count
    error_message = "instance_count must be a whole number between 1 and 20."
  }
}

variable "cidr_block" {
  type    = string
  default = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr_block, 0))
    error_message = "cidr_block must be valid CIDR notation, e.g. 10.0.0.0/16."
  }

  validation {
    # try(): if the value can't be parsed, the first validation already reports it.
    condition     = try(tonumber(split("/", var.cidr_block)[1]) <= 20, true)
    error_message = "cidr_block must be /20 or larger to fit the subnet plan."
  }
}

variable "multi_az" {
  type    = bool
  default = false

  # 1.9+: a validation can reference other variables.
  validation {
    condition     = var.multi_az || var.environment != "prod"
    error_message = "prod requires multi_az = true."
  }
}

variable "owner_email" {
  type    = string
  default = "platform@example.com"

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[a-z]{2,}$", var.owner_email))
    error_message = "owner_email must be an email address."
  }
}

locals {
  instance_names = [for i in range(var.instance_count) : format("app-%s-%02d", var.environment, i + 1)]
}

resource "terraform_data" "cluster" {
  input = {
    names    = local.instance_names
    cidr     = var.cidr_block
    multi_az = var.multi_az
  }

  lifecycle {
    # Precondition: an assumption that combines several inputs.
    precondition {
      condition     = var.environment != "prod" || var.instance_count >= 3
      error_message = "prod needs at least 3 instances for quorum."
    }

    # Postcondition: a guarantee about the result.
    postcondition {
      condition     = length(self.output.names) == var.instance_count
      error_message = "Expected ${var.instance_count} instance names."
    }
  }
}

# A check block: warns, never blocks.
check "cost_guard" {
  assert {
    condition     = var.environment == "prod" || var.instance_count <= 10
    error_message = "${var.instance_count} instances in ${var.environment}. Is that intentional? Non-prod usually needs <= 10."
  }
}

output "instance_names" {
  value = local.instance_names
}
