# Lab 01: Expressions

**Goal:** get fluent with `for` expressions, `optional()` defaults, CIDR math and `try`, and with using `terraform console` as a scratchpad.

## Steps

```bash
terraform init
terraform apply -auto-approve      # local state, nothing external
terraform output
```

### Observe

1. `services_by_team`: `checkout` has two services. The `...` grouping operator collected them into a list.
2. `worker` has `port = 8080` and `replicas = 2` even though you never set them. Those are the `optional()` defaults.
3. `ports.cache` is `6379`: `try` fell back because `local.maybe_config.cache` doesn't exist.

### Console

```bash
terraform console
```

```hcl
> local.private_subnets
> cidrsubnet("10.20.0.0/16", 4, 15)
> [for s in values(var.services) : s.port]
> { for k, v in var.services : k => v.replicas if v.replicas > 1 }
> merge({ a = 1 }, { a = 2, b = 3 })
> flatten([["a"], ["b", "c"]])
> setproduct(["dev", "prod"], ["eu", "us"])
> type(var.services)
> terraform_data.service["api"].output
```

## Challenges

Worked, verified answers: [SOLUTIONS.md](../SOLUTIONS.md#lab-01-expressions).

1. Add an output `team_replicas` = total replicas **per team** (`{ checkout = 5, discovery = 2, data = 1 }`).
   *Hint:* group first, then `sum` per group.
2. Add a service `admin` with `public = true` via `-var` on the command line. What's the precedence order of `-var` vs defaults? (See [docs/02](../../docs/02-language.md#where-values-come-from-lowest--highest-precedence).)
3. Plan with `-var 'vpc_cidr=10.20.0.0/26'`. Why does `public_subnets` now fail while `private_subnets` still works? Make the subnet sizes adapt to the VPC size.
4. Remove `worker` from the defaults and `plan`. How many resources change, and why only that many?

<details>
<summary>Solution to 1</summary>

```hcl
output "team_replicas" {
  value = {
    for team, names in local.services_by_team :
    team => sum([for n in names : var.services[n].replicas])
  }
}
```
</details>
