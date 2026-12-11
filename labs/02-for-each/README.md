# Lab 02: `for_each` vs `count`, and flattening

**Goal:** *see* why `count` over a list causes churn, and practise the flatten pattern you'll use for memberships, rules and records.

## Part 1: removing an item from the middle

```bash
terraform init
terraform apply -auto-approve
```

Now remove `bob` (the middle element):

```bash
terraform plan -var 'users=["alice","carol"]'
```

### Observe

```
  # terraform_data.user_by_index[1] must be replaced      ← "bob" → "carol": a replacement
  # terraform_data.user_by_index[2] will be destroyed     ← the last index disappears
  # terraform_data.user_by_name["bob"] will be destroyed  ← exactly what you asked for
Plan: 1 to add, 0 to change, 3 to destroy.
```

With `count`, Terraform sees **positions**: index 1 changed value, index 2 vanished. With real resources (IAM users, DNS records, disks), "replace" means delete + recreate, possibly with data loss or downtime. With `for_each`, only `bob` is affected.

## Part 2: flattening

```bash
terraform output memberships
terraform output teams_by_user
```

`local.memberships` turns a nested `team → members` structure into a flat map with **one key per leaf**, which is exactly what `for_each` needs. Keys like `"platform/alice"` are stable and readable in plans.

Try moving `alice` out of `security`:

```bash
terraform plan -var 'teams={platform={members=["alice","bob"],role="maintainer"},data={members=["carol"]},security={members=["carol"]}}'
```

Only `terraform_data.membership["security/alice"]` is destroyed.

## Challenges

Worked, verified answers: [SOLUTIONS.md](../SOLUTIONS.md#lab-02-for_each).

1. Rewrite `memberships` using `flatten` + a `for` expression instead of `merge(...)`. Same keys, same values.
2. Add a validation on `teams` that rejects a member listed twice in the same team.
3. What happens if you use `for_each = toset([for u in var.users : upper(u)])` and someone adds `"Alice"` next to `"alice"`? Why?
4. Convert `user_by_index` to `for_each` **without destroying anything**. (That's [lab 04](../04-refactor-with-moved).)

<details>
<summary>Solution to 1</summary>

```hcl
locals {
  memberships_list = flatten([
    for team, cfg in var.teams : [
      for user in cfg.members : { key = "${team}/${user}", team = team, user = user, role = cfg.role }
    ]
  ])
  memberships = { for m in local.memberships_list : m.key => m }
}
```
</details>
