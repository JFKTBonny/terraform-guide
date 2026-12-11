terraform {
  backend "s3" {
    # bucket: output.state_bucket from live/bootstrap
    # key:    <environment>/<stack>/terraform.tfstate, mirroring this directory's path
    bucket       = "acme-tfstate-123456789012-eu-south-1"
    key          = "prod/storage/terraform.tfstate"
    region       = "eu-south-1"
    encrypt      = true
    use_lockfile = true
  }
}
