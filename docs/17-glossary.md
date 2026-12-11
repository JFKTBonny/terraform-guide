# 17. Glossary

> Looking for where a term is explained in depth? See the [A–Z index](20-index.md).

| Term | Meaning |
|---|---|
| **Action** *(1.14)* | A provider-defined imperative operation (invoke a function, invalidate a cache) run on demand or on resource lifecycle events. Doesn't change state |
| **Address** | The path identifying an object in config/state: `module.app.aws_lb.this["eu"]` |
| **Apply** | Executing a plan against real infrastructure |
| **Backend** | Where state is stored and locked (S3, azurerm, gcs, HCP Terraform...) |
| **Blast radius** | What can break if a change in one stack goes wrong |
| **Check block** *(1.5)* | Non-blocking assertions evaluated every plan/apply |
| **Child module** | A module called by another module |
| **Composition** | A module (often a root stack) that wires several modules together |
| **`const` variable** *(1.15)* | A variable resolvable during `init`, usable in module `source`/`version` |
| **Data source** | A read-only lookup of something Terraform doesn't manage |
| **DAG** | Directed acyclic graph of dependencies Terraform walks during plan/apply |
| **Drift** | Real infrastructure differing from state/config |
| **Emulator (local cloud)** | A local service that answers cloud APIs (e.g. Floci on `localhost:4566`) so you can apply configurations without a real account. See [chapter 18](18-local-aws-with-floci.md) |
| **Dynamic block** | Generates repeated nested blocks from a collection |
| **Ephemeral** *(1.10)* | Values/resources that exist only during a run and are never stored in state or plan |
| **Import** | Bringing an existing object under Terraform's management |
| **Lineage** | Unique ID of a state's history; protects against pushing an unrelated state |
| **List resource** *(1.14)* | A query over existing infrastructure, defined in `.tfquery.hcl`, run by `terraform query` |
| **Lock (state)** | Mutual exclusion so only one operation writes a state at a time |
| **Lock file** | `.terraform.lock.hcl`, which records exact provider versions and checksums |
| **Meta-argument** | Arguments Terraform itself handles on any block: `count`, `for_each`, `depends_on`, `provider`, `lifecycle` |
| **Mock provider** *(1.7)* | A fake provider for tests that returns generated values without calling APIs |
| **Module** | A directory of `.tf` files; every configuration is a module |
| **`moved` block** *(1.1)* | Declares that an object's address changed, so Terraform updates state instead of replacing |
| **OIDC** | OpenID Connect; how CI gets short-lived cloud credentials without stored secrets |
| **Override file** | A file named `override.tf` or `*_override.tf` whose blocks are merged on top of the configuration. Used by `scripts/floci.py` to redirect a stack to the emulator |
| **Plan** | The computed set of actions needed to make reality match config |
| **Provider** | A plugin that talks to an API and defines resources/data sources/functions/actions |
| **Provider function** *(1.8)* | A function shipped by a provider: `provider::aws::arn_parse()` |
| **Refresh** | Reading real objects to update state's view of them |
| **`removed` block** *(1.7)* | Declares an object should leave state, optionally without being destroyed |
| **Replace (`-/+`)** | Destroy and recreate an object (or create-then-destroy with `create_before_destroy`) |
| **Resource** | An object Terraform creates, updates and deletes |
| **Resource identity** *(1.12)* | Structured provider-defined attributes that uniquely identify an object (used for import) |
| **Root module / stack** | The directory where you run Terraform; has backend and provider config; one state |
| **Sensitive** | Redacted in output; still stored in state |
| **Serial** | Counter incremented on every state write |
| **Stacks (HCP Terraform)** | HCP Terraform feature to orchestrate many deployments of a set of components |
| **State** | Terraform's record mapping addresses to real objects and their attributes |
| **`terraform_data`** *(1.4)* | Built-in resource for storing values and triggering replacements |
| **Unknown value** | A value not known until apply ("known after apply") |
| **Workspace (CLI)** | Multiple named states for the same configuration and backend |
| **Write-only argument** *(1.11)* | A resource argument that accepts (ephemeral) values but never stores them |
