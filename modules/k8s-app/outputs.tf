output "deployment_name" {
  description = "Deployment name."
  value       = kubernetes_deployment_v1.this.metadata[0].name
}

output "service_name" {
  description = "Service name."
  value       = kubernetes_service_v1.this.metadata[0].name
}

output "service_dns" {
  description = "In-cluster DNS name of the Service."
  value       = "${kubernetes_service_v1.this.metadata[0].name}.${var.namespace}.svc.cluster.local"
}

output "service_account_name" {
  description = "ServiceAccount the pods run as (annotate it for cloud workload identity)."
  value       = kubernetes_service_account_v1.this.metadata[0].name
}

output "selector_labels" {
  description = "Labels that select this app's pods (for extra NetworkPolicies, ServiceMonitors...)."
  value       = local.selector_labels
}
