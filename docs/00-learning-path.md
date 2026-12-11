# 0. Learning path and skills matrix

This chapter tells you what to learn, in what order, and how to know you've learned it. Each level ends with a practical exercise from this repo.

## Tooling setup

| Tool | Purpose | Install |
|---|---|---|
| Terraform (via `tfenv`, `tfswitch` or `mise`) | The CLI, pinned per repo | `brew install tfenv` / `mise use terraform@1.17` |
| TFLint | Linting, provider-aware rules | `brew install tflint` |
| terraform-docs | Generate module READMEs | `brew install terraform-docs` |
| pre-commit | Run checks before every commit | `pipx install pre-commit` |
| Checkov or Trivy | Security misconfiguration scanning | `pipx install checkov` / `brew install trivy` |
| jq | Work with JSON plans and outputs | `brew install jq` |
| Docker + Floci | Local AWS emulator for rehearsing deployments ([ch. 18](18-local-aws-with-floci.md)) | `make floci-up` |
| kind + kubectl | Local Kubernetes for the Kubernetes/Helm lab ([ch. 19](19-docker-and-kubernetes.md)) | `brew install kind kubectl` |
| Editor support | Autocomplete, go-to-definition, format on save | HashiCorp Terraform extension (VS Code) or `terraform-ls` |

Linux: use `mise` or `tfenv` from git; Windows: `winget install Hashicorp.Terraform` or `mise`. Always let the repo's `.terraform-version` decide the version.

Shell quality of life:

```bash
alias tf='terraform'
complete -C "$(which terraform)" terraform   # tab completion (or: terraform -install-autocomplete)
export TF_PLUGIN_CACHE_DIR="$HOME/.terraform.d/plugin-cache" && mkdir -p "$TF_PLUGIN_CACHE_DIR"
```

## Skills matrix

Use this to place yourself or a team member. You're at a level when you can do **everything** in its row without looking it up.

| Area | Level 1: Practitioner | Level 2: Team contributor | Level 3: Module author | Level 4: Platform owner |
|---|---|---|---|---|
| **Workflow** | init/plan/apply/destroy; read a plan | Saved plans; `-target`/`-replace` and why to avoid them | `terraform test`; plan JSON with jq | Designs PR-driven pipelines, drift detection |
| **Language** | Variables, outputs, locals, references | `for_each`, `for` expressions, `dynamic`, `optional()` | Complex types, validation, conditions, functions fluently | Provider functions, ephemeral values, `const` variables |
| **State** | Knows what state is and why it's sensitive | Remote backend, locking, `state list/show` | `moved`/`import`/`removed` refactors without downtime | State splitting strategy, recovery drills, migrations |
| **Modules** | Calls registry modules | Writes simple local modules | Designs interfaces, versions, deprecates, documents | Runs a module catalog, release process, compatibility policy |
| **Testing** | `fmt`, `validate` | TFLint, security scanners | Unit tests with mocks, integration tests | Policy as code, org-wide guardrails |
| **Security** | Never commits secrets | `sensitive`, secret stores | Least-privilege roles per stack | OIDC everywhere, secrets out of state, supply chain controls |
| **Operations** | Fixes a lock or a failed apply with help | Handles drift, provider minor upgrades | Provider major upgrades, large refactors | Terraform version policy, scale and performance, incident runbooks |

## Level 1: Practitioner (1–2 weeks)

**Read:** chapters [1](01-core-concepts.md) and [2](02-language.md) (first half), [16](16-cli-reference.md).

**Learn to:**

- Explain the difference between configuration, state and real infrastructure.
- Read a plan and say what each symbol means (`+`, `-`, `~`, `-/+`, `<=`).
- Explain why `terraform apply` on a laptop against shared infrastructure is dangerous.
- Use variables, outputs, locals, and reference one resource from another.

**Exercise:** [`labs/01-expressions`](../labs/01-expressions). Then change an input and explain the plan before applying it.

## Level 2: Team contributor (1–2 months)

**Read:** chapters [3](03-project-structure.md), [5](05-state-and-backends.md), [8](08-cicd-github-actions.md), [11](11-troubleshooting.md).

**Learn to:**

- Use `for_each` with maps of objects, and explain why `count` with lists causes churn.
- Work with a remote backend; know what a lock is and when (and when not) to `force-unlock`.
- Open a PR, read the CI plan comment, and justify every replacement.
- Recover from: stale lock, failed apply midway, provider version conflict.

**Exercises:** [`labs/02-for-each`](../labs/02-for-each), [`labs/03-validation`](../labs/03-validation).

## Level 3: Module author (3–6 months)

**Read:** chapters [4](04-modules.md), [6](06-refactoring-and-import.md), [7](07-testing-and-policy.md), [12](12-patterns-and-anti-patterns.md).

**Learn to:**

- Design a module interface: what to expose, what to hardcode, what to default.
- Write `terraform test` files with mocked providers and `expect_failures`.
- Rename resources, move them into modules, convert `count` → `for_each` with **zero** destroys.
- Adopt existing infrastructure with `import` blocks and generated config.
- Version and release a module; deprecate inputs gracefully.

**Exercises:** [`labs/04-refactor-with-moved`](../labs/04-refactor-with-moved), [`labs/05-testing`](../labs/05-testing), `make floci-test` ([ch. 18](18-local-aws-with-floci.md)), then read [`modules/s3-bucket`](../modules/s3-bucket) end to end and add a feature with a test.

## Level 4: Platform owner (ongoing)

**Read:** chapters [9](09-security.md), [10](10-operations.md), [13](13-providers.md), [14](14-opentofu.md), [15](15-whats-new.md), [19](19-docker-and-kubernetes.md).

**Learn to:**

- Design state boundaries for an organization (accounts × environments × layers).
- Build CI/CD with OIDC, separate plan/apply identities, protected environments, drift detection.
- Keep secrets out of state with ephemeral values and write-only arguments.
- Run provider major upgrades across dozens of stacks safely.
- Decide between Terraform, OpenTofu, Terragrunt, HCP Terraform, Stacks for your context.

**Exercise (containers):** [lab 07](../labs/07-docker) and [lab 08](../labs/08-kubernetes), then decide for one of your own services whether Terraform, Helm-via-Terraform or GitOps should own it, using the [recommendation table](19-docker-and-kubernetes.md#recommendation-summary).

**Exercise (free):** `make floci-up && make floci-rehearsal`, then break something on purpose (remove an endpoint from `scripts/floci.py`, add a resource that doesn't converge) and watch which layer catches it.

**Exercise:** fork this repo, deploy [`live/bootstrap`](../live/bootstrap) into a sandbox account, wire the workflows to it, and get a PR from plan comment to gated apply.

## Self-check questions

You should be able to answer these without notes. Answers are in the linked chapters.

1. Why does `for_each` require keys known at plan time? ([ch. 2](02-language.md#for_each-vs-count))
2. What happens to an `aws_db_instance` password marked `sensitive = true`? Is it in state? ([ch. 9](09-security.md#what-sensitive-does-and-doesnt-do))
3. What's the difference between `terraform plan -refresh-only` and `terraform plan -refresh=false`? ([ch. 1](01-core-concepts.md#what-plan-actually-does))
4. You renamed `aws_s3_bucket.this` to `aws_s3_bucket.logs`. What's the safe way to ship it? ([ch. 6](06-refactoring-and-import.md#moved-blocks))
5. Why should a reusable module not contain a `provider` block? ([ch. 4](04-modules.md#providers-in-modules))
6. A `data` source inside a module with `depends_on` shows `(known after apply)` everywhere. Why? ([ch. 12](12-patterns-and-anti-patterns.md#anti-patterns))
7. When would you choose `terraform_remote_state` over a data source lookup, and what's the cost? ([ch. 3](03-project-structure.md#sharing-data-between-stacks))
8. What are the three meanings of `null` for a module input with a default? ([ch. 2](02-language.md#null-nullable-and-defaults))
