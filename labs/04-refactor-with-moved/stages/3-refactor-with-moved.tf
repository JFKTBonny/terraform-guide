# Stage 3: the same refactor, plus moved blocks. Same objects, new addresses.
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

moved {
  from = terraform_data.subnet[0]
  to   = terraform_data.private["eu-south-1a"]
}

moved {
  from = terraform_data.subnet[1]
  to   = terraform_data.private["eu-south-1b"]
}

moved {
  from = terraform_data.subnet[2]
  to   = terraform_data.private["eu-south-1c"]
}
