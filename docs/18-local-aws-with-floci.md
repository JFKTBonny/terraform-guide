# 18. Local AWS with Floci

[Floci](https://github.com/floci-io/floci) is a free, open-source (MIT) **local AWS emulator**. It runs in one container and serves the AWS APIs on `http://localhost:4566`, which is the same port as LocalStack (it's designed as a drop-in replacement). The standard `hashicorp/aws` provider talks to it as if it were AWS, so you can **rehearse real deployments** without an account, credentials or a bill.

This repo uses it in three ways:

| What | Command | Catches |
|---|---|---|
| Deploy a **real stack** (`live/dev/storage`, `live/prod/storage`...) to the emulator, unchanged | `make floci-apply STACK=live/prod/storage` | Wiring errors, bad argument combinations, ordering problems, "works in plan, fails in apply" |
| **Integration tests** for modules with real API calls (`tests-floci/`) | `make floci-test` | Things mocks accept but an API rejects; values that don't round-trip |
| **Rehearsal in CI**: apply every stack, re-plan expecting no changes, destroy | `make floci-rehearsal` (CI job `floci`) | Non-idempotent config (perpetual diffs), destroy-order problems |

## Where it fits in the test pyramid

```
              ┌──────────────────────────────┐
              │ Real AWS (sandbox account)   │  fidelity: 100%  · cost: $ · minutes
              ├──────────────────────────────┤
              │ Floci (emulated AWS APIs)    │  fidelity: high for CRUD, low for IAM/behaviour · free · seconds
              ├──────────────────────────────┤
              │ terraform test + mocks       │  fidelity: your logic only · free · milliseconds
              ├──────────────────────────────┤
              │ validate · lint · scan       │  static
              └──────────────────────────────┘
```

Floci **fills the gap** between mocked unit tests (which never call an API) and a real sandbox (slow, costs money, needs credentials). It does **not** replace a final check in real AWS for anything permission-, network- or behaviour-sensitive.

## Quick start

Requirements: Docker, Terraform, `curl`.

```bash
make floci-up                                   # start the emulator (local/compose.yaml) and wait
make floci-apply STACK=live/dev/storage         # deploy the real dev stack to it
make floci-plan  STACK=live/dev/storage         # should print: No changes.
make floci-destroy STACK=live/dev/storage
make floci-test                                 # module integration tests
make floci-down                                 # stop and wipe
```

Floci also ships a web console at `http://localhost:4566/_floci/ui` to inspect what you created, and you can use the AWS CLI against it:

```bash
export AWS_ENDPOINT_URL=http://localhost:4566 AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=eu-south-1
aws s3 ls
aws s3api get-bucket-versioning --bucket acme-platform-dev-logs
```

## How `scripts/floci.py` deploys a real stack unchanged

The goal is to rehearse **the exact code** that will go to AWS, not a copy. The script uses a Terraform feature made for this: **override files**. For the duration of one command it:

1. Writes `floci_override.tf` into the stack directory. Terraform merges it on top of the stack:
   - the `backend` block is **replaced** by a `local` backend under `.floci/state/`, so your real S3 state is never read or written;
   - the `provider "aws"` block gets fake credentials, `endpoints { ... }` for every common service pointing at Floci, path-style S3, and `allowed_account_ids = null` (Floci's account is `000000000000`).
2. Sets `TF_DATA_DIR` to `.floci/tfdata/<stack>`, so the stack's own `.terraform` (configured for the real backend) isn't touched.
3. Passes `-var account_id=000000000000` if the stack declares that variable.
4. Deletes the override file again, even if Terraform fails. It's also git-ignored (`*_override.tf`) as a second safety net.

**Safety by construction:** the script removes `AWS_PROFILE`, session tokens and web-identity variables from Terraform's environment and uses fake credentials. If a request misses the emulator (for example, a service missing from the endpoint list), it reaches real AWS with invalid credentials and **fails authentication**, which is a loud error rather than a deployment.

Using OpenTofu? `TF=tofu make floci-apply`.

## Writing your own config against Floci

For experiments outside this repo's stacks:

```hcl
provider "aws" {
  region                      = "eu-south-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true # bucket in the path, not the hostname

  endpoints {
    s3       = "http://localhost:4566"
    sts      = "http://localhost:4566"
    iam      = "http://localhost:4566"
    dynamodb = "http://localhost:4566"
    sqs      = "http://localhost:4566"
  }
}
```

Every service your config uses needs an `endpoints` entry. Remove the whole block (and the fake credentials) to target real AWS.

### Remote state on the emulator (optional)

You can keep state in an emulated S3 bucket to practise backend workflows (locking, `-migrate-state`). Create the bucket first (`aws s3 mb s3://tfstate`), then point the `s3` backend at Floci with `endpoints = { s3 = "http://localhost:4566" }`, `use_path_style = true`, `skip_credentials_validation = true` and `skip_requesting_account_id = true`. Floci's own Terraform guide uses DynamoDB-based locking for this. Check whether your Floci version supports S3 native locking (`use_lockfile`) before relying on it. For everyday rehearsal, the local backend that `floci.py` uses is simpler.

## Integration tests (`tests-floci/`)

Modules keep two test directories:

| Directory | Provider | Run by | Needs |
|---|---|---|---|
| `tests/` | `mock_provider` | `make test`, every PR | nothing |
| `tests-floci/` | real provider → Floci | `make floci-test`, CI job `floci` | the emulator |

```bash
terraform -chdir=modules/s3-bucket init -test-directory=tests-floci   # installs the setup/ helper module
terraform -chdir=modules/s3-bucket test -test-directory=tests-floci
```

Pass `-test-directory` to `init` as well as to `test`. Without it, `init` only installs helper modules referenced from `tests/`, and the run fails with `Error: Module not installed`.

The test file configures the `aws` provider with Floci endpoints, applies for real, and asserts on values the emulated API returned. Fixtures (a log-target bucket, an OIDC provider) live in `tests-floci/setup/` and are created by a `run` with a `module { source = ... }` block. Everything is destroyed at the end of the file.

## What an emulator can't tell you

Know the limits, or the emulator gives you false confidence:

| Area | Typical gap | Consequence |
|---|---|---|
| **IAM authorization** | Policies are stored but generally not evaluated like real AWS | A missing permission in your CI role won't show up. Test roles in a real sandbox |
| **S3 enforcement** | Block Public Access, bucket policies and auth checks are only partly enforced, and some only with `FLOCI_SERVICES_S3_ENFORCE_AUTH=true` | Don't treat a passing test as proof a bucket is private |
| **Background behaviour** | Lifecycle transitions aren't applied; replication config is stored but objects aren't copied | Test the configuration, not the effect |
| **Service limits and quotas** | Not modelled | Real applies can still hit limits |
| **Networking** | VPC routing, security groups (filtering is off by default), DNS resolution are simplified | Connectivity tests belong in real AWS |
| **Eventual consistency, timings** | Usually instant | Real applies may need retries/`time_sleep` that the emulator never shows |
| **New or niche APIs** | May be missing or partial | The provider fails with a "not implemented"-style error. Check Floci's service docs |

Rule of thumb: **Floci answers "does this configuration deploy and converge?" Real AWS answers "is it secure and does it behave?"**

## Troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `Floci is not reachable at http://localhost:4566` | Container not running, or port taken (e.g. LocalStack) | `make floci-up`; `docker ps`; stop whatever uses 4566 |
| `InvalidClientTokenId` / `UnrecognizedClientException` | A service had no Floci endpoint, so the request went to real AWS with fake credentials (the safety net worked) | Add the service to `SERVICES` in `scripts/floci.py` (or your `endpoints` block) |
| Bucket requests go to `bucket.localhost` | Path-style addressing off | `s3_use_path_style = true` |
| Re-plan after apply shows changes on Floci only | Emulator returns a value differently than AWS (normalization) | Check if real AWS shows the same; if not, it's an emulator quirk. Report it to Floci rather than adding `ignore_changes` |
| `NotImplemented` / 501 errors | API not (yet) emulated | Check Floci's service docs; run that part against a real sandbox |
| Leftover `floci_override.tf` in a stack | Script killed hard | Delete it. It's git-ignored, but `terraform plan` in that directory would target the emulator |

## CI

The `floci` job in [`ci.yml`](../.github/workflows/ci.yml) runs Floci as a **service container**, then `make floci-test` and `make floci-rehearsal`. It needs no secrets and no OIDC role, so it's safe to run for pull requests from forks too. Make it a **required status check**: a stack that can't deploy and converge on the emulator shouldn't reach a real plan review.

Pin the image (`floci/floci:<version>`) once you rely on it, and bump it deliberately like any other dependency.
