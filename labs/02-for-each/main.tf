terraform {
  required_version = ">= 1.11"
}

variable "users" {
  description = "Users to create. Order matters for count, not for for_each."
  type        = list(string)
  default     = ["alice", "bob", "carol"]
}

variable "teams" {
  description = "Teams with members and a role."
  type = map(object({
    members = list(string)
    role    = optional(string, "member")
  }))
  default = {
    platform = { members = ["alice", "bob"], role = "maintainer" }
    data     = { members = ["carol"] }
    security = { members = ["alice", "carol"] }
  }
}

# --- Part 1: count vs for_each -----------------------------------------------

# Anti-pattern: instances are identified by position.
# triggers_replace makes terraform_data behave like most real resources, where changing
# the identifying name forces a replacement (think: an IAM user's name).
resource "terraform_data" "user_by_index" {
  count            = length(var.users)
  triggers_replace = var.users[count.index]
}

# Pattern: instances are identified by name.
resource "terraform_data" "user_by_name" {
  for_each         = toset(var.users)
  triggers_replace = each.key
}

# --- Part 2: flattening nested data ------------------------------------------

locals {
  # { "platform/alice" = { team = "platform", user = "alice", role = "maintainer" }, ... }
  memberships = merge([
    for team, cfg in var.teams : {
      for user in cfg.members : "${team}/${user}" => {
        team = team
        user = user
        role = cfg.role
      }
    }
  ]...)

  # The inverse view: user => list of teams
  teams_by_user = {
    for m in values(local.memberships) : m.user => m.team...
  }
}

resource "terraform_data" "membership" {
  for_each = local.memberships
  input    = each.value
}

output "memberships" {
  value = keys(local.memberships)
}

output "teams_by_user" {
  value = local.teams_by_user
}
