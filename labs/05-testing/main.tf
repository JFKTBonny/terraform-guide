# A small pure-logic module: plan a VPC's subnets. It's the module under test.
terraform {
  required_version = ">= 1.11"
}

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be valid CIDR notation."
  }

  validation {
    condition     = try(tonumber(split("/", var.vpc_cidr)[1]) <= 20, true)
    error_message = "vpc_cidr must be /20 or larger."
  }
}

variable "azs" {
  description = "Availability zones (1-4)."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 1 && length(var.azs) <= 4
    error_message = "Between 1 and 4 AZs are supported."
  }

  validation {
    condition     = length(distinct(var.azs)) == length(var.azs)
    error_message = "AZs must be unique."
  }
}

variable "create_public_subnets" {
  description = "Also plan public subnets."
  type        = bool
  default     = true
}

locals {
  # Private: one large subnet per AZ (newbits 3 => /19 out of a /16), using slots 0-3 of 8.
  # Public: one small subnet per AZ (newbits 6 => /22), in slots 56-59, the last /19.
  private = { for i, az in distinct(var.azs) : az => cidrsubnet(var.vpc_cidr, 3, i) }
  public = var.create_public_subnets ? {
    for i, az in distinct(var.azs) : az => cidrsubnet(var.vpc_cidr, 6, 56 + i)
  } : {}
}

resource "terraform_data" "subnet" {
  for_each = merge(
    { for az, cidr in local.private : "private-${az}" => cidr },
    { for az, cidr in local.public : "public-${az}" => cidr },
  )
  input = each.value
}

output "private_subnets" {
  value = local.private
}

output "public_subnets" {
  value = local.public
}

output "subnet_count" {
  value = length(terraform_data.subnet)
}
