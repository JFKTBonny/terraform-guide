variable "account_id" {
  description = "AWS account ID this bootstrap runs in. Guards against applying to the wrong account."
  type        = string

  validation {
    condition     = can(regex("^\\d{12}$", var.account_id))
    error_message = "account_id must be 12 digits."
  }
}

variable "region" {
  description = "Region for the state bucket."
  type        = string
  default     = "eu-south-1"
}

variable "namespace" {
  description = "Organization prefix used in names."
  type        = string
  default     = "acme"
}

variable "github_repository" {
  description = "Repository whose workflows may assume the CI roles, as 'owner/name'."
  type        = string
}

variable "environments" {
  description = "Environments that get a plan role and an apply role. Must match the GitHub Environment names."
  type        = set(string)
  default     = ["dev", "prod"]
}

variable "create_oidc_provider" {
  description = "Create the GitHub OIDC provider. Set false if the account already has one."
  type        = bool
  default     = true
}
