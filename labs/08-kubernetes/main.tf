variable "podinfo_version" {
  description = "podinfo image tag and Helm chart version (they're released together)."
  type        = string
  default     = "6.14.1"
}

variable "frontend_autoscaling" {
  description = "Turn on the HPA for the frontend (lab step 4)."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Platform layer: a namespace with policy. In real life this lives in a
# platform stack, owned by the platform team.
# ---------------------------------------------------------------------------

resource "kubernetes_namespace_v1" "shop" {
  metadata {
    name = "shop"
    labels = {
      # Pod Security Admission: reject pods that aren't "restricted"-compliant.
      "pod-security.kubernetes.io/enforce" = "restricted"
      "pod-security.kubernetes.io/warn"    = "restricted"
      "app.kubernetes.io/managed-by"       = "terraform"
    }
  }
}

resource "kubernetes_resource_quota_v1" "shop" {
  metadata {
    name      = "shop-quota"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
  }

  spec {
    hard = {
      "requests.cpu"    = "2"
      "requests.memory" = "2Gi"
      "limits.memory"   = "4Gi"
      "pods"            = "20"
    }
  }
}

resource "kubernetes_config_map_v1" "frontend" {
  metadata {
    name      = "frontend-settings"
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
  }

  data = {
    "feature-flags.json" = jsonencode({ new_checkout = true })
  }
}

# ---------------------------------------------------------------------------
# App layer, option A: plain Kubernetes resources through a Terraform module.
# ---------------------------------------------------------------------------

module "backend" {
  source = "../../modules/k8s-app"

  name           = "backend"
  namespace      = kubernetes_namespace_v1.shop.metadata[0].name
  image          = "ghcr.io/stefanprodan/podinfo:${var.podinfo_version}"
  container_port = 9898
  replicas       = 2

  env = {
    PODINFO_UI_MESSAGE = "backend (module k8s-app)"
  }
}

module "frontend" {
  source = "../../modules/k8s-app"

  name           = "frontend"
  namespace      = kubernetes_namespace_v1.shop.metadata[0].name
  image          = "ghcr.io/stefanprodan/podinfo:${var.podinfo_version}"
  container_port = 9898
  replicas       = 1

  autoscaling = var.frontend_autoscaling ? { min_replicas = 2, max_replicas = 5 } : null

  env = {
    PODINFO_UI_MESSAGE = "frontend (module k8s-app)"
    # podinfo forwards /echo calls to its backends: in-cluster DNS of the backend Service.
    PODINFO_BACKEND_URL = "http://${module.backend.service_dns}/echo"
  }

  # Resource quota requires requests/limits on every pod: the module always sets them.
  depends_on = [kubernetes_resource_quota_v1.shop]
}

# ---------------------------------------------------------------------------
# App layer, option B: a third-party Helm chart (OCI registry), in its own
# namespace because the chart's defaults aren't "restricted"-compliant.
# ---------------------------------------------------------------------------

resource "kubernetes_namespace_v1" "vendor" {
  metadata {
    name = "vendor"
    labels = {
      "pod-security.kubernetes.io/enforce" = "baseline"
      "app.kubernetes.io/managed-by"       = "terraform"
    }
  }
}

resource "helm_release" "podinfo" {
  name       = "podinfo"
  namespace  = kubernetes_namespace_v1.vendor.metadata[0].name
  repository = "oci://ghcr.io/stefanprodan/charts"
  chart      = "podinfo"
  version    = var.podinfo_version

  # Roll back automatically if the release doesn't become healthy.
  atomic  = true
  wait    = true
  timeout = 300

  # Prefer a values document (reviewable YAML) over many `set` entries.
  values = [yamlencode({
    replicaCount = 2
    ui = {
      message = "vendor chart (helm_release)"
      color   = "#34577c"
    }
    resources = {
      requests = { cpu = "50m", memory = "64Mi" }
      limits   = { memory = "128Mi" }
    }
  })]

  # Helm provider v3: `set` is a list of objects (it was repeated blocks in v2).
  set = [
    {
      name  = "service.type"
      value = "ClusterIP"
    }
  ]
}

# ---------------------------------------------------------------------------
# Reading cluster state back: data sources see what the API server assigned.
# ---------------------------------------------------------------------------

data "kubernetes_service_v1" "frontend" {
  metadata {
    name      = module.frontend.service_name
    namespace = kubernetes_namespace_v1.shop.metadata[0].name
  }
}
