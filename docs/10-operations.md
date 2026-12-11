# 10. Day-2 operations

Writing Terraform is day 1. Keeping dozens of stacks healthy, current and fast for years is day 2. That's where most of the effort goes.

## Version policy

Decide this explicitly and write it down:

| Component | Suggested policy |
|---|---|
| Terraform CLI | Pin exact in `.terraform-version`; `required_version = "~> 1.X"` in roots; upgrade minor versions within ~1–2 months of release, after a sandbox run |
| Providers | `~> MAJOR.MINOR` in roots, lock file committed; Dependabot/Renovate PRs weekly; majors as planned projects |
| Internal modules | Semver tags; callers pin exact or `~>` minor; deprecations announced one minor ahead |
| Third-party modules | Pin exact; review diffs before upgrading |

## Upgrading Terraform

Terraform 1.x keeps backwards compatibility for configuration; most upgrades are uneventful. Process:

1. Read the upgrade guide and changelog for every minor you're skipping.
2. Bump `.terraform-version` (and `required_version` if needed) in a branch.
3. Run `make check` (fmt/validate/test) and plan **every** stack: CI does this when `.terraform-version` changes.
4. Expect **no changes** in plans. Any change needs an explanation.
5. Merge; apply goes through normally (state is upgraded on first write; older CLIs then can't read it, so do this after everyone has the new version).

## Upgrading providers

### Minor / patch

Dependabot PR → CI plans → if plans show no changes, merge. If a plan shows changes, read the provider changelog: often a new default or a fixed bug.

### Major (e.g. AWS 5 → 6)

Treat as a project:

1. Read the provider's upgrade guide; grep your code for every removed/renamed argument and resource.
2. Upgrade **one dev stack** first. `terraform init -upgrade`, then `terraform plan`.
3. Fix deprecations until the plan is clean (or only intended changes remain).
4. For state shape changes, many guides recommend `terraform apply -refresh-only` right after the upgrade.
5. Roll out environment by environment; keep module `required_providers` compatible with both majors during the transition (`>= 5.80, < 7.0`) if callers upgrade at different times.

## Drift

Drift = reality differs from state/config. Sources: console changes, other tools, autoscaling, provider default changes, emergency fixes.

### Detect

```bash
terraform plan -detailed-exitcode -lock=false   # exit code 2 = changes (drift or pending code)
terraform plan -refresh-only                   # only drift, no code changes
```

The [`drift.yml`](../.github/workflows/drift.yml) workflow runs nightly and opens an issue per drifted stack.

### Respond

| Drift type | Action |
|---|---|
| Someone changed something by mistake | `terraform apply` to restore the declared state |
| An intentional emergency change | Port it to code, then apply (plan should show no changes) |
| Another system legitimately owns the attribute (autoscaling desired count, tags added by tooling) | `lifecycle { ignore_changes = [...] }` with a comment explaining who owns it |
| The object was deleted outside Terraform | Plan shows a create; decide whether to recreate or `removed` it |

Reduce drift at the source: read-only console access for humans in prod, and an SCP/Policy that blocks writes outside CI roles for Terraform-managed resource types.

## Performance at scale

Plan time is mostly **refresh**: one or more API calls per resource. Levers, from best to last resort:

1. **Smaller states.** The real fix. See [chapter 3](03-project-structure.md#splitting-state).
2. **Fewer data sources** inside hot paths, especially in modules called with `for_each` (each instance repeats the lookup). Look things up once and pass them in.
3. **Parallelism**: `-parallelism=20` or more if the provider's API limits allow. Watch for throttling errors.
4. **Provider plugin cache** (`TF_PLUGIN_CACHE_DIR`) to speed up `init`.
5. **`-minimal-refresh`** *(1.17)*: refresh only resources with proposed changes.
6. **`-refresh=false`**: skips drift detection entirely; acceptable for quick iteration, never for the plan you apply.
7. **`-target`**: for incidents only.

Also: avoid `depends_on` on modules and data sources (it defers reads to apply and makes plans less precise), and avoid huge `for_each` over thousands of tiny resources where a single resource with a list argument exists.

## Incidents

### Apply failed halfway

Terraform records every completed operation in state as it goes. Usually:

1. Read the error. Fix the cause (permissions, quota, invalid value, dependency).
2. Run `plan` again. It shows only what's left.
3. Apply.

If a resource was created but Terraform crashed before recording it (rare), the next apply fails with "already exists". `import` it.

### Something is being destroyed that shouldn't be

Stop. Don't apply. Look for: a renamed resource without `moved`, a changed `for_each` key, a changed attribute that "forces replacement", a module source change. Fix the code until the plan is clean.

### Emergency change needed now

1. Make the change through Terraform if at all possible (a hotfix PR with expedited review).
2. If you must change it by hand: record it, then port it to code within the day and let a plan confirm no changes.

### Lock stuck

See [chapter 5](05-state-and-backends.md#locking). Confirm the holder is dead before `force-unlock`.

## Housekeeping

- Delete applied `moved`/`import`/`removed` blocks from root stacks (keep `moved` in shared modules for a major).
- Remove unused variables and outputs (TFLint `terraform_unused_declarations`).
- Expire noncurrent state versions after N days.
- Re-run `terraform providers lock` for all platforms after provider bumps.
- Review `ignore_changes` usages quarterly. Each one hides drift.
- Archive stacks you've destroyed: delete the state object **after** confirming it's empty (`terraform state list` returns nothing).

## Cost awareness

- Add cost estimation to PRs (e.g. Infracost) for stacks with expensive resources.
- Tag for cost allocation (`Project`, `Environment`, `Owner`, `CostCenter`) via default tags.
- Encode cost guardrails in validation: allowed instance families, max node counts per environment.

## Operational runbook template

For each important stack, keep a short `RUNBOOK.md` next to it:

```markdown
# <stack> runbook
- Owner: <team>, escalation: <channel>
- Backend: s3://<bucket>/<key>
- Apply path: deploy.yml → Environment <env>
- Dangerous resources: <db>, <kms key> (prevent_destroy on)
- Known drift sources: <autoscaling desired_count (ignored)>
- Recovery: state versions in bucket; DB snapshots <schedule>
```
