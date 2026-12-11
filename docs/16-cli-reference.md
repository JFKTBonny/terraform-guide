# 16. CLI reference

## Everyday

```bash
terraform init                              # providers, modules, backend
terraform init -upgrade                     # newest versions within constraints; updates lock file
terraform init -backend-config=FILE         # partial backend config
terraform init -reconfigure                 # forget current backend config (switch env)
terraform init -migrate-state               # move state to a new backend
terraform init -backend=false               # no backend (CI validate/test)
terraform init -lockfile=readonly           # fail instead of changing the lock file (CI)

terraform fmt -recursive                    # format everything
terraform fmt -check -diff -recursive       # CI: fail if unformatted
terraform validate                          # static validation (after init)
terraform validate -json                    # machine-readable diagnostics

terraform plan                              # preview
terraform plan -out=tfplan                  # save plan (apply exactly this later)
terraform plan -var-file=prod.tfvars -var 'image_tag=1.4.2'
terraform plan -detailed-exitcode           # 0 none, 1 error, 2 changes
terraform plan -refresh-only                # drift only
terraform plan -refresh=false               # skip refresh (fast, blind)
terraform plan -minimal-refresh             # 1.17: refresh only resources with proposed changes
terraform plan -replace=ADDR                # force replacement
terraform plan -target=ADDR                 # restrict scope (emergencies)
terraform plan -destroy                     # preview destroy
terraform plan -generate-config-out=gen.tf  # with import blocks
terraform plan -lock-timeout=5m -parallelism=20
terraform plan -invoke=action.TYPE.NAME     # 1.14: plan an action invocation

terraform apply tfplan                      # apply saved plan
terraform apply -auto-approve               # no prompt (automation only)
terraform apply -invoke=action.TYPE.NAME    # 1.14: run an action
terraform destroy                           # destroy everything in state
```

## Inspecting

```bash
terraform show                              # current state, human-readable
terraform show tfplan                       # saved plan
terraform show -json tfplan | jq            # plan as JSON (policy, scripts)
terraform output [-json | -raw NAME]
terraform console                           # REPL against state
terraform graph | dot -Tsvg > graph.svg
terraform graph -format=mermaid             # 1.16
terraform providers                         # requirement tree
terraform providers schema -json            # every provider schema
terraform version [-json]
terraform query [-generate-config-out=f.tf] # 1.14: run list blocks in *.tfquery.hcl
```

## State

```bash
terraform state list [ADDR_PREFIX]
terraform state show ADDR [-json]           # -json since 1.16
terraform state pull > backup.tfstate
terraform state push FILE                   # dangerous
terraform state mv SRC DST                  # prefer moved blocks
terraform state rm ADDR                     # prefer removed blocks
terraform state replace-provider FROM TO
terraform force-unlock LOCK_ID
terraform import ADDR ID                    # prefer import blocks
```

## Providers and lock file

```bash
terraform providers lock \
  -platform=linux_amd64 -platform=linux_arm64 \
  -platform=darwin_arm64 -platform=darwin_amd64 \
  -platform=windows_amd64
terraform providers mirror ./mirror          # build a local mirror
```

## Testing

```bash
terraform test
terraform test -filter=tests/x.tftest.hcl
terraform test -verbose
terraform test -junit-xml=results.xml
terraform test -parallelism=4                # 1.12
```

## Workspaces

```bash
terraform workspace list [-json]             # -json since 1.16
terraform workspace show
terraform workspace new NAME
terraform workspace select -or-create NAME
terraform workspace delete NAME
```

## Global options

```bash
terraform -chdir=live/prod/network plan      # run as if in that directory
terraform -help / terraform plan -help
```

## Environment variables

| Variable | Effect |
|---|---|
| `TF_LOG`, `TF_LOG_PATH`, `TF_LOG_CORE`, `TF_LOG_PROVIDER` | Logging |
| `TF_VAR_<name>` | Set a root variable |
| `TF_CLI_ARGS`, `TF_CLI_ARGS_<command>` | Extra default arguments (`TF_CLI_ARGS_plan="-lock-timeout=5m"`) |
| `TF_INPUT=false` | Never prompt |
| `TF_IN_AUTOMATION=true` | Automation-friendly output |
| `TF_DATA_DIR` | Location of `.terraform` |
| `TF_PLUGIN_CACHE_DIR` | Shared provider cache |
| `TF_CLI_CONFIG_FILE` | Alternate `.terraformrc` (mirrors, credentials) |
| `TF_WORKSPACE` | Select workspace non-interactively |
| `TF_REGISTRY_CLIENT_TIMEOUT` | Registry timeout (seconds) |

## Exit codes

| Command | 0 | 1 | 2 |
|---|---|---|---|
| `plan -detailed-exitcode` | no changes | error | changes present |
| everything else | success | error | n/a |

## jq recipes for plans

```bash
# Every resource with a non-no-op action
terraform show -json tfplan | jq -r '.resource_changes[] | select(.change.actions != ["no-op"]) | "\(.change.actions | join(",")) \(.address)"'

# Only deletes and replacements
terraform show -json tfplan | jq -r '.resource_changes[] | select(.change.actions | index("delete")) | .address'

# Count by action
terraform show -json tfplan | jq '[.resource_changes[].change.actions | join(",")] | group_by(.) | map({(.[0]): length}) | add'
```
