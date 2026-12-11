# live/bootstrap

The one stack that can't be fully automated, because it creates what automation needs:

- the **state bucket** (via [`modules/s3-bucket`](../../modules/s3-bucket): versioned, encrypted, TLS-only, 90 days of state history)
- the **GitHub OIDC provider** for the account
- a **plan role** and an **apply role** per environment (via [`modules/github-oidc-role`](../../modules/github-oidc-role)), each scoped to that environment's state prefix and resources

## Run it once

```bash
cd live/bootstrap
cp terraform.tfvars.example terraform.tfvars   # fill in account, repo
# authenticate as an admin, e.g. aws sso login / aws login
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Then move its own state into the bucket it just created. Follow the steps in [`backend.tf`](backend.tf).

## Wire GitHub

**Repository variables** (Settings → Secrets and variables → Actions → Variables):

| Variable | Value |
|---|---|
| `AWS_REGION` | e.g. `eu-south-1` |
| `AWS_PLAN_ROLE_ARN_DEV` | `plan_role_arns["dev"]` |
| `AWS_PLAN_ROLE_ARN_PROD` | `plan_role_arns["prod"]` |

**Environments** (Settings → Environments), each with an environment variable:

| Environment | Variable | Value | Protection |
|---|---|---|---|
| `dev` | `AWS_APPLY_ROLE_ARN` | `apply_role_arns["dev"]` | deployment branches: `main` |
| `prod` | `AWS_APPLY_ROLE_ARN` | `apply_role_arns["prod"]` | **required reviewers**, deployment branches: `main` |

How the trust works:

- **Plan roles** trust `pull_request` (PR plans) and `ref:refs/heads/main` (scheduled drift checks). They are read-only, because PR code runs during plan.
- **Apply roles** trust only `environment:<env>`. Because the Environment only allows the `main` branch (and prod needs a reviewer), a PR branch can't get apply credentials even if someone edits the workflow.

## Changing it later

Changes here are rare and high impact (they change who can do what). Apply them manually with admin credentials after review, not from CI.
