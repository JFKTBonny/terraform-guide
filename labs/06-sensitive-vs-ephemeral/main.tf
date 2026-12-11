terraform {
  required_version = ">= 1.11"

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

# 1. A normal (managed) resource. Its result is SENSITIVE, but it's STORED in state.
resource "random_password" "stored" {
  length  = 24
  special = false
}

# 2. An ephemeral resource. It exists only during this run and is NEVER written to state or plan.
ephemeral "random_password" "not_stored" {
  length  = 24
  special = false
}

# 3. A sensitive input that reaches a resource: redacted in output, but stored in state.
variable "api_key" {
  type      = string
  default   = "sk-lab-0000-not-a-real-key"
  sensitive = true
}

resource "terraform_data" "uses_api_key" {
  input = var.api_key
}

# 4. An ephemeral input: can only flow into ephemeral contexts (locals, provider config,
#    write-only arguments, ephemeral outputs of child modules).
variable "session_token" {
  type      = string
  default   = "tok-lab-0000"
  ephemeral = true
}

locals {
  # Locals derived from ephemeral values are ephemeral too.
  # tflint-ignore: terraform_unused_declarations
  token_length = length(var.session_token)
}

# Uncomment to see Terraform refuse to persist an ephemeral value:
#
# resource "terraform_data" "leak" {
#   input = var.session_token
# }
#
# Error: Invalid use of ephemeral value
#   Ephemeral values are not valid for "input", because it is not a write-only attribute
#   and must be persisted to state.

output "stored_password" {
  value     = random_password.stored.result
  sensitive = true # required: Terraform errors if you omit it
}
