# Lab 06: `sensitive` vs `ephemeral`

**Goal:** see with your own eyes which values end up in state. This is the most important security fact about Terraform.

> Needs network access once, to download the `random` provider. No cloud account.

## Steps

```bash
terraform init
terraform apply -auto-approve
```

Note the output: `stored_password = <sensitive>`. Terraform hides it on screen. Now look at what's on disk:

```bash
# 1. The sensitive random_password result: in state, in plain text
jq -r '.resources[] | select(.type == "random_password") | .instances[0].attributes.result' terraform.tfstate

# 2. The sensitive variable that reached terraform_data: in state, in plain text
jq -r '.resources[] | select(.type == "terraform_data") | .instances[0].attributes.input.value' terraform.tfstate

# 3. The ephemeral password and ephemeral variable: nowhere
grep -c "tok-lab-0000" terraform.tfstate     # → 0
jq '[.resources[] | select(.mode == "ephemeral")] | length' terraform.tfstate   # → 0
```

And the CLI will happily print a sensitive output if asked directly:

```bash
terraform output -raw stored_password
```

## What to take away

| | Hidden in CLI output | Stored in state / plan files |
|---|---|---|
| `sensitive = true` | ✅ | ⚠️ **yes, plain text** |
| `ephemeral` resource / variable | ✅ | ✅ **never** |

- `sensitive` protects screens and CI logs. It does **not** protect state.
- Anyone who can read state can read every secret in it. Lock state down ([docs/05](../../docs/05-state-and-backends.md#state-security-checklist)).
- For real secrets use cloud-managed secrets, or ephemeral values with **write-only** arguments ([docs/09](../../docs/09-security.md#strategy-2-ephemeral-values--write-only-arguments-110--111)).

## Challenges

Worked, verified answers: [SOLUTIONS.md](../SOLUTIONS.md#lab-06-sensitive-vs-ephemeral).

1. Uncomment the `terraform_data.leak` block and run `terraform plan`. Read the error.
2. Run `terraform plan -out=tfplan`, then `unzip -p tfplan | grep -ac sk-lab` (or `terraform show -json tfplan | grep -o 'sk-lab[^"]*'`). Plan files contain secrets too: a saved plan is a zip holding the config, the prior state and the planned values. (Plain `strings tfplan` finds nothing because the zip is compressed. Don't let that fool you into thinking a plan is safe to share.)
3. Change `random_password.stored` length to 32 and plan. Why is it replaced, while the ephemeral one is "regenerated" every run without any plan change?
4. Try `terraform console` → `nonsensitive(random_password.stored.result)`. When (if ever) is `nonsensitive()` appropriate?
