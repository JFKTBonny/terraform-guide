# Lab 08: The Kubernetes and Helm providers

**Goal:** manage Kubernetes objects with Terraform on a local cluster: a namespace with policy, two apps through the [`k8s-app`](../../modules/k8s-app) module, and a third-party Helm chart. Then see where Terraform fits, and where it doesn't.

> Needs Docker, [kind](https://kind.sigs.k8s.io) and kubectl. No cloud account.

```mermaid
flowchart TB
    subgraph kind cluster tf-lab
      subgraph ns-shop [namespace shop · PSS restricted · quota]
        F[frontend<br/>module k8s-app] -->|backend.shop.svc| B[backend<br/>module k8s-app]
      end
      subgraph ns-vendor [namespace vendor · PSS baseline]
        H[podinfo<br/>helm_release, OCI chart]
      end
    end
    TF[terraform apply] --> ns-shop
    TF --> ns-vendor
```

## Steps

```bash
kind create cluster --name tf-lab --config kind.yaml     # the cluster is NOT managed here (see "Why" below)
terraform init
terraform apply -auto-approve
terraform output
```

Try the apps:

```bash
kubectl -n shop port-forward svc/frontend 8080:80     # http://localhost:8080
curl -s localhost:8080/echo -d 'hi'                   # frontend → backend through in-cluster DNS
kubectl -n vendor port-forward svc/podinfo 8081:9898  # http://localhost:8081 (Helm chart)
```

### Observe

1. **Policy works.** The `shop` namespace enforces the *restricted* Pod Security Standard. The module's pods pass. Try deploying a root pod: `kubectl -n shop run test --image=nginx` gets rejected.
2. **The quota requires resources.** Every pod in `shop` needs requests and limits; the module always sets them.
3. **Two ways to deploy an app.** `module.backend` is plain Kubernetes objects, each one visible in the plan. `helm_release.podinfo` is one opaque resource; the chart decides what's inside. Compare:

   ```bash
   terraform state list | grep -E 'backend|podinfo'
   ```

## Drift and ownership

```bash
kubectl -n shop scale deploy/backend --replicas=5
terraform plan        # Terraform wants replicas back at 2: it owns that field
```

Now turn on autoscaling for the frontend:

```bash
terraform apply -var frontend_autoscaling=true -auto-approve
kubectl -n shop get hpa
kubectl -n shop scale deploy/frontend --replicas=4
terraform plan        # no change for replicas: the module stopped managing it, the HPA owns it
```

(kind has no metrics-server, so the HPA can't read CPU and shows `<unknown>`. The ownership lesson still holds.)

## Upgrade a Helm release

```bash
terraform apply -var podinfo_version=6.14.0 -auto-approve   # or any other published version
helm -n vendor history podinfo                                # Terraform drove a normal Helm upgrade
```

`atomic = true` means a failed upgrade rolls back by itself, and the apply fails loudly.

## Why the cluster isn't in this configuration

You *can* create a kind/EKS/GKE cluster and configure the `kubernetes` provider from its outputs in the same stack, but provider configuration that depends on resources created in the same apply is unreliable: the first plan has unknown endpoints, and cluster replacements leave the provider pointing at the wrong place. The pattern is **one stack creates the cluster, another configures what runs in it.** See [docs/19](../../docs/19-docker-and-kubernetes.md#recommended-architecture).

## Clean up

```bash
terraform destroy -auto-approve
kind delete cluster --name tf-lab
```

## Challenges

1. Add a `kubernetes_limit_range_v1` to `shop` with default requests, then try `kubectl -n shop run` again with a non-root image. What changed?
2. Add a `kubernetes_network_policy_v1` "default deny all ingress" for the namespace. Does the frontend still reach the backend? Why? (Hint: the module's own policy allows same-namespace traffic.)
3. Move the Helm values into `values/podinfo.yaml` and load them with `file()`. Which is easier to review in a PR?
4. Install cert-manager with `helm_release`, then create a `ClusterIssuer` with `kubernetes_manifest`. Why does the first plan fail on a fresh cluster, and how would you split it? (See [docs/19](../../docs/19-docker-and-kubernetes.md#custom-resources-kubernetes_manifest).)
