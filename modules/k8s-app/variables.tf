variable "name" {
  description = "Application name. Used for every object and the app.kubernetes.io/name label."
  type        = string

  validation {
    condition     = can(regex("^[a-z]([-a-z0-9]{0,40}[a-z0-9])?$", var.name))
    error_message = "name must be a DNS label: lowercase letters, digits, hyphens; max 42 chars (room for suffixes)."
  }
}

variable "namespace" {
  description = "Existing namespace to deploy into. The module does not create namespaces (that's a platform concern)."
  type        = string
}

variable "image" {
  description = "Container image with an explicit tag or digest, e.g. ghcr.io/acme/api:1.4.2 or ...@sha256:<digest>."
  type        = string

  validation {
    condition = (
      !endswith(var.image, ":latest") &&
      (strcontains(var.image, "@sha256:") || can(regex(":[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$", var.image)))
    )
    error_message = "image must be pinned to a tag (not 'latest') or a sha256 digest, so deploys are reproducible."
  }
}

variable "container_port" {
  description = "Port the application listens on."
  type        = number
  default     = 8080

  validation {
    condition     = var.container_port >= 1024 && var.container_port <= 65535
    error_message = "container_port must be 1024-65535 (non-root containers can't bind privileged ports)."
  }
}

variable "service_port" {
  description = "Port the Service exposes inside the cluster."
  type        = number
  default     = 80
}

variable "service_type" {
  description = "Service type. LoadBalancer/NodePort expose the app outside the cluster, so use them deliberately."
  type        = string
  default     = "ClusterIP"

  validation {
    condition     = contains(["ClusterIP", "NodePort", "LoadBalancer"], var.service_type)
    error_message = "service_type must be ClusterIP, NodePort or LoadBalancer."
  }
}

variable "replicas" {
  description = "Fixed replica count. Ignored when autoscaling is set (the HPA owns the count then)."
  type        = number
  default     = 2

  validation {
    condition     = var.replicas >= 0 && floor(var.replicas) == var.replicas
    error_message = "replicas must be a whole number >= 0."
  }
}

variable "autoscaling" {
  description = "Horizontal Pod Autoscaler settings. null = fixed replicas."
  type = object({
    min_replicas           = number
    max_replicas           = number
    cpu_target_utilization = optional(number, 70)
  })
  default = null

  validation {
    condition     = var.autoscaling == null || try(var.autoscaling.min_replicas >= 1 && var.autoscaling.max_replicas >= var.autoscaling.min_replicas, false)
    error_message = "autoscaling needs min_replicas >= 1 and max_replicas >= min_replicas."
  }
}

variable "env" {
  description = "Plain environment variables. Don't put secrets here: they are stored in Terraform state and visible in the pod spec."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "secret_env_from" {
  description = "Names of existing Secrets to load as environment variables (created outside this module, e.g. by External Secrets)."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "resources" {
  description = "Container resources. Memory limit = request avoids noisy-neighbour OOMs; no CPU limit avoids throttling."
  type = object({
    cpu_request    = optional(string, "100m")
    memory_request = optional(string, "128Mi")
    memory_limit   = optional(string, "256Mi")
  })
  default  = {}
  nullable = false
}

variable "health_path" {
  description = "HTTP path for the liveness probe."
  type        = string
  default     = "/healthz"
}

variable "readiness_path" {
  description = "HTTP path for the readiness probe."
  type        = string
  default     = "/readyz"
}

variable "run_as_user" {
  description = "Numeric UID to run as. Must be numeric for runAsNonRoot to be verifiable."
  type        = number
  default     = 10001

  validation {
    condition     = var.run_as_user > 0
    error_message = "run_as_user must not be 0 (root)."
  }
}

variable "allowed_ingress_namespaces" {
  description = "Namespaces (besides this one) allowed to reach the app. Everything else is denied by the NetworkPolicy."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "service_account_annotations" {
  description = "Annotations for the ServiceAccount, e.g. eks.amazonaws.com/role-arn for IRSA or iam.gke.io/gcp-service-account."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "labels" {
  description = "Extra labels for every object (not used in selectors, so they can change safely)."
  type        = map(string)
  default     = {}
  nullable    = false
}
