output "frontend_dns" {
  description = "In-cluster address of the frontend."
  value       = module.frontend.service_dns
}

output "backend_dns" {
  description = "In-cluster address of the backend."
  value       = module.backend.service_dns
}

# Helm provider v3 exposes `metadata` as an object; v2 used a list (`metadata[0].version`).
# Don't try() across both shapes: indexing an object with [0] is a static type error.
output "helm_release" {
  description = "Helm release name, chart version and status."
  value = {
    name    = helm_release.podinfo.name
    version = helm_release.podinfo.metadata.version
    status  = helm_release.podinfo.status
  }
}

output "frontend_cluster_ip" {
  description = "ClusterIP the API server assigned to the frontend Service (read back with a data source)."
  value       = data.kubernetes_service_v1.frontend.spec[0].cluster_ip
}

output "try_it" {
  description = "Commands to reach the apps from your machine."
  value       = <<-EOT
    kubectl -n shop port-forward svc/frontend 8080:80     # then open http://localhost:8080
    kubectl -n vendor port-forward svc/podinfo 8081:9898  # then open http://localhost:8081
  EOT
}
