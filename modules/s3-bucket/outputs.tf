output "id" {
  description = "Bucket name."
  value       = aws_s3_bucket.this.id
}

output "arn" {
  description = "Bucket ARN."
  value       = aws_s3_bucket.this.arn
}

output "regional_domain_name" {
  description = "Regional domain name, e.g. for CloudFront origins."
  value       = aws_s3_bucket.this.bucket_regional_domain_name
}

output "encryption" {
  description = "Encryption in use: 'AES256' or 'aws:kms'."
  value       = var.kms_key_arn == null ? "AES256" : "aws:kms"
}
