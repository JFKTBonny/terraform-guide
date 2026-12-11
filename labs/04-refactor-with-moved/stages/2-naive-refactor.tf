# Stage 2: the "obvious" refactor. Better name, for_each keyed by AZ... and no moved blocks.
terraform {
  required_version = ">= 1.11"
}

variable "azs" {
  type    = list(string)
  default = ["eu-south-1a", "eu-south-1b", "eu-south-1c"]
}

locals {
  private_subnets = { for i, az in var.azs : az => cidrsubnet("10.0.0.0/16", 8, i) }
}

resource "terraform_data" "private" {
  for_each = local.private_subnets

  triggers_replace = {
    az   = each.key
    cidr = each.value
  }
}
