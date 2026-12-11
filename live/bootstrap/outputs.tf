output "state_bucket" {
  description = "Name of the state bucket. Put it in every stack's backend.tf."
  value       = module.state_bucket.id
}

output "plan_role_arns" {
  description = "Set as GitHub repository variables AWS_PLAN_ROLE_ARN_<ENV> (e.g. AWS_PLAN_ROLE_ARN_DEV)."
  value       = { for env, m in module.plan_role : env => m.arn }
}

output "apply_role_arns" {
  description = "Set as GitHub Environment variable AWS_APPLY_ROLE_ARN on the matching Environment."
  value       = { for env, m in module.apply_role : env => m.arn }
}
