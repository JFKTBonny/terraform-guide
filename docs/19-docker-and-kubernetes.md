# 19. Docker and Kubernetes providers

Terraform isn't only for cloud APIs. Anything with a declarative API can be a provider, including a Docker daemon and a Kubernetes cluster. The workflow stays the same: you declare objects, `plan` shows the diff, `apply` converges.

| Provider | Source | Talks to | Version here |
|---|---|---|---|
| Docker | `kreuzwerker/docker` (community, widely used) | Docker Engine API (local socket, SSH or TCP+TLS) | `~> 4.5` |
| Kubernetes | `hashicorp/kubernetes` | Kubernetes API server | `~> 3.0` |
| Helm | `hashicorp/helm` | Kubernetes API, via the Helm SDK | `~> 3.2` |

Hands-on: [lab 07 (Docker)](../labs/07-docker) and [lab 08 (Kubernetes + Helm on kind)](../labs/08-kubernetes). Reusable module: [`modules/k8s-app`](../modules/k8s-app).

## When to use which

These providers are powerful and easy to over-use. The useful question is **who should own this object over time?** Terraform is great at infrastructure that changes rarely and must be wired to other infrastructure. It's a poor fit for things that change many times a day or that controllers constantly mutate.

### Recommendation summary

| Use case | Recommended | Why |
|---|---|---|
| Reproducible **local dev/test environment** of a few containers | Docker provider *or* Docker Compose | Terraform if the environment must match infra code (same variables, same naming) or mixes containers with cloud resources; otherwise Compose is simpler for most developers |
| Containers on a **single host** (edge box, lab server, small VM) over SSH | ✅ Docker provider | Declarative, drift-detected, no orchestrator needed |
| **Building and pushing images** in a Terraform-driven pipeline | ⚠️ Possible (`docker_image` + `docker_registry_image`) | Prefer your CI (e.g. `docker/build-push-action`): better caching, multi-arch, SBOM/provenance. Let Terraform consume the resulting **digest** |
| Production container orchestration | ❌ Docker provider | Use ECS, Kubernetes, Cloud Run, etc. A single Docker host has no scheduling, healing or rolling updates |
| **Cluster platform baseline**: namespaces, RBAC, quotas, limit ranges, network policies, storage classes, priority classes | ✅ Kubernetes provider | Changes rarely; ties into cloud IAM and identity; benefits from plan review |
| **Cloud ↔ cluster wiring**: ServiceAccounts annotated with IAM roles, Secrets/ConfigMaps holding endpoints of cloud resources | ✅ Kubernetes provider | Terraform knows both sides in one graph. This is its strongest K8s use case |
| **Platform add-ons** from charts: ingress controller, cert-manager, external-dns, External Secrets, Argo CD/Flux | ✅ Helm provider | Versioned, pinned, reviewed. Then hand off to GitOps |
| **Applications that deploy many times a day** | ❌ Terraform (any provider) → ✅ GitOps (Argo CD / Flux) or CI with Helm/Kustomize | Every deploy would be a Terraform run with state locking; app teams shouldn't need infra access |
| Small team, few services, no GitOps yet | ⚠️ Kubernetes provider + a module like `k8s-app` | Fine to start with. Plan the move to GitOps as deploy frequency grows |
| Custom resources (CRs) of operators | ⚠️ `kubernetes_manifest` | Works, but the CRD must exist at **plan** time; split stacks |
| Objects that controllers mutate heavily (HPA-scaled replicas, injected sidecars, operator-owned resources) | ❌ Don't manage the mutated fields | Leave them to the controller (see [drift and ownership](#drift-and-field-ownership)) |

### Recommended architecture

Split by owner and change rate, with **one direction of dependency**:

```mermaid
flowchart TB
    subgraph L1 [1 · Cloud infrastructure · Terraform]
      VPC[VPC, IAM, KMS, databases]
    end
    subgraph L2 [2 · Cluster · Terraform]
      EKS[EKS / GKE / AKS cluster, node pools]
    end
    subgraph L3 [3 · Platform · Terraform: kubernetes + helm providers]
      NS[Namespaces, RBAC, quotas, policies]
      ADD[Add-ons via helm_release: ingress, cert-manager, external-dns, External Secrets]
      GITOPS[Argo CD / Flux + root application]
    end
    subgraph L4 [4 · Applications · GitOps]
      APPS[Helm/Kustomize in Git, synced by Argo CD / Flux]
    end
    L1 --> L2 --> L3 --> L4
```

- **Separate stacks for layers 2 and 3.** The cluster stack outputs the endpoint and CA; the platform stack's providers read them (via data sources or remote state). Never configure the `kubernetes`/`helm` provider from a cluster **created in the same apply**: the first plan sees unknown values, and a cluster replacement leaves the provider pointing at nothing.
- **Layer 3 installs the GitOps controller** and its root application; from then on, apps are deployed by merging to Git, not by `terraform apply`.
- **Terraform still wires layer 4** where cloud resources are involved: IAM roles for service accounts, a Secret containing a database endpoint, DNS zones.

## The Docker provider

### Connecting

```hcl
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.5"
    }
  }
}

# Local daemon: uses DOCKER_HOST or the default socket
provider "docker" {}

# Remote host over SSH (uses your SSH agent/keys)
provider "docker" {
  alias = "edge"
  host  = "ssh://deploy@edge-01.example.com:22"
}

# Remote host over TCP with mutual TLS
provider "docker" {
  alias     = "lab"
  host      = "tcp://lab-01.example.com:2376"
  cert_path = pathexpand("~/.docker/lab-01")
}
```

Registry credentials for pulling private images or pushing:

```hcl
provider "docker" {
  registry_auth {
    address  = "123456789012.dkr.ecr.eu-south-1.amazonaws.com"
    username = data.aws_ecr_authorization_token.this.user_name
    password = data.aws_ecr_authorization_token.this.password
  }
}
```

### Core resources

| Resource / data source | Equivalent | Notes |
|---|---|---|
| `docker_image` | `docker pull` / `docker build` | `keep_locally`, `build { context ... }`, `triggers` to force rebuilds. v4 builds with **buildx** by default (except Windows) |
| `docker_container` | `docker run` | `ports`, `env`, `volumes`, `mounts`, `networks_advanced`, `healthcheck`, `restart`, `must_run` |
| `docker_network` | `docker network create` | Containers on the same user-defined network resolve each other by name/alias |
| `docker_volume` | `docker volume create` | Outlives containers. Data persists across replacements |
| `docker_registry_image` | `docker push` | Pushes a built image; exposes the pushed digest |
| `data "docker_registry_image"` | `docker manifest inspect` | Look up a tag's **digest** to pin deployments |
| `docker_service`, `docker_secret`, `docker_config` | Swarm | Only for Swarm mode |

### Use case 1: a reproducible local environment

[Lab 07](../labs/07-docker) builds an image from `./app`, runs it next to Redis on a private network with a persistent volume, health checks and labels. The key pieces:

```hcl
resource "docker_image" "web" {
  name = "tf-lab-web:${substr(local.app_hash, 0, 12)}"
  build {
    context = "${path.module}/app"
  }
  triggers = { app_hash = local.app_hash } # rebuild when ./app changes
}

resource "docker_container" "web" {
  name  = "tf-lab-web"
  image = docker_image.web.image_id

  ports {
    internal = 9898
    external = 9898
  }

  networks_advanced {
    name = docker_network.app.name
  }

  healthcheck {
    test     = ["CMD", "podcli", "check", "http", "localhost:9898/healthz"]
    interval = "5s"
  }
}
```

### Use case 2: one host, managed declaratively

An edge device or a single VM running a few services is where the Docker provider shines: no orchestrator, but still plan/apply, drift detection and code review. Point the provider at the host over SSH and keep each service a `docker_container` with `restart = "unless-stopped"`. When you need more than one host, rolling updates or self-healing, move to an orchestrator.

### Use case 3: build, push and deploy by digest

When the pipeline is Terraform-centric (e.g. a Lambda container image or an ECS task in the same stack), Terraform can build and push, then deploy by **immutable digest**:

```hcl
resource "aws_ecr_repository" "api" {
  name                 = "acme/api"
  image_tag_mutability = "IMMUTABLE"
}

data "aws_ecr_authorization_token" "this" {}

resource "docker_image" "api" {
  name = "${aws_ecr_repository.api.repository_url}:${var.release}"
  build {
    context = "${path.module}/../../app"
  }
}

resource "docker_registry_image" "api" {
  name          = docker_image.api.name
  keep_remotely = true # don't delete the pushed image on destroy
}

# Deploy what was actually pushed, not a mutable tag
locals {
  api_image = "${aws_ecr_repository.api.repository_url}@${docker_registry_image.api.sha256_digest}"
}
```

Most teams are better off building in CI (caching, multi-arch, provenance) and passing the digest to Terraform as a variable. The pattern above is for when that's not available.

### Docker gotchas

- **The daemon must be reachable at plan time.** CI runners without Docker can't plan Docker resources.
- **State holds container env vars**, including any secrets you put there.
- **`must_run` defaults to `true` (v4):** a stopped container shows as drift and gets restarted on apply. That's usually what you want.
- **Changing almost anything on a container replaces it** (containers are immutable). Keep data in volumes.
- **`docker_image` with a mutable tag** (`:latest`) won't notice upstream changes. Pin tags or digests, or use `data "docker_registry_image"` + `pull_triggers`.
- **Compose vs Terraform:** they don't mix well on the same objects. Pick one owner per container.

## The Kubernetes provider

### Authenticating

```hcl
# Local / kind / any kubeconfig
provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "kind-tf-lab"
}

# EKS: short-lived token via exec (preferred: nothing stored in state)
provider "kubernetes" {
  host                   = data.aws_eks_cluster.this.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.this.certificate_authority[0].data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name]
  }
}

# GKE: exec with the gke-gcloud-auth-plugin
provider "kubernetes" {
  host                   = "https://${data.google_container_cluster.this.endpoint}"
  cluster_ca_certificate = base64decode(data.google_container_cluster.this.master_auth[0].cluster_ca_certificate)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "gke-gcloud-auth-plugin"
  }
}

# AKS: exec with kubelogin (Entra ID)
provider "kubernetes" {
  host                   = data.azurerm_kubernetes_cluster.this.kube_config[0].host
  cluster_ca_certificate = base64decode(data.azurerm_kubernetes_cluster.this.kube_config[0].cluster_ca_certificate)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "kubelogin"
    args        = ["get-token", "--login", "azurecli", "--server-id", "6dae42f8-4368-4678-94ff-3960e28e3630"]
  }
}

# Running inside a pod (e.g. Atlantis or a CI runner in the cluster): no config needed;
# the provider uses the pod's ServiceAccount token.
```

The `data` sources above read a cluster created by **another** stack.

### Use the versioned resources

Since provider 3.0, the unversioned resources (`kubernetes_deployment`, `kubernetes_service`...) are **deprecated** in favour of explicit API versions: `kubernetes_deployment_v1`, `kubernetes_service_v1`, `kubernetes_namespace_v1`, `kubernetes_horizontal_pod_autoscaler_v2`, and so on. `kubernetes_pod_security_policy` is gone (PSP was removed from Kubernetes; use Pod Security Admission labels on namespaces). New code should use `_v1`/`_v2` names; existing code can be migrated with `moved` blocks where the provider supports it, or `removed` + `import`.

### Use case 1: namespace baseline (platform)

Every team namespace gets the same guardrails, from one module call per team:

```hcl
resource "kubernetes_namespace_v1" "team" {
  for_each = var.teams # { payments = { group = "payments-devs", cpu = "8", memory = "16Gi" }, ... }

  metadata {
    name = each.key
    labels = {
      "pod-security.kubernetes.io/enforce" = "restricted"
      "acme.com/team"                      = each.key
    }
  }
}

resource "kubernetes_resource_quota_v1" "team" {
  for_each = var.teams
  metadata {
    name      = "quota"
    namespace = kubernetes_namespace_v1.team[each.key].metadata[0].name
  }
  spec {
    hard = {
      "requests.cpu"    = each.value.cpu
      "requests.memory" = each.value.memory
    }
  }
}

resource "kubernetes_network_policy_v1" "default_deny" {
  for_each = var.teams
  metadata {
    name      = "default-deny-ingress"
    namespace = kubernetes_namespace_v1.team[each.key].metadata[0].name
  }
  spec {
    pod_selector {}
    policy_types = ["Ingress"]
  }
}

resource "kubernetes_role_binding_v1" "team_edit" {
  for_each = var.teams
  metadata {
    name      = "team-edit"
    namespace = kubernetes_namespace_v1.team[each.key].metadata[0].name
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = "edit"
  }
  subject {
    kind      = "Group"
    name      = each.value.group # mapped from your IdP (EKS access entries, GKE groups, Entra ID)
    api_group = "rbac.authorization.k8s.io"
  }
}
```

### Use case 2: wiring cloud and cluster together

This is where Terraform beats every other tool: both sides of a trust relationship live in one graph.

```hcl
# AWS side: a role the pod can assume (EKS Pod Identity shown; IRSA is similar)
resource "aws_iam_role" "orders" {
  name = "shop-orders"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_eks_pod_identity_association" "orders" {
  cluster_name    = var.cluster_name
  namespace       = "shop"
  service_account = module.orders.service_account_name
  role_arn        = aws_iam_role.orders.arn
}

# Cluster side: non-secret connection details for the app
resource "kubernetes_config_map_v1" "orders_db" {
  metadata {
    name      = "orders-db"
    namespace = "shop"
  }
  data = {
    DB_HOST = aws_db_instance.orders.address
    DB_PORT = tostring(aws_db_instance.orders.port)
  }
}
```

### Use case 3: an application, through a module

[`modules/k8s-app`](../modules/k8s-app) packages a Deployment, Service, ServiceAccount, NetworkPolicy, PDB and optional HPA with secure defaults (restricted Pod Security, read-only root FS, pinned images). [Lab 08](../labs/08-kubernetes) deploys two apps with it:

```hcl
module "backend" {
  source         = "../../modules/k8s-app"
  name           = "backend"
  namespace      = kubernetes_namespace_v1.shop.metadata[0].name
  image          = "ghcr.io/stefanprodan/podinfo:6.14.1"
  container_port = 9898
  replicas       = 2
}
```

Good for platform-owned services and small teams. For product apps deployed many times a day, use GitOps (see the recommendation table).

### Custom resources: `kubernetes_manifest`

Operators (cert-manager, Argo CD, Prometheus Operator...) are configured with custom resources. `kubernetes_manifest` manages any object from a manifest:

```hcl
resource "kubernetes_manifest" "letsencrypt" {
  manifest = {
    apiVersion = "cert-manager.io/v1"
    kind       = "ClusterIssuer"
    metadata   = { name = "letsencrypt" }
    spec = {
      acme = {
        server              = "https://acme-v02.api.letsencrypt.org/directory"
        email               = "platform@example.com"
        privateKeySecretRef = { name = "letsencrypt-account" }
        solvers             = [{ http01 = { ingress = { ingressClassName = "nginx" } } }]
      }
    }
  }
}
```

The catch: `kubernetes_manifest` needs the **API server and the CRD at plan time** (it reads the schema to plan). On a fresh cluster where the same stack installs cert-manager via Helm, the first plan fails because the CRD doesn't exist yet. Options, from best to worst:

1. **Separate stacks**: add-ons (Helm) in one, their custom resources in the next.
2. Put the CRs in a **small local Helm chart** and install it with `helm_release` (Helm doesn't need the CRD at plan time).
3. Two applies with `-target` the first time (works, but it's the kind of manual step that breaks in CI).

### Kubernetes gotchas

- **Secrets in state.** `kubernetes_secret_v1` stores the data in Terraform state. Prefer External Secrets Operator / Secrets Store CSI to pull from a cloud secret manager, and let Terraform only create the *reference* (an `ExternalSecret` CR or the IAM permissions). If Terraform must create the Secret, use the write-only `data_wo` attribute with `data_wo_revision` (bump the revision to push a new value) so the data never lands in state.
- **`wait_for_rollout`** (default `true` on Deployments) makes apply wait for healthy pods: great feedback, but a broken image blocks the apply until the timeout. Set `timeouts` deliberately.
- **Deleting namespaces can hang** on finalizers from operators. Destroy CRs before uninstalling the operator; destroy order follows references, so make those references explicit.
- **Selector labels are immutable** on Deployments. Changing them forces a replacement (brief downtime). Keep selectors minimal.
- **Large clusters, large plans.** Each object is refreshed via the API; thousands of objects in one state is slow. That's another reason apps belong in GitOps.

### Drift and field ownership

Kubernetes is full of controllers that change objects after you create them: the HPA sets `replicas`, admission webhooks inject sidecars and annotations, operators update status and labels. Rules:

| Field changed by | Approach |
|---|---|
| HPA (`spec.replicas`) | Don't set `replicas` when an HPA exists (`k8s-app` leaves it unset; the provider distinguishes "unset" from `0`) |
| Mutating webhooks (sidecars, annotations) | Don't declare them; if they still diff, `ignore_changes` on that specific path, with a comment |
| `kubectl rollout restart` (`kubectl.kubernetes.io/restartedAt`) | `ignore_changes` on that annotation if your team uses it |
| Humans with `kubectl edit` | That's real drift. Terraform puts it back; read-only RBAC for humans prevents it |

## The Helm provider

### Syntax (v3)

Helm provider **3.x** switched to Terraform's plugin framework. Nested configuration is now **attributes**, not blocks:

```hcl
provider "helm" {
  kubernetes = {                       # v2: kubernetes { ... }
    config_path    = "~/.kube/config"
    config_context = "kind-tf-lab"
  }
}

resource "helm_release" "cert_manager" {
  name             = "cert-manager"
  namespace        = "cert-manager"
  create_namespace = true
  repository       = "oci://quay.io/jetstack/charts"
  chart            = "cert-manager"
  version          = var.cert_manager_version # always pin chart versions

  atomic  = true # roll back automatically on failure
  wait    = true
  timeout = 600

  values = [yamlencode({
    crds = { enabled = true }
    resources = {
      requests = { cpu = "50m", memory = "128Mi" }
    }
  })]

  set = [                              # v2: repeated set { } blocks
    { name = "prometheus.enabled", value = "false" },
  ]
}
```

Upgrading from v2: rewrite `kubernetes { }` → `kubernetes = { }`, every `set { }` block → one `set = [ { ... } ]` list (same for `set_list`, `set_sensitive`), and `registry { }` blocks → `registries = [ ... ]`. Plan after upgrading: it should show no changes.

### Helm via Terraform: tips

- **Pin `version`.** An unpinned chart upgrades whenever the repository publishes.
- **Prefer `values = [yamlencode(...)]` or `[file("values/x.yaml")]`** over long `set` lists: one reviewable document, real types.
- **`atomic = true` + `wait = true`** so failures roll back and fail the apply instead of leaving a half-upgraded release.
- **Secrets:** `set_sensitive` hides values in output but they're still in state (and in the release Secret in the cluster). Use `set_wo` (write-only) where your provider version supports it, or External Secrets.
- **Don't manage the same objects with Helm and `kubernetes_*`.** Two owners means endless diffs.
- **Helm vs raw resources:** use Helm for third-party software (the vendor maintains the chart); use `kubernetes_*` resources or your own module for your platform objects (each object visible in the plan).

## Testing

| Level | How | In this repo |
|---|---|---|
| Unit | `terraform test` with `mock_provider "kubernetes" {}` | [`modules/k8s-app/tests`](../modules/k8s-app/tests): security defaults, PDB/HPA logic, validation |
| Integration | Apply against a throwaway **kind** cluster in CI | CI job `containers`: lab 08 apply → checks → destroy |
| Docker | Apply against the runner's Docker daemon | CI job `containers`: lab 07 apply → curl → destroy |
| Policy | `checkov` (has Kubernetes checks for Terraform resources), Kyverno/Gatekeeper in the cluster | `make scan` |

## Checklist

- [ ] Cluster creation and in-cluster configuration are in **different stacks**
- [ ] Providers authenticate with short-lived tokens (`exec`), not static tokens in state
- [ ] Versioned resources (`_v1`, `_v2`), not the deprecated unversioned ones
- [ ] Images pinned to tags or digests; charts pinned to versions
- [ ] No secrets in `kubernetes_secret_v1` / Helm values unless write-only; External Secrets preferred
- [ ] Fields owned by controllers (HPA replicas, injected annotations) are not managed
- [ ] Apps that deploy frequently are handed to GitOps; Terraform owns the platform
