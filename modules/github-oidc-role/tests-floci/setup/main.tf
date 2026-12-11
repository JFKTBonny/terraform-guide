# Test fixture: the account-level GitHub OIDC provider the role trusts.
terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0"
    }
  }
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

output "oidc_provider_arn" {
  description = "ARN of the emulated OIDC provider."
  value       = aws_iam_openid_connect_provider.github.arn
}
