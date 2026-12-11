terraform {
  required_version = ">= 1.11"
}

variable "services" {
  description = "Services to run, with optional settings."
  type = map(object({
    port     = optional(number, 8080)
    replicas = optional(number, 2)
    public   = optional(bool, false)
    team     = string
  }))
  default = {
    api      = { team = "checkout", public = true, replicas = 3 }
    worker   = { team = "checkout" }
    search   = { team = "discovery", port = 9200 }
    reporter = { team = "data", replicas = 1 }
  }
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "azs" {
  type    = list(string)
  default = ["eu-south-1a", "eu-south-1b", "eu-south-1c"]
}

locals {
  # 1. Filter a map
  public_services = { for name, s in var.services : name => s if s.public }

  # 2. Transform values
  endpoints = { for name, s in var.services : name => "http://${name}.internal:${s.port}" }

  # 3. Group by an attribute ("..." collects values into lists)
  services_by_team = { for name, s in var.services : s.team => name... }

  # 4. Aggregate
  total_replicas = sum([for s in values(var.services) : s.replicas])

  # 5. CIDR math: one /20 private and one /24 public subnet per AZ
  private_subnets = { for i, az in var.azs : az => cidrsubnet(var.vpc_cidr, 4, i) }
  public_subnets  = { for i, az in var.azs : az => cidrsubnet(var.vpc_cidr, 8, 200 + i) }

  # 6. Safe access to optional nested data
  maybe_config = { database = { port = 5432 } }
  db_port      = try(local.maybe_config.database.port, 3306)
  cache_port   = try(local.maybe_config.cache.port, 6379) # missing → fallback

  # 7. Templates
  summary = <<-EOT
    %{for team, names in local.services_by_team~}
    ${team}: ${join(", ", sort(names))}
    %{endfor~}
  EOT
}

# terraform_data stores a value in state: an offline stand-in for a real resource.
resource "terraform_data" "service" {
  for_each = var.services
  input = {
    name     = each.key
    endpoint = local.endpoints[each.key]
    replicas = each.value.replicas
  }
}

output "public_services" { value = keys(local.public_services) }
output "endpoints" { value = local.endpoints }
output "services_by_team" { value = local.services_by_team }
output "total_replicas" { value = local.total_replicas }
output "private_subnets" { value = local.private_subnets }
output "public_subnets" { value = local.public_subnets }
output "ports" { value = { db = local.db_port, cache = local.cache_port } }
output "summary" { value = local.summary }
