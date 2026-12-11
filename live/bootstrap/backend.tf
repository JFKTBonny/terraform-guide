# Bootstrap starts with LOCAL state, because the bucket it creates doesn't exist yet.
#
# After the first successful apply:
#   1. Uncomment the block below (bucket name = output.state_bucket).
#   2. terraform init -migrate-state
#   3. terraform plan   -> must show "No changes."
#   4. Delete the local terraform.tfstate* files (never commit them).
#
# terraform {
#   backend "s3" {
#     bucket       = "acme-tfstate-123456789012-eu-south-1"
#     key          = "bootstrap/terraform.tfstate"
#     region       = "eu-south-1"
#     encrypt      = true
#     use_lockfile = true
#   }
# }
