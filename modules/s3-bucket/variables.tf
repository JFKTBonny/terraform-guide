variable "name" {
  description = "Globally unique bucket name."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$", var.name))
    error_message = "name must be 3-63 chars of lowercase letters, digits and hyphens, starting and ending with a letter or digit. Dots are not allowed (they break TLS for virtual-hosted URLs)."
  }

  validation {
    condition     = !strcontains(var.name, "--") && !startswith(var.name, "xn--") && !endswith(var.name, "-s3alias")
    error_message = "name must not contain '--', start with 'xn--' or end with '-s3alias' (reserved by S3)."
  }
}

variable "versioning_enabled" {
  description = "Keep previous versions of objects. Strongly recommended for anything you can't recreate."
  type        = bool
  default     = true
  nullable    = false
}

variable "kms_key_arn" {
  description = "KMS key for SSE-KMS. When null, SSE-S3 (AES256) is used."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:\\d{12}:(key|alias)/.+$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key or alias ARN."
  }
}

variable "lifecycle_rules" {
  description = <<-EOT
    Lifecycle rules keyed by rule id. All day counts are optional:
      prefix                     - object key prefix the rule applies to ("" = whole bucket)
      transition_to_ia_days      - move current objects to STANDARD_IA after N days (>= 30)
      expiration_days            - delete current objects after N days
      noncurrent_expiration_days - delete previous versions after N days
  EOT
  type = map(object({
    prefix                     = optional(string, "")
    transition_to_ia_days      = optional(number)
    expiration_days            = optional(number)
    noncurrent_expiration_days = optional(number, 90)
  }))
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for id, r in var.lifecycle_rules :
      r.transition_to_ia_days == null || try(r.transition_to_ia_days >= 30, false)
    ])
    error_message = "transition_to_ia_days must be at least 30 (S3 minimum for STANDARD_IA)."
  }

  validation {
    condition = alltrue([
      for id, r in var.lifecycle_rules :
      r.expiration_days == null || r.transition_to_ia_days == null || try(r.expiration_days > r.transition_to_ia_days, false)
    ])
    error_message = "expiration_days must be greater than transition_to_ia_days when both are set."
  }

  validation {
    condition     = alltrue([for id, r in var.lifecycle_rules : can(regex("^[A-Za-z0-9_.-]{1,255}$", id))])
    error_message = "Lifecycle rule ids must be 1-255 chars of letters, digits, '-', '_' or '.'."
  }
}

variable "access_logging" {
  description = "Server access logging. null disables it (e.g. for the log bucket itself)."
  type = object({
    target_bucket = string
    target_prefix = optional(string)
  })
  default = null
}

variable "accept_access_logs" {
  description = "Make this bucket a target for S3 server access logs from buckets in the same account (adds the required bucket policy statement)."
  type        = bool
  default     = false
  nullable    = false
}

variable "force_destroy" {
  description = "Allow Terraform to delete the bucket even if it contains objects. Keep false outside sandboxes."
  type        = bool
  default     = false
  nullable    = false
}

variable "tags" {
  description = "Tags for the bucket (in addition to provider default_tags)."
  type        = map(string)
  default     = {}
  nullable    = false
}
