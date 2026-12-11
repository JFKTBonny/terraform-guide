provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Namespace = var.namespace
      Project   = "platform"
      ManagedBy = "terraform"
      Stack     = "live/bootstrap"
    }
  }
}

locals {
  state_bucket = "${var.namespace}-tfstate-${var.account_id}-${var.region}"
  oidc_provider_arn = (
    var.create_oidc_provider
    ? aws_iam_openid_connect_provider.github[0].arn
    : "arn:aws:iam::${var.account_id}:oidc-provider/token.actions.githubusercontent.com"
  )
}

# ---------------------------------------------------------------------------
# State bucket
# ---------------------------------------------------------------------------

module "state_bucket" {
  source = "../../modules/s3-bucket"

  name = local.state_bucket

  lifecycle_rules = {
    old-state-versions = {
      noncurrent_expiration_days = 90 # keep 90 days of state history
    }
  }
}

# ---------------------------------------------------------------------------
# GitHub Actions OIDC provider (one per account)
# ---------------------------------------------------------------------------

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_oidc_provider ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
  # thumbprint_list is optional in recent AWS provider versions: AWS validates GitHub's
  # certificate through its own trusted CA library.
}

# ---------------------------------------------------------------------------
# Per-environment CI roles
#   plan  role: read app resources + read/lock this environment's state
#   apply role: manage this environment's app resources + read/write its state
# Everything is scoped by environment so dev credentials can't touch prod.
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "plan" {
  for_each = var.environments

  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [module.state_bucket.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${each.key}/*"]
    }
  }

  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = ["${module.state_bucket.arn}/${each.key}/*"]
  }

  statement {
    sid       = "LockState"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${module.state_bucket.arn}/${each.key}/*.tflock"]
  }

  statement {
    sid = "ReadAppBuckets"
    actions = [
      "s3:GetBucket*",
      "s3:GetEncryptionConfiguration",
      "s3:GetLifecycleConfiguration",
      "s3:GetReplicationConfiguration",
      "s3:GetAccelerateConfiguration",
      "s3:GetIntelligentTieringConfiguration",
      "s3:ListBucket",
    ]
    resources = ["arn:aws:s3:::${var.namespace}-*-${each.key}-*"]
  }
}

data "aws_iam_policy_document" "apply" {
  for_each = var.environments

  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [module.state_bucket.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["${each.key}/*"]
    }
  }

  statement {
    sid       = "ReadWriteState"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${module.state_bucket.arn}/${each.key}/*"]
  }

  # The example stacks only manage S3 buckets named <namespace>-<project>-<env>-<component>.
  # Grow this policy deliberately as your stacks manage more services.
  statement {
    sid       = "ManageAppBuckets"
    actions   = ["s3:*"]
    resources = ["arn:aws:s3:::${var.namespace}-*-${each.key}-*"]
  }
}

module "plan_role" {
  source   = "../../modules/github-oidc-role"
  for_each = var.environments

  name               = "gh-${each.key}-plan"
  oidc_provider_arn  = local.oidc_provider_arn
  repository         = var.github_repository
  subjects           = ["pull_request", "ref:refs/heads/main"] # PR plans + scheduled drift checks on main
  inline_policy_json = data.aws_iam_policy_document.plan[each.key].json
}

module "apply_role" {
  source   = "../../modules/github-oidc-role"
  for_each = var.environments

  name               = "gh-${each.key}-apply"
  oidc_provider_arn  = local.oidc_provider_arn
  repository         = var.github_repository
  subjects           = ["environment:${each.key}"]
  inline_policy_json = data.aws_iam_policy_document.apply[each.key].json
}
