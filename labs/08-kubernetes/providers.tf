# Both providers read the kubeconfig that `kind create cluster` wrote.
# The cluster is created OUTSIDE this configuration on purpose: a provider can't be reliably
# configured from a cluster that is created in the same apply (see docs/19).

variable "kubeconfig_path" {
  description = "Path to the kubeconfig file."
  type        = string
  default     = "~/.kube/config"
}

variable "kube_context" {
  description = "kubeconfig context to use. kind names it kind-<cluster name>."
  type        = string
  default     = "kind-tf-lab"
}

provider "kubernetes" {
  config_path    = var.kubeconfig_path
  config_context = var.kube_context
}

# Helm provider v3: `kubernetes` is an attribute (object), not a block.
provider "helm" {
  kubernetes = {
    config_path    = var.kubeconfig_path
    config_context = var.kube_context
  }
}
