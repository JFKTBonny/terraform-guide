# A stateless HTTP app on Kubernetes with production defaults:
#   - non-root, read-only root filesystem, no privilege escalation, all capabilities dropped,
#     RuntimeDefault seccomp  -> passes the "restricted" Pod Security Standard
#   - dedicated ServiceAccount without an auto-mounted API token
#   - liveness/readiness probes, resource requests, memory limit
#   - NetworkPolicy: only this namespace (plus an allow-list) may connect
#   - PodDisruptionBudget when running 2+ replicas; optional HPA

locals {
  # Selector labels are immutable on a Deployment: keep them minimal and stable.
  selector_labels = {
    "app.kubernetes.io/name"     = var.name
    "app.kubernetes.io/instance" = "${var.namespace}-${var.name}"
  }

  labels = merge(var.labels, local.selector_labels, {
    "app.kubernetes.io/managed-by" = "terraform"
  })

  min_replicas = var.autoscaling == null ? var.replicas : var.autoscaling.min_replicas
}

resource "kubernetes_service_account_v1" "this" {
  metadata {
    name        = var.name
    namespace   = var.namespace
    labels      = local.labels
    annotations = var.service_account_annotations
  }

  automount_service_account_token = false
}

resource "kubernetes_deployment_v1" "this" {
  # Checkov evaluates literals only; these values come from validated variables or are deliberate:
  #checkov:skip=CKV_K8S_10:CPU request is always set from var.resources (default 100m)
  #checkov:skip=CKV_K8S_12:Memory limit is always set from var.resources (default 256Mi)
  #checkov:skip=CKV_K8S_13:Memory request is always set from var.resources (default 128Mi)
  #checkov:skip=CKV_K8S_11:No CPU limit on purpose: limits cause throttling; requests guarantee capacity
  #checkov:skip=CKV_K8S_14:var.image validation rejects :latest and untagged images
  #checkov:skip=CKV_K8S_43:Digests are accepted and encouraged; immutable tags are allowed by policy
  #checkov:skip=CKV_K8S_15:IfNotPresent is correct with immutable tags/digests and avoids registry dependency on restart
  #checkov:skip=CKV_K8S_35:Secrets via env_from are opt-in (secret_env_from); mount files when the app supports it
  metadata {
    name      = var.name
    namespace = var.namespace
    labels    = local.labels
  }

  spec {
    # replicas is a string in this provider so "unset" differs from "0". Leaving it unset
    # when autoscaling is on means Terraform doesn't fight the HPA over the replica count.
    replicas = var.autoscaling == null ? tostring(var.replicas) : null

    revision_history_limit = 5

    selector {
      match_labels = local.selector_labels
    }

    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = "25%"
        max_unavailable = "0"
      }
    }

    template {
      metadata {
        labels = local.labels
      }

      spec {
        service_account_name             = kubernetes_service_account_v1.this.metadata[0].name
        automount_service_account_token  = false
        termination_grace_period_seconds = 30

        security_context {
          run_as_non_root = true
          run_as_user     = var.run_as_user
          run_as_group    = var.run_as_user
          fs_group        = var.run_as_user

          seccomp_profile {
            type = "RuntimeDefault"
          }
        }

        topology_spread_constraint {
          max_skew           = 1
          topology_key       = "kubernetes.io/hostname"
          when_unsatisfiable = "ScheduleAnyway"
          label_selector {
            match_labels = local.selector_labels
          }
        }

        container {
          name              = var.name
          image             = var.image
          image_pull_policy = "IfNotPresent"

          port {
            name           = "http"
            container_port = var.container_port
            protocol       = "TCP"
          }

          dynamic "env" {
            for_each = var.env
            content {
              name  = env.key
              value = env.value
            }
          }

          dynamic "env_from" {
            for_each = var.secret_env_from
            content {
              secret_ref {
                name = env_from.value
              }
            }
          }

          resources {
            requests = {
              cpu    = var.resources.cpu_request
              memory = var.resources.memory_request
            }
            limits = {
              memory = var.resources.memory_limit
            }
          }

          liveness_probe {
            http_get {
              path = var.health_path
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 10
            failure_threshold     = 3
          }

          readiness_probe {
            http_get {
              path = var.readiness_path
              port = "http"
            }
            period_seconds    = 5
            failure_threshold = 3
          }

          security_context {
            allow_privilege_escalation = false
            read_only_root_filesystem  = true
            run_as_non_root            = true
            capabilities {
              drop = ["ALL"]
            }
          }

          # Writable scratch space, since the root filesystem is read-only.
          volume_mount {
            name       = "tmp"
            mount_path = "/tmp"
          }
        }

        volume {
          name = "tmp"
          empty_dir {
            size_limit = "64Mi"
          }
        }
      }
    }
  }

  wait_for_rollout = true

  timeouts {
    create = "5m"
    update = "5m"
  }
}

resource "kubernetes_service_v1" "this" {
  metadata {
    name      = var.name
    namespace = var.namespace
    labels    = local.labels
  }

  spec {
    type     = var.service_type
    selector = local.selector_labels

    port {
      name        = "http"
      port        = var.service_port
      target_port = "http"
      protocol    = "TCP"
    }
  }
}

resource "kubernetes_horizontal_pod_autoscaler_v2" "this" {
  count = var.autoscaling == null ? 0 : 1

  metadata {
    name      = var.name
    namespace = var.namespace
    labels    = local.labels
  }

  spec {
    min_replicas = var.autoscaling.min_replicas
    max_replicas = var.autoscaling.max_replicas

    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = kubernetes_deployment_v1.this.metadata[0].name
    }

    metric {
      type = "Resource"
      resource {
        name = "cpu"
        target {
          type                = "Utilization"
          average_utilization = var.autoscaling.cpu_target_utilization
        }
      }
    }
  }
}

resource "kubernetes_pod_disruption_budget_v1" "this" {
  count = local.min_replicas >= 2 ? 1 : 0

  metadata {
    name      = var.name
    namespace = var.namespace
    labels    = local.labels
  }

  spec {
    max_unavailable = "1"
    selector {
      match_labels = local.selector_labels
    }
  }
}

resource "kubernetes_network_policy_v1" "this" {
  metadata {
    name      = "${var.name}-ingress"
    namespace = var.namespace
    labels    = local.labels
  }

  spec {
    pod_selector {
      match_labels = local.selector_labels
    }

    policy_types = ["Ingress"]

    ingress {
      # Any pod in the same namespace
      from {
        pod_selector {}
      }

      # Pods in explicitly allowed namespaces
      dynamic "from" {
        for_each = var.allowed_ingress_namespaces
        content {
          namespace_selector {
            match_labels = {
              "kubernetes.io/metadata.name" = from.value
            }
          }
        }
      }

      ports {
        port     = "http"
        protocol = "TCP"
      }
    }
  }
}
