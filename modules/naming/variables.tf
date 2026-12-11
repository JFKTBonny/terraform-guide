variable "namespace" {
  description = "Short organization prefix, e.g. 'acme'. Lowercase letters and digits, 2-8 chars."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.namespace))
    error_message = "namespace must be 2-8 lowercase letters/digits, starting with a letter."
  }
}

variable "project" {
  description = "Project or product name, e.g. 'checkout'."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,19}$", var.project)) && !endswith(var.project, "-")
    error_message = "project must be 2-20 chars: lowercase letters, digits, hyphens; start with a letter; not end with a hyphen."
  }
}

variable "environment" {
  description = "Environment name."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod", "sandbox"], var.environment)
    error_message = "environment must be one of: dev, staging, prod, sandbox."
  }
}

variable "components" {
  description = "Component names to generate full names for, e.g. [\"api\", \"logs\"]."
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.components : can(regex("^[a-z][a-z0-9-]{0,19}$", c))])
    error_message = "Each component must be 1-20 chars: lowercase letters, digits, hyphens; start with a letter."
  }
}

variable "max_length" {
  description = "Maximum length of any generated name. 63 fits S3 buckets and most DNS labels."
  type        = number
  default     = 63
  nullable    = false
}

variable "owner" {
  description = "Owning team, used in the Owner tag."
  type        = string
}

variable "repository" {
  description = "Path to the code managing these resources, e.g. 'github.com/acme/infra//live/prod/storage'."
  type        = string
  default     = null
}

variable "cost_center" {
  description = "Optional cost center tag."
  type        = string
  default     = null
}

variable "extra_tags" {
  description = "Additional tags. Cannot override the standard tags."
  type        = map(string)
  default     = {}
  nullable    = false
}
