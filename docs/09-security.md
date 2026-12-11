# 9. Security

Terraform holds the keys to your infrastructure: its credentials can create and destroy anything, and its state contains your secrets. Security here is about **four things**: secrets, identities, the supply chain, and guardrails.

## Secrets

### What `sensitive` does and doesn't do

```hcl
variable "db_password" {
  type      = string
  sensitive = true
}
```

- ✅ Redacts the value in `plan`/`apply` output and forces outputs derived from it to be `sensitive`.
- ❌ Does **not** encrypt it. If it reaches a resource argument, it's stored **in plain text in state** (and in saved plan files).

So `sensitive` protects against shoulder-surfing and CI logs. It doesn't protect against anyone who can read state.

### Strategy 1: let the cloud own the secret (best)

Many services can generate and store credentials themselves; Terraform never sees them.

```hcl
resource "aws_db_instance" "main" {
  # ...
  manage_master_user_password = true    # RDS creates it in Secrets Manager and rotates it
}

resource "azurerm_mssql_server" "main" {
  # ...
  azuread_administrator {
    azuread_authentication_only = true   # no SQL password at all
    login_username              = "sql-admins"
    object_id                   = var.sql_admin_group_id
  }
}
```

Prefer **identity-based access** (IAM roles, managed identities, workload identity) over passwords wherever the service allows.

### Strategy 2: ephemeral values + write-only arguments (1.10 / 1.11)

**Ephemeral** values exist only during a run and are never written to state or plan files. **Write-only** arguments accept such values on resources without persisting them.

```hcl
# Generate a password that never touches state
ephemeral "random_password" "db" {
  length  = 32
  special = true
}

# Store it in Secrets Manager using a write-only argument
resource "aws_secretsmanager_secret" "db" {
  name = "${local.name}/db-master"
}

resource "aws_secretsmanager_secret_version" "db" {
  secret_id                = aws_secretsmanager_secret.db.id
  secret_string_wo         = ephemeral.random_password.db.result
  secret_string_wo_version = 1          # bump to rotate: write-only args can't be diffed
}

# Feed the same value to the database, write-only too
resource "aws_db_instance" "main" {
  # ...
  password_wo         = ephemeral.random_password.db.result
  password_wo_version = 1
}
```

Read an existing secret ephemerally, e.g. to configure a provider:

```hcl
ephemeral "aws_secretsmanager_secret_version" "github_token" {
  secret_id = "ci/github-token"
}

provider "github" {
  owner = "acme"
  token = ephemeral.aws_secretsmanager_secret_version.github_token.secret_string
}
```

Rules to remember:

- Ephemeral values can flow only into: provider blocks, write-only arguments (`*_wo`), ephemeral variables/outputs, locals, and provisioner/connection blocks.
- Write-only arguments are never compared, so Terraform can't detect changes. That's what the `*_wo_version` companion argument is for: bump it to push a new value.
- Support for `ephemeral` resources and `_wo` arguments depends on provider versions. Check the docs per resource.
- `ephemeralasnull(value)` turns an ephemeral value into null for places that must stay non-ephemeral (e.g. "is it set?" logic).

### Strategy 3: read secrets with data sources (acceptable)

`data "aws_secretsmanager_secret_version"` works, but the value **lands in state**. Fine for non-critical values when the state is well-protected; prefer `ephemeral` for anything important.

### Never

- Secrets in `.tf` files, in committed `.tfvars`, or in `default` values.
- `TF_VAR_password` set in CI from a long-lived secret when an identity-based alternative exists.
- `nonsensitive()` on real secrets "to debug".
- Plan files (`tfplan`) uploaded as public or long-retention artifacts. They contain everything.

## Identities and least privilege

### Humans

- SSO (AWS IAM Identity Center, Entra ID, Google Workspace) → short-lived credentials. **`aws login`** (AWS CLI 2.32+) works with the S3 backend from Terraform 1.15.
- Humans get **read-only** on prod by default; **break-glass** write access is audited and time-boxed.
- No human applies to prod from a laptop in normal operation.

### CI

- OIDC only ([chapter 8](08-cicd-github-actions.md#authentication-oidc-never-static-keys)).
- **Plan role**: read-only + state read/lock. PRs can run arbitrary code during plan (data sources, providers), so this role must be safe in an attacker's hands.
- **Apply role**: write permissions scoped to what the stacks manage, assumable only from a protected Environment.
- One pair of roles **per environment** (and per stack for high-value stacks).
- Add a **permissions boundary** on roles Terraform creates, so the apply role can't escalate by creating an admin role.

### Scoping state access (AWS example)

```json
{
  "Effect": "Allow",
  "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
  "Resource": [
    "arn:aws:s3:::acme-tfstate-123456789012-eu-south-1/dev/*"
  ]
}
```

The dev role literally can't read prod state.

## Supply chain

| Risk | Control |
|---|---|
| Malicious or compromised provider release | Pin versions with `~>`; commit `.terraform.lock.hcl` (checksums); review lock-file diffs in PRs; prefer official/partner providers |
| Module changes under you | Pin modules to tags or commit SHAs; never branches; vendor or mirror critical third-party modules |
| Compromised GitHub Action | Pin actions to commit SHAs; minimal `permissions`; Dependabot for updates |
| Provider downloads in air-gapped/regulated environments | Provider network mirror or filesystem mirror (`provider_installation` in CLI config); `terraform providers mirror` |
| Untrusted code in PRs (forks) | `pull_request` trigger only; no write credentials during plan |

```hcl
# ~/.terraformrc or TF_CLI_CONFIG_FILE: force installs through an internal mirror
provider_installation {
  network_mirror {
    url = "https://terraform-mirror.acme.internal/providers/"
  }
}
```

## Misconfiguration scanning

Scanners catch the classics before review: public buckets, `0.0.0.0/0` on SSH, unencrypted volumes, wildcard IAM, disabled logging.

```bash
checkov -d . --framework terraform
trivy config .
```

Run them in pre-commit and CI; fail on HIGH/CRITICAL; suppress inline with a reason ([chapter 7](07-testing-and-policy.md#security-scanning)).

## Guardrails: layers of "this can't happen"

| Layer | Example | Stops |
|---|---|---|
| Module defaults | Encryption on, public access off | Accidental insecure config |
| Variable validation | `environment` in allowed list | Typos and nonsense |
| `prevent_destroy` + provider deletion protection | `deletion_protection = true` on databases | Accidental destroy via Terraform |
| Policy on plan | "No deletes of data stores without label `allow-destroy`" | Risky changes slipping through review |
| Review gates | CODEOWNERS + Environment reviewers for prod | Unreviewed prod changes |
| Cloud org policies | AWS SCPs, Azure Policy, GCP Org Policy | Everything above failing (or console clicks) |
| Backups | Snapshots, versioning, PITR, outside Terraform's control | The worst case |

## Security review checklist

- [ ] No secrets in code, tfvars, or committed files (`detect-private-key`, `gitleaks` in pre-commit)
- [ ] Secrets created by the cloud, or handled ephemerally / write-only where supported
- [ ] State encrypted, versioned, access scoped per environment
- [ ] CI uses OIDC; plan and apply roles separated; trust policies pinned to repo + environment
- [ ] Providers, modules and actions pinned; lock file committed and reviewed
- [ ] Scanners in CI with inline, justified suppressions only
- [ ] Data stores have `prevent_destroy` and provider-level deletion protection
- [ ] Org-level guardrails exist independently of Terraform
