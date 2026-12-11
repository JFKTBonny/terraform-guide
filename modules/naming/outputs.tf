output "prefix" {
  description = "Common prefix: <namespace>-<project>-<environment>."
  value       = local.prefix

  precondition {
    condition     = length(local.prefix) <= var.max_length
    error_message = "Prefix '${local.prefix}' is longer than max_length (${var.max_length})."
  }
}

output "names" {
  description = "Map of component => full name, e.g. { api = \"acme-checkout-prod-api\" }."
  value       = local.names

  precondition {
    condition     = alltrue([for n in values(local.names) : length(n) <= var.max_length])
    error_message = "At least one generated name exceeds max_length (${var.max_length}): ${join(", ", [for n in values(local.names) : n if length(n) > var.max_length])}."
  }
}

output "tags" {
  description = "Standard tags to use as provider default tags."
  value       = local.tags
}

output "is_production" {
  description = "True when environment is prod. Use it to switch on protections."
  value       = var.environment == "prod"
}
