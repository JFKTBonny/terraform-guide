# Unit tests with a mocked Kubernetes provider: no cluster needed.
#   terraform init && terraform test
# Integration on a real (kind) cluster happens in labs/08-kubernetes and the CI 'containers' job.

mock_provider "kubernetes" {}

variables {
  name      = "api"
  namespace = "shop"
  image     = "ghcr.io/acme/api:1.4.2"
}

run "secure_pod_defaults" {
  command = plan

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].security_context[0].run_as_non_root
    error_message = "Pods must run as non-root."
  }

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].security_context[0].seccomp_profile[0].type == "RuntimeDefault"
    error_message = "RuntimeDefault seccomp profile required (restricted PSS)."
  }

  assert {
    condition = alltrue([
      kubernetes_deployment_v1.this.spec[0].template[0].spec[0].container[0].security_context[0].read_only_root_filesystem,
      !kubernetes_deployment_v1.this.spec[0].template[0].spec[0].container[0].security_context[0].allow_privilege_escalation,
    ])
    error_message = "Read-only root filesystem and no privilege escalation are required."
  }

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].container[0].security_context[0].capabilities[0].drop == tolist(["ALL"])
    error_message = "All capabilities must be dropped."
  }

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].automount_service_account_token == false
    error_message = "The API token must not be auto-mounted."
  }

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].container[0].resources[0].limits["memory"] == "256Mi"
    error_message = "A memory limit must be set by default."
  }
}

run "fixed_replicas_get_a_pdb" {
  command = plan

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].replicas == "2"
    error_message = "Default should be 2 fixed replicas."
  }

  assert {
    condition     = length(kubernetes_pod_disruption_budget_v1.this) == 1
    error_message = "2+ replicas should get a PodDisruptionBudget."
  }

  assert {
    condition     = length(kubernetes_horizontal_pod_autoscaler_v2.this) == 0
    error_message = "No HPA without autoscaling settings."
  }
}

run "single_replica_has_no_pdb" {
  command = plan

  variables {
    replicas = 1
  }

  assert {
    condition     = length(kubernetes_pod_disruption_budget_v1.this) == 0
    error_message = "A PDB with max_unavailable=1 on a single replica would block node drains."
  }
}

run "autoscaling_hands_replicas_to_the_hpa" {
  command = plan

  variables {
    autoscaling = {
      min_replicas = 3
      max_replicas = 10
    }
  }

  # spec.replicas is left unset here, so it's computed (unknown at plan) and can't be asserted
  # against a mock. Lab 08 verifies on a real cluster that the HPA, not Terraform, owns it.

  assert {
    condition     = kubernetes_horizontal_pod_autoscaler_v2.this[0].spec[0].min_replicas == 3
    error_message = "HPA min_replicas not wired."
  }

  assert {
    condition     = kubernetes_horizontal_pod_autoscaler_v2.this[0].spec[0].max_replicas == 10
    error_message = "HPA max_replicas not wired."
  }

  assert {
    condition     = kubernetes_horizontal_pod_autoscaler_v2.this[0].spec[0].metric[0].resource[0].target[0].average_utilization == 70
    error_message = "Default CPU target should be 70%."
  }
}

run "network_policy_allow_list" {
  command = plan

  variables {
    allowed_ingress_namespaces = ["ingress", "monitoring"]
  }

  assert {
    condition     = length(kubernetes_network_policy_v1.this.spec[0].ingress[0].from) == 3
    error_message = "Expected same-namespace rule plus two allowed namespaces."
  }
}

run "env_and_secrets" {
  command = plan

  variables {
    env             = { LOG_LEVEL = "info" }
    secret_env_from = ["api-db-credentials"]
  }

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].container[0].env[0].name == "LOG_LEVEL"
    error_message = "env not wired."
  }

  assert {
    condition     = kubernetes_deployment_v1.this.spec[0].template[0].spec[0].container[0].env_from[0].secret_ref[0].name == "api-db-credentials"
    error_message = "secret_env_from not wired."
  }
}

run "rejects_latest_tag" {
  command = plan
  variables {
    image = "ghcr.io/acme/api:latest"
  }
  expect_failures = [var.image]
}

run "rejects_untagged_image" {
  command = plan
  variables {
    image = "localhost:5000/acme/api"
  }
  expect_failures = [var.image]
}

run "accepts_digest" {
  command = plan
  variables {
    image = "ghcr.io/acme/api@sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  }
}

run "rejects_privileged_port" {
  command = plan
  variables {
    container_port = 80
  }
  expect_failures = [var.container_port]
}

run "rejects_bad_autoscaling" {
  command = plan
  variables {
    autoscaling = {
      min_replicas = 5
      max_replicas = 2
    }
  }
  expect_failures = [var.autoscaling]
}
