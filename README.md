# Terraform Field Guide

A practical, opinionated and current reference for writing, structuring, testing, securing and operating Terraform in teams. It also works as a starter repo: the modules, stacks, labs and GitHub workflows here are meant to be copied.

**Covers:** Terraform 1.0 → 1.17 (October 2026) and OpenTofu up to 1.13, with every feature tagged by the version that introduced it.

> The labs need **no cloud account**. Labs 01–05 run fully offline with local state. Module tests use mocked providers, so they need no credentials either.

---

## How to use this repo

| If you want to... | Go to |
|---|---|
| Learn Terraform properly, start to finish | [Learning path](docs/00-learning-path.md) → chapters 1–7 → [labs](labs/) (with [solutions](labs/SOLUTIONS.md)) |
| Run containers or Kubernetes objects with Terraform | [Docker and Kubernetes providers](docs/19-docker-and-kubernetes.md), labs 07–08 |
| Try a deployment without an AWS account | [Local AWS with Floci](docs/18-local-aws-with-floci.md) |
| Look something up fast | [A–Z index](docs/20-index.md), [CHEATSHEET.md](CHEATSHEET.md) and the [CLI reference](docs/16-cli-reference.md) |
| Set up a new team repo | [Project structure](docs/03-project-structure.md), [CI/CD](docs/08-cicd-github-actions.md), copy `live/`, `modules/`, `.github/` |
| Review a pull request | [PR checklist](docs/12-patterns-and-anti-patterns.md#pr-review-checklist) |
| Fix something that's broken | [Troubleshooting](docs/11-troubleshooting.md) |
| See what changed recently | [What's new, by version](docs/15-whats-new.md) |

## Contents

### Guides

| # | Chapter | You'll learn |
|---|---|---|
| 0 | [Learning path and skills matrix](docs/00-learning-path.md) | What to learn in which order, how to tell what level you're at, exercises |
| 1 | [Core concepts and mental model](docs/01-core-concepts.md) | How plan really works, state, the graph, unknown values, the provider protocol |
| 2 | [The language in depth](docs/02-language.md) | Types, expressions, meta-arguments, functions, `optional()`, `sensitive`/`ephemeral`/`const` |
| 3 | [Project structure and environments](docs/03-project-structure.md) | Repo layouts, splitting state, environments, naming, cross-stack data |
| 4 | [Module design](docs/04-modules.md) | Interface design, composition, versioning, deprecation, publishing |
| 5 | [State and backends](docs/05-state-and-backends.md) | Backends, locking, isolation, state security, recovery |
| 6 | [Refactoring and importing](docs/06-refactoring-and-import.md) | `moved`, `import`, `removed`, `terraform query`, migration playbooks |
| 7 | [Testing and policy](docs/07-testing-and-policy.md) | Validation, conditions, `check`, `terraform test`, mocks, linting, policy as code |
| 8 | [CI/CD with GitHub Actions](docs/08-cicd-github-actions.md) | PR plans, gated applies, OIDC, monorepos, drift detection |
| 9 | [Security](docs/09-security.md) | Secrets, ephemeral values, least privilege, supply chain, guardrails |
| 10 | [Day-2 operations](docs/10-operations.md) | Upgrades, drift, performance at scale, provider majors, incidents |
| 11 | [Troubleshooting](docs/11-troubleshooting.md) | Error → cause → fix, debugging, state recovery |
| 12 | [Patterns and anti-patterns](docs/12-patterns-and-anti-patterns.md) | Idioms that work, mistakes that hurt, PR review checklist |
| 13 | [Provider notes: AWS, Azure, GCP, Kubernetes, GitHub](docs/13-providers.md) | Auth, multi-region/account, provider-specific gotchas |
| 14 | [OpenTofu](docs/14-opentofu.md) | Differences, exclusive features, migration both ways |
| 15 | [What's new, by version](docs/15-whats-new.md) | Feature timeline 1.0 → 1.17 |
| 16 | [CLI reference](docs/16-cli-reference.md) | Commands, flags, environment variables |
| 17 | [Glossary](docs/17-glossary.md) | Terms in plain language |
| 18 | [Local AWS with Floci](docs/18-local-aws-with-floci.md) | Rehearse real deployments on an emulator: no account, no bill |
| 19 | [Docker and Kubernetes providers](docs/19-docker-and-kubernetes.md) | Docker, Kubernetes and Helm providers: how, use cases, and when (not) to use them |
| 20 | [Index (A–Z)](docs/20-index.md) | Every term, block, command and error, linked to the section that explains it |

### Hands-on

| Path | What it is |
|---|---|
| [`labs/`](labs/) | 8 exercises, no cloud account: expressions, `for_each`, validation and checks, refactoring with `moved`, `terraform test`, sensitive vs ephemeral, Docker, Kubernetes + Helm on kind. Verified [solutions](labs/SOLUTIONS.md) for 01–06 |
| [`modules/naming`](modules/naming) | Pure-logic module (no provider) for consistent names and tags, fully tested |
| [`modules/s3-bucket`](modules/s3-bucket) | Production-grade secure bucket module with validation, conditions and mocked tests |
| [`modules/k8s-app`](modules/k8s-app) | Kubernetes app (Deployment, Service, NetworkPolicy, PDB, optional HPA) passing the *restricted* Pod Security Standard, with mocked tests |
| [`modules/github-oidc-role`](modules/github-oidc-role) | IAM role that GitHub Actions can assume via OIDC, scoped to repo and environment |
| [`live/bootstrap`](live/bootstrap) | One-time stack: state bucket + GitHub OIDC provider + plan/apply roles |
| [`live/dev/storage`](live/dev/storage), [`live/prod/storage`](live/prod/storage) | Real root stacks wired to the modules, one state per environment |
| [`scripts/`](scripts) | `changed-stacks.py` (CI matrix of affected stacks), `configure.py` (replace placeholders with your values), `check-links.py` (every doc link and anchor resolves) |
| [`local/compose.yaml`](local/compose.yaml) + [`scripts/floci.py`](scripts/floci.py) | Run any real stack against [Floci](docs/18-local-aws-with-floci.md), a local AWS emulator (`make floci-apply`) |
| [`.github/workflows`](.github/workflows) | CI (fmt, validate, tests, lint, scan, Floci rehearsal), PR plan, gated apply, nightly drift detection |
| [`Makefile`](Makefile) | `make check` runs every local quality gate; `make help` lists the rest |

## Quick start

```bash
# 1. Tooling (macOS shown; see docs/00-learning-path.md for Linux/Windows)
brew install tfenv tflint terraform-docs pre-commit checkov
tfenv install            # reads .terraform-version
pre-commit install

# 2. Try a lab, no cloud needed
cd labs/01-expressions && terraform init && terraform apply

# 3. Run every local check
make check

# 4. Deploy the real dev stack to a local AWS emulator (needs Docker)
make floci-up && make floci-apply STACK=live/dev/storage
```

## The 12 rules

1. **State is remote, locked, encrypted and versioned.** Never commit `*.tfstate`.
2. **Pin everything.** Terraform (`.terraform-version` + `required_version`), providers (`~>`), modules (tags, never branches).
3. **Commit `.terraform.lock.hcl`** for every root module.
4. **Keep the blast radius small.** One state per environment × layer. A plan should fit in your head.
5. **Use `for_each` with stable keys.** Use `count` only as an on/off switch.
6. **Refactor with `moved`, adopt with `import`, let go with `removed`.** These go in code, reviewed in PRs. Don't do state surgery by hand.
7. **Validate at the edges.** Variable `validation`, preconditions on assumptions, postconditions on guarantees.
8. **Test modules** with `terraform test`. Mock providers make it cheap.
9. **Humans review plans; pipelines apply them.** No laptop applies to prod.
10. **No long-lived credentials anywhere.** OIDC in CI, SSO locally.
11. **Secrets stay out of state** where possible: provider-managed secrets, ephemeral values, write-only arguments.
12. **Read every plan.** `-/+` and `destroy` lines need a reason in the PR description.

## Version baseline

| Tool | Version targeted here | Why |
|---|---|---|
| Terraform | `>= 1.11` (examples), `1.17.x` (`.terraform-version`) | 1.11 gives ephemeral values, write-only args and GA S3 native locking |
| AWS provider | `~> 6.0` | Current major |
| OpenTofu | 1.10+ compatible, see [chapter 14](docs/14-opentofu.md) | |

Versions move. Bump `.terraform-version` and run `make check` and `terraform init -upgrade` in each stack.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Every doc change should keep examples runnable and version tags accurate.
