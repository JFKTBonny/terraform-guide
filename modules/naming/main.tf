# A utility module: no resources, no providers. It turns a few inputs into
# consistent names and tags, so every stack follows the same convention.

locals {
  prefix = join("-", [var.namespace, var.project, var.environment])

  names = { for c in var.components : c => "${local.prefix}-${c}" }

  standard_tags = {
    Namespace   = var.namespace
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "terraform"
  }

  optional_tags = {
    for k, v in {
      Repository = var.repository
      CostCenter = var.cost_center
    } : k => v if v != null
  }

  # Standard tags win over extra_tags, so callers can't accidentally change Environment or Owner.
  tags = merge(var.extra_tags, local.optional_tags, local.standard_tags)
}
