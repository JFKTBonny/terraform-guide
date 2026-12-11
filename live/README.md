# live/

Root stacks. **One directory = one state = one `terraform plan`.**

```
live/
├── bootstrap/        # state bucket + CI identities. Applied by hand, once
├── dev/
│   └── storage/      # state key: dev/storage/terraform.tfstate
└── prod/
    └── storage/      # state key: prod/storage/terraform.tfstate
```

Conventions:

- Path = `live/<environment>/<stack>`; the state key mirrors it: `<environment>/<stack>/terraform.tfstate`.
- Stacks stay **thin**: module calls plus environment-specific inputs. Logic lives in [`modules/`](../modules).
- `dev` and `prod` have the **same structure**; diff them to see every environment difference:

```bash
diff -r live/dev/storage live/prod/storage
```

- CI (`.github/workflows/`) plans any stack whose files, or whose local modules, changed. It applies on merge to `main`, gated by the GitHub Environment named after the `<environment>` path segment.
- `bootstrap` is excluded from CI on purpose ([why](bootstrap/README.md#changing-it-later)).

## Adding a stack

1. Copy an existing stack directory, e.g. `live/dev/storage` → `live/dev/network`.
2. Change the backend `key` to `dev/network/terraform.tfstate`.
3. Replace `main.tf`/`outputs.tf` with the new stack's module calls.
4. `terraform init` and `make lock` to create a lock file for all platforms, then commit `.terraform.lock.hcl`.
5. If the stack manages new AWS services, extend the plan/apply role policies in `live/bootstrap` first.

## Rehearse locally first

Every stack here can be deployed, unchanged, to the Floci local AWS emulator: no account, no state bucket, no bill.

```bash
make floci-up
make floci-apply STACK=live/prod/storage
```

See [docs/18](../docs/18-local-aws-with-floci.md).

## Before your first apply

Replace the placeholders (`123456789012`, `acme`, the region, the state bucket name) everywhere:

```bash
scripts/configure.py --account 210987654321 --namespace myorg --region eu-west-1 --repo myorg/infra
```
