# 13. Provider notes

Provider-specific knowledge that saves real time. Always check the docs for **your** provider version.

## AWS (`hashicorp/aws`, 6.x)

### Safe provider configuration

```hcl
provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]   # refuses to run against the wrong account. Cheap insurance

  assume_role {
    role_arn     = "arn:aws:iam::${var.account_id}:role/terraform-apply"
    session_name = "terraform"
  }

  default_tags {
    tags = module.naming.tags
  }

  ignore_tags {
    key_prefixes = ["aws:", "kubernetes.io/"]   # tags added by other systems
  }
}
```

- Credential resolution order: provider arguments → environment variables (`AWS_PROFILE`, `AWS_ACCESS_KEY_ID`...) → shared config/SSO → container/instance role. In CI, the OIDC action sets environment variables.
- `allowed_account_ids` (or `forbidden_account_ids`) prevents the classic "applied dev to prod" mistake.

### Multi-region (6.x)

Provider 6.0 added a `region` argument to most resources, so one provider configuration can manage several regions:

```hcl
resource "aws_s3_bucket" "replica" {
  region = "eu-west-1"     # overrides the provider's region for this resource
  bucket = "${local.name}-replica"
}
```

Aliases still work and are still needed for things like a different **account**.

### Multi-account

```hcl
provider "aws" {
  alias  = "network"
  region = var.region
  assume_role { role_arn = "arn:aws:iam::${var.network_account_id}:role/terraform-apply" }
}

resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "this" {
  provider                      = aws.network
  transit_gateway_attachment_id = aws_ec2_transit_gateway_vpc_attachment.this.id
}
```

### Gotchas

- **S3 is split into many resources** (`aws_s3_bucket_versioning`, `_server_side_encryption_configuration`, `_public_access_block`, `_policy`...). Don't use the old inline arguments.
- **IAM policies**: build with `data "aws_iam_policy_document"`, not heredoc JSON (perpetual diffs).
- **Security groups**: use `aws_vpc_security_group_ingress_rule`/`egress_rule` resources, not inline `ingress {}` blocks, and never mix the two styles on one group.
- **`aws_iam_role` with `managed_policy_arns` / inline policies** fights with separate attachment resources. Pick one style.
- **Eventual consistency**: IAM roles can take seconds to be usable. The provider retries most cases; a `time_sleep` is the last resort.
- **CloudFront/ACM**: certificates for CloudFront must be in `us-east-1`.

## Azure (`hashicorp/azurerm`, 4.x)

```hcl
provider "azurerm" {
  features {
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
    key_vault {
      purge_soft_delete_on_destroy = false
    }
  }
  subscription_id                 = var.subscription_id   # required since 4.0
  resource_provider_registrations = "none"                # don't auto-register RPs (least privilege)
  storage_use_azuread             = true                  # data-plane access via Entra ID, not keys
}
```

- In CI: `ARM_USE_OIDC=true`, `ARM_CLIENT_ID`, `ARM_TENANT_ID`, `ARM_SUBSCRIPTION_ID` ([ch. 8](08-cicd-github-actions.md#azure)).
- `azapi` provider fills gaps (preview APIs, new features) by calling ARM directly. Use it for what azurerm doesn't support yet.
- Names are often globally unique (storage accounts: 3–24 lowercase alphanumerics, no hyphens). Generate with a naming module and validate.
- Role assignments are eventually consistent; data-plane operations right after an assignment may fail on first try.

## Google Cloud (`hashicorp/google`)

```hcl
provider "google" {
  project                     = var.project_id
  region                      = var.region
  default_labels              = { environment = var.environment, managed-by = "terraform" }
  impersonate_service_account = "tf-apply@${var.project_id}.iam.gserviceaccount.com"   # locally
}
```

- **IAM resources have three flavours** with very different semantics:
  - `google_project_iam_policy`: **authoritative for the whole project**. Replaces everything; can lock you out.
  - `google_project_iam_binding`: authoritative for **one role**. Removes other members of that role.
  - `google_project_iam_member`: **additive**, one member. The safe default.
- Enable APIs with `google_project_service` and set `disable_on_destroy = false` unless you really mean it.
- Labels: lowercase keys and values, limited characters.
- `google-beta` provider for beta features; you can use both in one config.

## Kubernetes and Helm

> Full chapter with use cases, Helm v3 syntax and recommendations: [chapter 19](19-docker-and-kubernetes.md). The Docker provider is covered there too.

- **Don't configure the Kubernetes/Helm provider from a cluster created in the same stack.** Provider configuration with unknown values (cluster endpoint not known until apply) leads to failed plans and, worse, providers pointing at the wrong place on later changes. Split: one stack creates the cluster, another configures what runs in it.
- Authenticate with short-lived credentials via `exec`:

```hcl
provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name]
  }
}
```

- Consider GitOps (Argo CD, Flux) for in-cluster workloads; use Terraform for the cluster, its add-ons bootstrap, and cloud resources the workloads need.

## GitHub (`integrations/github`)

```hcl
provider "github" {
  owner = "acme"
  app_auth {                      # GitHub App instead of a personal token
    id              = var.github_app_id
    installation_id = var.github_app_installation_id
    pem_file        = var.github_app_pem   # ephemeral/secret, never in tfvars
  }
}
```

Great for managing repositories, branch protection/rulesets, teams and Actions secrets/variables as code. Watch API rate limits on large orgs (lower `-parallelism`).

## Utility providers worth knowing

| Provider | Use |
|---|---|
| `hashicorp/random` | Stable random names/suffixes/passwords (`random_id`, `random_pet`, ephemeral `random_password`) |
| `hashicorp/time` | `time_sleep` (eventual consistency), `time_rotating` (rotation schedules), `time_static` |
| `hashicorp/tls` | Generate keys/certs (they land in state, so use with care) |
| `hashicorp/http` | GET a URL in a data source or `check` block |
| `hashicorp/external` | Run a program in a data source. Last resort; executes during plan |
| `hashicorp/cloudinit` | Build multi-part cloud-init documents |
| built-in `terraform_data` | Triggers, stored values, `replace_triggered_by` targets (replaces `null_resource`) |
