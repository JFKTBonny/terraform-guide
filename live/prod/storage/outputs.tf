output "log_bucket" {
  description = "Name of the access-log bucket."
  value       = module.log_bucket.id
}

output "bucket_arns" {
  description = "Bucket ARNs by component."
  value       = { for k, m in module.bucket : k => m.arn }
}
