# Labs

Short, hands-on exercises. **No cloud account needed.** Labs 01–05 use only Terraform's built-in `terraform_data` resource and local state, so they run fully offline. Lab 06 downloads the `random` provider. Labs 07–08 need Docker (and [kind](https://kind.sigs.k8s.io) + kubectl for 08).

| Lab | Topic | Time |
|---|---|---|
| [01-expressions](01-expressions) | Types, `for` expressions, functions, `terraform console` | 20 min |
| [02-for-each](02-for-each) | `for_each` vs `count`, flattening nested data | 25 min |
| [03-validation](03-validation) | Variable validation, pre/postconditions, `check` blocks | 20 min |
| [04-refactor-with-moved](04-refactor-with-moved) | Renaming and `count` → `for_each` with zero destroys | 25 min |
| [05-testing](05-testing) | `terraform test`, assertions, `expect_failures` | 25 min |
| [06-sensitive-vs-ephemeral](06-sensitive-vs-ephemeral) | What lands in state, and what doesn't | 15 min |
| [07-docker](07-docker) | Docker provider: build, run, network, volume, drift | 25 min |
| [08-kubernetes](08-kubernetes) | Kubernetes + Helm providers on kind: namespace policy, app module, chart, HPA ownership | 40 min |

Each lab has a README with steps, things to observe, and challenges. Worked answers for labs 01–06, each checked by running it, are in [SOLUTIONS.md](SOLUTIONS.md). Reset any lab with:

```bash
rm -rf .terraform terraform.tfstate* .terraform.lock.hcl
```

(`make labs-clean` from the repo root resets all of them.)
