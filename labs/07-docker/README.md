# Lab 07: The Docker provider

**Goal:** see how Terraform models containers, images, networks and volumes, and where that's useful (and where Docker Compose is simpler).

> Needs Docker running locally and network access to pull images. No cloud account.

The lab runs two containers on a private network:

```mermaid
flowchart LR
    U[You<br/>localhost:9898] --> W[tf-lab-web-0<br/>image built from ./app]
    W -- "redis:6379 (network alias)" --> R[tf-lab-redis<br/>redis:7.4-alpine]
    R --- V[(tf-lab-redis-data<br/>volume)]
```

## Steps

```bash
terraform init
terraform apply -auto-approve
terraform output urls
```

Open http://localhost:9898. Then use the app's cache API, which stores data in Redis:

```bash
curl -X POST -d 'hello from terraform' http://localhost:9898/cache/greeting
curl http://localhost:9898/cache/greeting
docker ps --filter label=com.acme.project=tf-lab
```

### Observe

1. **Images are resources.** `docker_image.redis` is *pulled*; `docker_image.web` is *built* from `./app`. Its name includes a hash of the folder, and `triggers` forces a rebuild when files change.
2. **Networks give DNS.** The web container reaches Redis as `redis` because of the network alias, not because of `links` (deprecated).
3. **Volumes outlive containers.** Destroy and recreate only the Redis container, and the data survives:

   ```bash
   terraform apply -replace=docker_container.redis -auto-approve
   curl http://localhost:9898/cache/greeting   # still there
   ```

4. **Drift is real.** Stop a container by hand, then plan:

   ```bash
   docker stop tf-lab-web-0
   terraform plan      # the provider wants the container running again (must_run defaults to true)
   ```

## Rebuild on change

Edit `app/Dockerfile` (change `PODINFO_UI_COLOR`), then:

```bash
terraform plan    # new image tag (hash changed) -> container replaced
terraform apply -auto-approve
```

## Scale out

```bash
terraform apply -var replicas=3 -auto-approve
terraform output urls
```

There's no load balancer here. That's the point where Docker on one host stops being the right tool (see [docs/19](../../docs/19-docker-and-kubernetes.md#when-to-use-which)) and [lab 08](../08-kubernetes) begins.

## Clean up

```bash
terraform destroy -auto-approve    # the redis image is kept locally (keep_locally = true)
```

## Challenges

1. Add a `PODINFO_LEVEL=debug` env var only when a new variable `debug = true`.
2. Pin the Redis image by digest instead of tag. Where do you find the digest? (`docker buildx imagetools inspect redis:7.4-alpine`, or the provider's `docker_registry_image` data source.)
3. Add a read-only bind mount of `./app` into the web container at `/app-src` using a `mounts` block.
4. Write the same setup as a `compose.yaml`. Which one would you hand to a teammate for local development, and why?
