terraform {
  required_version = ">= 1.11"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.5"
    }
  }
}

# Talks to the local Docker daemon (DOCKER_HOST, or the default socket).
# Remote hosts: host = "ssh://user@server" or "tcp://host:2376" with cert_path.
provider "docker" {}

variable "web_port" {
  description = "Host port for the web app."
  type        = number
  default     = 9898
}

variable "replicas" {
  description = "Number of web containers (each gets its own host port: web_port, web_port+1, ...)."
  type        = number
  default     = 1

  validation {
    condition     = var.replicas >= 1 && var.replicas <= 3
    error_message = "replicas must be 1-3 for this lab."
  }
}

locals {
  project = "tf-lab"
  labels = {
    "com.acme.project"    = local.project
    "com.acme.managed-by" = "terraform"
  }

  # Rebuild the image whenever any file in ./app changes.
  app_hash = sha1(join("", [for f in sort(fileset("${path.module}/app", "**")) : filesha1("${path.module}/app/${f}")]))
}

# --- Network and storage ------------------------------------------------------

resource "docker_network" "app" {
  name   = "${local.project}-net"
  driver = "bridge"

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}

resource "docker_volume" "redis_data" {
  name = "${local.project}-redis-data"

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}

# --- Redis: a pulled image -----------------------------------------------------

resource "docker_image" "redis" {
  name         = "redis:7.4-alpine"
  keep_locally = true # don't delete the image on destroy (saves re-downloads)
}

resource "docker_container" "redis" {
  name    = "${local.project}-redis"
  image   = docker_image.redis.image_id
  command = ["redis-server", "--appendonly", "yes"]
  restart = "unless-stopped"

  networks_advanced {
    name    = docker_network.app.name
    aliases = ["redis"] # other containers on the network reach it as redis:6379
  }

  volumes {
    volume_name    = docker_volume.redis_data.name
    container_path = "/data"
  }

  healthcheck {
    test     = ["CMD", "redis-cli", "ping"]
    interval = "5s"
    timeout  = "3s"
    retries  = 5
  }

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }
}

# --- Web: an image built from ./app ----------------------------------------------

resource "docker_image" "web" {
  name = "${local.project}-web:${substr(local.app_hash, 0, 12)}"

  build {
    context = "${path.module}/app"
    label   = local.labels
  }

  triggers = {
    app_hash = local.app_hash
  }
}

resource "docker_container" "web" {
  count = var.replicas

  name    = "${local.project}-web-${count.index}"
  image   = docker_image.web.image_id
  restart = "unless-stopped"

  # podinfo reads PODINFO_* variables; this one points its cache API at the redis container.
  env = [
    "PODINFO_CACHE_SERVER=tcp://redis:6379",
    "PODINFO_UI_MESSAGE=Container ${count.index} of ${var.replicas}, built and run by Terraform",
  ]

  ports {
    internal = 9898
    external = var.web_port + count.index
  }

  networks_advanced {
    name = docker_network.app.name
  }

  healthcheck {
    test     = ["CMD", "podcli", "check", "http", "localhost:9898/healthz"]
    interval = "5s"
    timeout  = "3s"
    retries  = 5
  }

  dynamic "labels" {
    for_each = local.labels
    content {
      label = labels.key
      value = labels.value
    }
  }

  # Start web containers only after redis exists (Terraform knows nothing about health).
  depends_on = [docker_container.redis]
}

output "urls" {
  description = "Open these in a browser."
  value       = [for c in docker_container.web : "http://localhost:${c.ports[0].external}"]
}

output "image" {
  description = "Image built from ./app."
  value       = docker_image.web.name
}
