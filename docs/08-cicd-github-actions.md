# 8. CI/CD with GitHub Actions

The goal: **every change to infrastructure goes through a PR, every PR shows its plan, and only the pipeline applies, with no long-lived credentials anywhere.**

The workflows in [`.github/workflows`](../.github/workflows) implement everything in this chapter.

## The flow

```mermaid
flowchart TD
    A[Push to PR branch] --> B[ci.yml: fmt · validate · tflint · checkov · module tests]
    A --> L[ci.yml: Floci rehearsal<br/>apply · re-plan · destroy on local AWS]
    A --> C[ci.yml: detect changed stacks]
    C --> D[plan each changed stack<br/>read-only OIDC role]
    D --> E[Sticky PR comment with plan summary + full plan]
    E --> F{Human review<br/>code + plan}
    F -->|approve + merge| G[deploy.yml on main]
    G --> H[plan again → apply<br/>apply role, GitHub Environment gate]
    I[drift.yml nightly] --> J[plan -detailed-exitcode on every stack]
    J -->|exit 2| K[Open / update a drift issue]
```

## Workflow files in this repo

| File | Trigger | Does |
|---|---|---|
| [`ci.yml`](../.github/workflows/ci.yml) | pull_request | Static checks, module tests, [Floci](18-local-aws-with-floci.md) rehearsal of every stack, plan for each changed stack, PR comment |
| [`deploy.yml`](../.github/workflows/deploy.yml) | push to `main`, manual | Plan + apply each changed stack, gated by GitHub Environments |
| [`drift.yml`](../.github/workflows/drift.yml) | schedule, manual | Plan every stack; open an issue on drift |

Changed-stack detection is a small script ([`scripts/changed-stacks.py`](../scripts/changed-stacks.py)) rather than a third-party action, which keeps the supply chain small.

## Authentication: OIDC, never static keys

GitHub issues a short-lived OIDC token per job; the cloud exchanges it for short-lived credentials. Nothing to rotate, nothing to leak.

### AWS

The trust policy decides **which repo, branch or environment** may assume the role. Use **two roles per environment**:

| Role | Assumable from | Permissions |
|---|---|---|
| `gh-<env>-plan` | Pull requests of this repo, and `main` (for drift checks) | Read-only on the services the stacks manage + read/lock state |
| `gh-<env>-apply` | Only the `<env>` GitHub Environment | What the stacks need to change + read/write state |

```json
{
  "Effect": "Allow",
  "Principal": { "Federated": "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "token.actions.githubusercontent.com:aud": "sts.amazonaws.com",
      "token.actions.githubusercontent.com:sub": "repo:acme/infra:environment:prod"
    }
  }
}
```

Common `sub` claim formats:

| Context | `sub` |
|---|---|
| Job with `environment: prod` | `repo:acme/infra:environment:prod` |
| Pull request | `repo:acme/infra:pull_request` |
| Push to a branch | `repo:acme/infra:ref:refs/heads/main` |

[`modules/github-oidc-role`](../modules/github-oidc-role) builds these roles; [`live/bootstrap`](../live/bootstrap) uses it.

> **Never** use `StringLike` with `repo:acme/*` or a bare `*`. Anyone who can run a workflow in a matching repo gets your role.

In the workflow:

```yaml
permissions:
  id-token: write    # required to request the OIDC token
  contents: read

steps:
  - uses: aws-actions/configure-aws-credentials@v4
    with:
      role-to-assume: ${{ vars.AWS_PLAN_ROLE_ARN }}
      aws-region: eu-south-1
```

### Azure

Create a federated credential on an app registration / user-assigned managed identity with subject `repo:acme/infra:environment:prod`; then:

```yaml
- uses: azure/login@v2
  with:
    client-id: ${{ vars.AZURE_CLIENT_ID }}
    tenant-id: ${{ vars.AZURE_TENANT_ID }}
    subscription-id: ${{ vars.AZURE_SUBSCRIPTION_ID }}
env:
  ARM_USE_OIDC: "true"
  ARM_CLIENT_ID: ${{ vars.AZURE_CLIENT_ID }}
  ARM_TENANT_ID: ${{ vars.AZURE_TENANT_ID }}
  ARM_SUBSCRIPTION_ID: ${{ vars.AZURE_SUBSCRIPTION_ID }}
```

### Google Cloud

Workload Identity Federation pool + provider with an attribute condition on `assertion.repository` and `assertion.environment`:

```yaml
- uses: google-github-actions/auth@v2
  with:
    workload_identity_provider: projects/123/locations/global/workloadIdentityPools/github/providers/github
    service_account: tf-prod-apply@acme-prod.iam.gserviceaccount.com
```

## Gating applies with GitHub Environments

In **Settings → Environments**, create `dev` and `prod`:

- `prod`: **required reviewers** (platform team), **deployment branches** limited to `main`, optional wait timer.
- Store role ARNs as **environment variables** (`vars.AWS_APPLY_ROLE_ARN`) so each environment resolves its own.

Combine with **branch protection** on `main`: required status checks (`ci / static`, `ci / plan`), required reviews, CODEOWNERS for `live/prod/**`.

## Plan → apply: which plan gets applied?

| Approach | How | Pros | Cons |
|---|---|---|---|
| **Re-plan on merge** (this repo) | `deploy.yml` plans and applies on `main` | Simple; applies what's actually on `main` | The applied plan isn't byte-identical to the reviewed one; reviewers see it in the Environment approval |
| **Apply the PR's saved plan** | Upload `tfplan` as an artifact in PR; download and apply after merge | Exactly what was reviewed | Plan goes stale if `main` or reality moved; plan files contain secrets, so handle artifacts carefully |
| **Apply before merge** (Atlantis-style) | Comment `apply` on the PR; merge after success | `main` always reflects applied state | Needs locking per stack across PRs; more tooling |

Whatever you choose: **always `apply` a saved plan file** inside the job (`plan -out=tfplan` then `apply tfplan`), so nothing changes between the plan you log and what runs.

For `prod`, this repo's `deploy.yml` plans, then waits for Environment approval, then applies **that** plan (passed as an artifact between jobs in the same run). Reviewers approve the actual plan.

## Monorepos: plan only what changed

`scripts/changed-stacks.py` lists stack directories (`live/**` containing a `backend.tf`, except `bootstrap`) affected by a diff, including stacks that use a **changed local module**, directly or transitively. The CI workflow turns that into a matrix:

```yaml
jobs:
  detect:
    outputs:
      stacks: ${{ steps.changed.outputs.stacks }}
    steps:
      - uses: actions/checkout@v4
        with: { fetch-depth: 0 }
      - id: changed
        run: echo "stacks=$(python3 scripts/changed-stacks.py origin/${{ github.base_ref }})" >> "$GITHUB_OUTPUT"

  plan:
    needs: detect
    if: needs.detect.outputs.stacks != '[]'
    strategy:
      fail-fast: false
      matrix:
        stack: ${{ fromJSON(needs.detect.outputs.stacks) }}
```

## Posting plans to PRs

Good PR plan comments are:

- **Sticky**: one comment per stack, updated on each push (not a new comment every time).
- **Summarized first**: `Plan: 2 to add, 1 to change, 0 to destroy`, with destroys and replacements called out.
- **Collapsible**: full plan in `<details>`.
- **Truncated safely**: GitHub comments max out around 65k characters; link to the job log for the rest.

`ci.yml` does all four with `actions/github-script`.

## Speed

```yaml
env:
  TF_PLUGIN_CACHE_DIR: ${{ github.workspace }}/.terraform.d/plugin-cache
steps:
  - run: mkdir -p "$TF_PLUGIN_CACHE_DIR"
  - uses: actions/cache@v4
    with:
      path: ${{ env.TF_PLUGIN_CACHE_DIR }}
      key: tf-plugins-${{ runner.os }}-${{ hashFiles('**/.terraform.lock.hcl') }}
```

Plus: `-lock-timeout=5m`, `-parallelism=20` for big stacks, `-minimal-refresh` *(1.17)* for very large states, and the matrix so stacks plan in parallel.

## Lock file across platforms

Developers on macOS ARM and CI on Linux need checksums for both, or `init` will fail in CI with "locked provider does not match":

```bash
terraform providers lock \
  -platform=linux_amd64 -platform=linux_arm64 \
  -platform=darwin_arm64 -platform=darwin_amd64 \
  -platform=windows_amd64
```

Run this whenever you change provider versions (the Makefile target `make lock` does it for every stack).

## Hardening GitHub Actions

Your Terraform pipeline can change production. Treat it like production.

- **Pin third-party actions to a full commit SHA** (`uses: owner/action@<40-char-sha> # v4.2.2`). Tags can be moved; in March 2025 the widely used `tj-actions/changed-files` action was compromised through exactly this. Dependabot (`package-ecosystem: github-actions`) keeps SHA pins updated.
- Minimal `permissions:` at workflow level; grant `id-token: write` / `pull-requests: write` only to jobs that need them.
- Don't run plans with **write** credentials on PRs from forks. `pull_request` (not `pull_request_target`) gives forks no secrets and no OIDC token. Keep it that way.
- Remember **plans execute code**: data sources, `external` data, provider config. Plan roles should be read-only, because a malicious PR can do anything its plan role can do.
- `concurrency:` per stack so two applies never race; `cancel-in-progress: false` for applies.
- Don't print secrets: `TF_LOG` off in CI, plan comments only contain what `terraform show` prints (sensitive values are redacted, but outputs of `nonsensitive()` are not).

## Useful CI environment

```bash
TF_IN_AUTOMATION=true        # shorter output, no "run terraform apply" hints
TF_INPUT=false               # never prompt
TF_CLI_ARGS_plan="-lock-timeout=5m"
TF_CLI_ARGS_apply="-lock-timeout=5m"
```

`terraform plan -detailed-exitcode` returns **0** (no changes), **1** (error), **2** (changes present). Drift detection and "plan has changes" labels use this.

## Alternatives to DIY

If you'd rather not maintain workflows: HCP Terraform (VCS-driven runs), Atlantis (self-hosted PR automation), Spacelift, env0, Scalr, Terramate. The concepts in this chapter (OIDC, separate plan/apply identities, gated applies, drift detection) still apply.
