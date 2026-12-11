# 5. State and backends

State is the most valuable and most dangerous file in your Terraform setup. Lose it and Terraform forgets what it manages. Leak it and you leak every secret your infrastructure touches.

## Requirements for any team backend

| Requirement | Why |
|---|---|
| **Remote and shared** | Everyone and CI see the same state |
| **Locking** | Two concurrent applies corrupt state or infrastructure |
| **Encryption at rest** | State contains secrets |
| **Versioning / point-in-time recovery** | Your undo button after a bad write |
| **Tight access control** | Read access to state = read access to its secrets |
| **Isolation per environment** | Dev credentials must not be able to read or write prod state |

## Backends

### AWS S3 (with native locking)

```hcl
terraform {
  backend "s3" {
    bucket       = "acme-tfstate-123456789012-eu-south-1"
    key          = "prod/network/terraform.tfstate"
    region       = "eu-south-1"
    encrypt      = true
    kms_key_id   = "arn:aws:kms:eu-south-1:123456789012:alias/tfstate"   # optional: SSE-KMS
    use_lockfile = true    # S3 conditional writes as the lock (GA in 1.11); no DynamoDB needed
  }
}
```

- `use_lockfile` writes a `.tflock` object next to the state. The identity needs `s3:GetObject`, `s3:PutObject`, `s3:DeleteObject` on `<key>.tflock`.
- `dynamodb_table` is **deprecated**. When migrating, you can set both for one transition period, then remove `dynamodb_table`.
- Bucket settings: versioning **on**, Block Public Access **on**, default encryption, a bucket policy that denies non-TLS access, lifecycle rule to expire old noncurrent versions (e.g. after 90 days), optionally Object Lock.
- Put state in a dedicated account if you can (or at least a dedicated bucket per environment).
- **1.15+**: the S3 backend can authenticate with `aws login` console credentials locally, so no long-term access keys are needed on laptops.

### Azure Storage

```hcl
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-tfstate-prod"
    storage_account_name = "acmetfstateprod"
    container_name       = "tfstate"
    key                  = "network.tfstate"
    use_azuread_auth     = true     # Entra ID auth instead of storage keys
    use_oidc             = true     # in CI with federated credentials
  }
}
```

Locking uses blob leases (built in). Enable blob versioning and soft delete on the storage account; disable shared key access if your tooling allows.

### Google Cloud Storage

```hcl
terraform {
  backend "gcs" {
    bucket = "acme-tfstate-prod"
    prefix = "network"
  }
}
```

Locking is built in. Enable object versioning; use uniform bucket-level access; consider a CMEK (`kms_encryption_key`).

### HCP Terraform / Terraform Enterprise

```hcl
terraform {
  cloud {
    organization = "acme"
    workspaces {
      project = "checkout"
      tags    = { env = "prod", layer = "network" }
    }
  }
}
```

State, locking, encryption, versioning and RBAC are managed for you. Runs can execute remotely.

### Others

`kubernetes` (secret per state), `consul`, `pg` (PostgreSQL), `oci` *(1.12)*, `http` (GitLab-managed state uses this), `local` (only for labs and bootstrap).

## Partial configuration

Keep the backend block generic and supply environment-specific values at `init`:

```hcl
# backend.tf
terraform {
  backend "s3" {}
}
```

```hcl
# backend/prod.s3.tfbackend
bucket       = "acme-tfstate-123456789012-eu-south-1"
key          = "prod/network/terraform.tfstate"
region       = "eu-south-1"
encrypt      = true
use_lockfile = true
```

```bash
terraform init -backend-config=backend/prod.s3.tfbackend
```

Backend blocks can't use normal variables (they're resolved before anything else). Use partial configuration, `-backend-config=key=value`, or a wrapper.

## Key naming

A predictable key scheme makes IAM policies and audits simple:

```
<environment>/<layer-or-stack>/terraform.tfstate
prod/network/terraform.tfstate
prod/app-checkout/terraform.tfstate
```

Then an IAM policy can say "the dev CI role can only touch `dev/*`".

## Locking

- Every state-writing command takes the lock (`plan` too, by default, because it might refresh state).
- `-lock-timeout=5m` makes CI wait for a lock instead of failing immediately.
- A lock left behind by a crashed run shows the lock ID, who and when:

```
Error: Error acquiring the state lock
Lock Info:
  ID:        6f0c3b8e-...
  Path:      acme-tfstate/prod/network/terraform.tfstate
  Operation: OperationTypeApply
  Who:       runner@gh-actions-12345
  Created:   2026-12-11 10:42:01 UTC
```

**Before `terraform force-unlock <ID>`:** confirm the run is really dead (CI job cancelled? laptop closed?). Unlocking under a live apply is how states get corrupted.

## Reading state safely

```bash
terraform state list                              # all addresses
terraform state list 'module.network'             # filter
terraform state show 'aws_subnet.private["a"]'    # one resource
terraform state show -json ADDR | jq              # 1.16: machine-readable
terraform show -json | jq '.values.root_module'   # everything, as JSON
terraform output -json
```

## Modifying state

Prefer **config-driven** operations ([chapter 6](06-refactoring-and-import.md)) over CLI state commands: they're reviewed, repeatable, and run in CI.

| Goal | Config-driven (preferred) | CLI (emergencies) |
|---|---|---|
| Rename / move an address | `moved` block | `terraform state mv` |
| Adopt an existing object | `import` block | `terraform import` |
| Stop managing without destroying | `removed { lifecycle { destroy = false } }` | `terraform state rm` |
| Force recreation | `terraform apply -replace=ADDR` | (`taint`, deprecated) |
| Change provider source | n/a | `terraform state replace-provider` |

Before **any** CLI state operation:

```bash
terraform state pull > "backup-$(date +%Y%m%d-%H%M%S).tfstate"
```

## Migrating state between backends

```bash
# 1. Change the backend block (or backend config file)
# 2. Re-init with migration
terraform init -migrate-state
# 3. Verify
terraform plan   # must show: No changes.
```

`-reconfigure` is different: it **ignores** the existing backend and starts fresh. Use it when switching between environments in Option B layouts, never when you intend to move state.

## Disaster recovery

| Scenario | Recovery |
|---|---|
| Bad apply wrote unwanted state | Restore previous object version from the bucket, then `plan` to see reality vs state |
| State file deleted | Restore from versioning. If impossible, re-`import` everything (painful; this is why versioning is non-negotiable) |
| State and reality disagree after a partial apply | Usually just re-run `plan`/`apply`. Terraform records what succeeded |
| Two stacks manage the same object | Pick an owner; `removed` (destroy = false) in the other |
| Corrupted JSON | Restore a version; never hand-edit unless restoring isn't possible |

Practice a restore once in a sandbox. The first time shouldn't be during an incident.

## State security checklist

- [ ] Encryption at rest (SSE-KMS / CMEK where available)
- [ ] Versioning + noncurrent version expiration
- [ ] Public access blocked; TLS-only policy
- [ ] Separate bucket/container/account per environment, or at least IAM by key prefix
- [ ] Only CI apply roles can write; plan roles read + lock only; humans get break-glass
- [ ] Access logging / CloudTrail data events on the state bucket
- [ ] Secrets minimized in state ([chapter 9](09-security.md))
- [ ] OpenTofu users: consider native state encryption ([chapter 14](14-opentofu.md))
