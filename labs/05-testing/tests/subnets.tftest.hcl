# Run: terraform init && terraform test

variables {
  vpc_cidr = "10.0.0.0/16"
  azs      = ["eu-south-1a", "eu-south-1b", "eu-south-1c"]
}

run "private_subnets_are_planned_per_az" {
  command = plan

  assert {
    condition     = output.private_subnets["eu-south-1a"] == "10.0.0.0/19"
    error_message = "First private subnet should be 10.0.0.0/19, got ${output.private_subnets["eu-south-1a"]}."
  }

  assert {
    condition     = length(output.private_subnets) == 3
    error_message = "Expected one private subnet per AZ."
  }
}

run "public_subnets_are_optional" {
  command = plan

  variables {
    create_public_subnets = false
  }

  assert {
    condition     = length(output.public_subnets) == 0
    error_message = "No public subnets expected when disabled."
  }

  assert {
    condition     = length(terraform_data.subnet) == 3
    error_message = "Only the private subnets should be created."
  }
}

run "subnets_do_not_overlap_with_four_azs" {
  command = plan

  variables {
    azs = ["eu-south-1a", "eu-south-1b", "eu-south-1c", "eu-south-1d"]
  }

  # Public subnets are smaller than private ones, so a public subnet overlaps a private one
  # exactly when its address, masked to the private prefix length, equals the private network.
  assert {
    condition = alltrue(flatten([
      for pub in values(output.public_subnets) : [
        for priv in values(output.private_subnets) :
        cidrsubnet("${split("/", pub)[0]}/${split("/", priv)[1]}", 0, 0) != priv
      ]
    ]))
    error_message = "Public and private subnets overlap: ${jsonencode(output.public_subnets)} vs ${jsonencode(output.private_subnets)}."
  }
}

run "apply_creates_everything" {
  # terraform_data has no provider, so apply is safe and instant.
  command = apply

  assert {
    condition     = output.subnet_count == 6
    error_message = "Expected 3 private + 3 public subnets."
  }
}

run "rejects_small_vpc" {
  command = plan

  variables {
    vpc_cidr = "10.0.0.0/24"
  }

  expect_failures = [var.vpc_cidr]
}

run "rejects_duplicate_azs" {
  command = plan

  variables {
    azs = ["eu-south-1a", "eu-south-1a"]
  }

  expect_failures = [var.azs]
}
