# Contributing

## Ground rules

1. **Examples must run.** Every HCL snippet in `labs/`, `modules/` and `live/` is validated in CI. Doc snippets should be copy-paste correct.
2. **Tag versions.** When a doc mentions a feature introduced after Terraform 1.5, add its version in italics: *(1.10)*.
3. **Explain why, not just what.** A rule without a reason gets ignored the first time it's inconvenient.
4. **Prefer config-driven state changes** (`moved`, `import`, `removed`) in every example.
5. **No real identifiers.** Use `acme`, `123456789012`, `example.com`.

## Local setup

```bash
brew install tfenv tflint terraform-docs pre-commit checkov jq   # or your OS equivalent
tfenv install          # reads .terraform-version
pre-commit install
make check             # fmt-check, links, validate, test, lint, scan
make floci-up && make floci-test && make floci-rehearsal   # local AWS emulator (Docker)
```

## Making changes

| Change | Also do |
|---|---|
| Module code | Add/adjust tests in `tests/` (mocked) and `tests-floci/` (emulator); `make test` and `make floci-test`; `make docs`; `moved` blocks for any internal renames |
| New module | Follow the structure of `modules/s3-bucket` (versions/variables/main/outputs/tests/README/examples) |
| New stack | See [live/README.md](live/README.md#adding-a-stack); run `make lock` and commit `.terraform.lock.hcl` |
| New lab | Must run offline (or say why not); README with steps, observations, challenges; worked answers in [labs/SOLUTIONS.md](labs/SOLUTIONS.md), checked by running them |
| Lab change | Re-run the affected answers in `labs/SOLUTIONS.md` and update any quoted output |
| New doc section | Add its key terms to the [A–Z index](docs/20-index.md); `make links` checks every link and anchor |
| Terraform version bump | Update `.terraform-version`; check [docs/15](docs/15-whats-new.md); CI plans every stack automatically |
| Provider bump | `terraform init -upgrade` per stack, then `make lock`; read the provider changelog |

## Commit and PR conventions

- Conventional commits help release tooling: `feat(s3-bucket): add object lock option`, `fix(docs): ...`, `chore(deps): ...`.
- Breaking module changes: `feat(s3-bucket)!: ...` plus a migration note in the module README.
- Fill in the PR template; CI posts a plan per affected stack.

## Releasing modules

If you split modules into their own repositories or publish them:

- Semantic versioning; tag `s3-bucket/v1.2.3` (monorepo) or `v1.2.3` (one module per repo).
- Breaking changes only in majors; deprecate first with `deprecated` *(1.15)* for at least one minor.
