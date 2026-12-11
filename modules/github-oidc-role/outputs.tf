output "arn" {
  description = "Role ARN. Store it as a GitHub variable (e.g. AWS_APPLY_ROLE_ARN) on the matching Environment."
  value       = aws_iam_role.this.arn
}

output "name" {
  description = "Role name."
  value       = aws_iam_role.this.name
}

output "allowed_subjects" {
  description = "Full OIDC subjects allowed to assume this role."
  value       = [for s in var.subjects : "repo:${var.repository}:${s}"]
}
