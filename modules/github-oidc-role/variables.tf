variable "name" {
  description = "IAM role name, e.g. 'gh-prod-apply'."
  type        = string

  validation {
    condition     = can(regex("^[\\w+=,.@-]{1,64}$", var.name))
    error_message = "name must be a valid IAM role name (1-64 chars)."
  }
}

variable "oidc_provider_arn" {
  description = "ARN of the IAM OIDC provider for token.actions.githubusercontent.com (created once per account)."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::\\d{12}:oidc-provider/token\\.actions\\.githubusercontent\\.com$", var.oidc_provider_arn))
    error_message = "oidc_provider_arn must be the GitHub Actions OIDC provider ARN."
  }
}

variable "repository" {
  description = "GitHub repository allowed to assume the role, as 'owner/name'."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.repository))
    error_message = "repository must look like 'owner/name' with no wildcards."
  }
}

variable "subjects" {
  description = <<-EOT
    Allowed OIDC subject suffixes after 'repo:<owner/name>:'. Examples:
      "environment:prod"      - jobs that declare `environment: prod` (use for apply roles)
      "pull_request"          - pull request workflows (use for read-only plan roles)
      "ref:refs/heads/main"   - pushes to main
  EOT
  type        = list(string)

  validation {
    condition     = length(var.subjects) > 0
    error_message = "At least one subject is required."
  }

  validation {
    condition     = alltrue([for s in var.subjects : !strcontains(s, "*") && !strcontains(s, "?")])
    error_message = "Wildcards are not allowed in subjects. Every workflow that matches could assume this role."
  }

  validation {
    condition     = alltrue([for s in var.subjects : can(regex("^(environment:[A-Za-z0-9._-]+|pull_request|ref:refs/(heads|tags)/[A-Za-z0-9._/-]+)$", s))])
    error_message = "Each subject must be 'environment:<name>', 'pull_request' or 'ref:refs/heads|tags/<name>'."
  }
}

variable "managed_policy_arns" {
  description = "Managed policies to attach."
  type        = set(string)
  default     = []
  nullable    = false
}

variable "inline_policy_json" {
  description = "Optional inline policy document (JSON). Use aws_iam_policy_document to build it."
  type        = string
  default     = null
}

variable "permissions_boundary_arn" {
  description = "Optional permissions boundary. Recommended for apply roles that can create IAM roles."
  type        = string
  default     = null
}

variable "max_session_duration" {
  description = "Maximum session length in seconds (3600-43200). Keep it close to your longest apply."
  type        = number
  default     = 3600
  nullable    = false

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "tags" {
  description = "Tags for the role."
  type        = map(string)
  default     = {}
  nullable    = false
}
