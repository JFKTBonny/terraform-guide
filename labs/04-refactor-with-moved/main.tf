# Stage 1: the code you inherited. count over a list, and a vague resource name.
terraform {
  required_version = ">= 1.11"
}

variable "azs" {
  type    = list(string)
  default = ["eu-south-1a", "eu-south-1b", "eu-south-1c"]
}

resource "terraform_data" "subnet" {
  count = length(var.azs)

  # Changing these forces replacement, like a real subnet's AZ or CIDR.
  triggers_replace = {
    az   = var.azs[count.index]
    cidr = cidrsubnet("10.0.0.0/16", 8, count.index)
  }
}
