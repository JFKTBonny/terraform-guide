# k8s-app

A stateless HTTP application on Kubernetes with production defaults: one module call gives you a Deployment, Service, ServiceAccount, NetworkPolicy, and (when relevant) a PodDisruptionBudget and HorizontalPodAutoscaler.

## What you get without asking

| Concern | Default |
|---|---|
| Pod security | non-root (numeric UID), read-only root FS, no privilege escalation, all capabilities dropped, `RuntimeDefault` seccomp. Passes the **restricted** Pod Security Standard |
| API access | Dedicated ServiceAccount, token **not** auto-mounted |
| Images | Must be pinned to a tag or digest. `:latest` and untagged images are rejected |
| Health | Liveness (`/healthz`) and readiness (`/readyz`) probes on the named `http` port |
| Resources | CPU/memory requests and a memory limit (no CPU limit, to avoid throttling) |
| Rollouts | `RollingUpdate` with `max_unavailable = 0`; Terraform waits for the rollout |
| Network | NetworkPolicy: only pods in the same namespace (plus `allowed_ingress_namespaces`) can connect |
| Availability | Spread across nodes; PDB (`max_unavailable = 1`) when running 2+ replicas |
| Scaling | Optional HPA. When enabled, Terraform stops managing `replicas` so it doesn't fight the autoscaler |

## Usage

```hcl
module "api" {
  source = "../../modules/k8s-app"

  name           = "api"
  namespace      = kubernetes_namespace_v1.shop.metadata[0].name
  image          = "ghcr.io/acme/api:1.4.2"
  container_port = 8080

  env             = { LOG_LEVEL = "info" }
  secret_env_from = ["api-db-credentials"] # created by External Secrets, not by Terraform

  autoscaling = {
    min_replicas = 3
    max_replicas = 12
  }

  allowed_ingress_namespaces = ["ingress-nginx"]

  # AWS IRSA / EKS Pod Identity, GKE Workload Identity, Azure Workload Identity...
  service_account_annotations = {
    "eks.amazonaws.com/role-arn" = "arn:aws:iam::123456789012:role/shop-api"
  }
}
```

A complete, runnable example on a local kind cluster is in [`labs/08-kubernetes`](../../labs/08-kubernetes).

## Design notes

- **No namespace creation.** Namespaces carry platform policy (Pod Security labels, quotas, RBAC) and belong to a platform stack, not to each app.
- **No Secret creation.** A `kubernetes_secret_v1` puts the secret in Terraform state. Use External Secrets / Secrets Store CSI / sealed secrets, and pass the Secret name via `secret_env_from`.
- **Selector labels are minimal** (`name` + `instance`) because they're immutable on a Deployment. Extra `labels` can change freely.
- **When to *not* use this module:** frequently deployed apps owned by product teams are usually better served by GitOps (Argo CD/Flux) with Helm or Kustomize. See [docs/19](../../docs/19-docker-and-kubernetes.md#when-to-use-which).

## Tests

```bash
terraform init && terraform test     # mocked provider, no cluster
```

Covers the security defaults, PDB/HPA logic, NetworkPolicy allow-list, env wiring and every validation rule.

<!-- BEGIN_TF_DOCS -->
<!-- Run `make docs` to generate the inputs/outputs tables here. -->
<!-- END_TF_DOCS -->
