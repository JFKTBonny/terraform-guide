# 20. Index (A–Z)

Find a term, block, command or error and go straight to the section that explains it. The **bold** link is the main explanation; the others are related sections. For definitions in one line, see the [glossary](17-glossary.md). For CLI flags, see the [CLI reference](16-cli-reference.md).

[A](#a) · [B](#b) · [C](#c) · [D](#d) · [E](#e) · [F](#f) · [G](#g) · [H](#h) · [I](#i) · [J](#j) · [K](#k) · [L](#l) · [M](#m) · [N](#n) · [O](#o) · [P](#p) · [R](#r) · [S](#s) · [T](#t) · [U](#u) · [V](#v) · [W](#w) · [Y](#y)

---

### A

- **AccessDenied / UnauthorizedOperation**: [**troubleshooting**](11-troubleshooting.md#accessdenied--unauthorizedoperation)
- **Actions** (`action` blocks, 1.14): [**instead of provisioners**](12-patterns-and-anti-patterns.md#running-something-after-a-change-actions-114-instead-of-provisioners) · [timeline](15-whats-new.md#timeline)
- **Addresses** (`module.x.aws_y.z["k"]`): [**core concepts**](01-core-concepts.md#addresses)
- **"Already exists" errors**: [**troubleshooting**](11-troubleshooting.md#already-exists-eg-bucketalreadyownedbyyou-entityalreadyexists) · [import blocks](06-refactoring-and-import.md#import-blocks)
- **Anti-patterns**: [**general**](12-patterns-and-anti-patterns.md#anti-patterns) · [refactoring](06-refactoring-and-import.md#anti-patterns)
- **Apply failed halfway**: [**incidents**](10-operations.md#apply-failed-halfway)
- **Atlantis, Spacelift, env0, HCP runs**: [**alternatives to DIY CI**](08-cicd-github-actions.md#alternatives-to-diy) · [orchestrators](03-project-structure.md#option-d-orchestrators)
- **AWS provider**: [**provider notes**](13-providers.md#aws-hashicorpaws-6x) · [multi-region](13-providers.md#multi-region-6x) · [multi-account](13-providers.md#multi-account) · [OIDC in CI](08-cicd-github-actions.md#aws)
- **Azure provider (azurerm)**: [**provider notes**](13-providers.md#azure-hashicorpazurerm-4x) · [backend](05-state-and-backends.md#azure-storage) · [OIDC in CI](08-cicd-github-actions.md#azure)

### B

- **Backends**: [**overview**](05-state-and-backends.md#backends) · [requirements](05-state-and-backends.md#requirements-for-any-team-backend) · [S3](05-state-and-backends.md#aws-s3-with-native-locking) · [partial configuration](05-state-and-backends.md#partial-configuration) · [migrating](05-state-and-backends.md#migrating-state-between-backends) · [cheat sheet](../CHEATSHEET.md#s3-backend)
- **Backend configuration changed**: [**troubleshooting**](11-troubleshooting.md#backend-configuration-changed)
- **Blast radius / splitting state**: [**splitting state**](03-project-structure.md#splitting-state) · [too big](03-project-structure.md#signs-a-state-is-too-big) · [too small](03-project-structure.md#signs-states-are-too-small)
- **Bootstrapping** (state bucket chicken-and-egg): [**project structure**](03-project-structure.md#bootstrapping-the-chicken-and-the-egg) · [`live/bootstrap`](../live/bootstrap)

### C

- **`check` blocks**: [**testing and policy**](07-testing-and-policy.md#check-blocks-non-blocking-assertions-15) · [lab 03](../labs/03-validation)
- **Checkov, Trivy (security scanning)**: [**security scanning**](07-testing-and-policy.md#security-scanning) · [misconfiguration scanning](09-security.md#misconfiguration-scanning)
- **CIDR math (`cidrsubnet`)**: [**recipes**](02-language.md#recipes) · [lab 01](../labs/01-expressions) · [lab 05](../labs/05-testing)
- **CI/CD**: [**the flow**](08-cicd-github-actions.md#the-flow) · [gating applies](08-cicd-github-actions.md#gating-applies-with-github-environments) · [which plan gets applied](08-cicd-github-actions.md#plan--apply-which-plan-gets-applied) · [monorepos](08-cicd-github-actions.md#monorepos-plan-only-what-changed) · [hardening](08-cicd-github-actions.md#hardening-github-actions)
- **`cloud` block / HCP Terraform**: [**backend**](05-state-and-backends.md#hcp-terraform--terraform-enterprise) · [policy sets](07-testing-and-policy.md#hcp-terraform-sentinel-or-opa-policy-sets) · [vs OpenTofu](14-opentofu.md#terraform-only-features-selection)
- **Composition (modules)**: [**composition patterns**](04-modules.md#composition-patterns) · [dependency inversion](04-modules.md#dependency-inversion)
- **Conditionals**: [**expressions**](02-language.md#conditionals) · [inconsistent result types](11-troubleshooting.md#inconsistent-conditional-result-types)
- **`const` variables**: [**sensitive, ephemeral, const**](02-language.md#sensitive-ephemeral-const-what-each-really-does)
- **Cost**: [**cost awareness**](10-operations.md#cost-awareness)
- **`count`**: [**`for_each` vs `count`**](02-language.md#for_each-vs-count) · [unknown count error](11-troubleshooting.md#invalid-count-argument--cannot-be-determined-until-apply) · [`count` → `for_each`](06-refactoring-and-import.md#count--for_each)
- **`create_before_destroy`**: [**lifecycle**](01-core-concepts.md#lifecycle-meta-arguments) · [rename without downtime](06-refactoring-and-import.md#playbook-rename-without-downtime)
- **Credentials**: [**OIDC in CI**](08-cicd-github-actions.md#authentication-oidc-never-static-keys) · [humans](09-security.md#humans) · [`modules/github-oidc-role`](../modules/github-oidc-role)
- **Cross-stack data**: [**sharing data between stacks**](03-project-structure.md#sharing-data-between-stacks) · [publishing contracts](12-patterns-and-anti-patterns.md#publishing-contracts-between-stacks)
- **Cycle error**: [**troubleshooting**](11-troubleshooting.md#cycle-a--b--a)

### D

- **Data sources**: [**resources, data sources and the rest**](01-core-concepts.md#resources-data-sources-and-the-rest) · [reading secrets](09-security.md#strategy-3-read-secrets-with-data-sources-acceptable)
- **Debugging (`TF_LOG`)**: [**debugging toolkit**](11-troubleshooting.md#debugging-toolkit) · [cheat sheet](../CHEATSHEET.md#debug) · [env vars](16-cli-reference.md#environment-variables)
- **Dependency graph / `depends_on`**: [**the graph**](01-core-concepts.md#the-dependency-graph) · [`depends_on`](02-language.md#depends_on-provider-lifecycle)
- **Destroy problems**: [**troubleshooting**](11-troubleshooting.md#destroy-problems) · [unwanted destroy in a plan](10-operations.md#something-is-being-destroyed-that-shouldnt-be)
- **Disaster recovery (state)**: [**state and backends**](05-state-and-backends.md#disaster-recovery) · [state problems](11-troubleshooting.md#state-problems)
- **Docker provider**: [**the Docker provider**](19-docker-and-kubernetes.md#the-docker-provider) · [gotchas](19-docker-and-kubernetes.md#docker-gotchas) · [lab 07](../labs/07-docker)
- **Drift**: [**detect and respond**](10-operations.md#drift) · [Kubernetes field ownership](19-docker-and-kubernetes.md#drift-and-field-ownership) · [`drift.yml`](../.github/workflows/drift.yml)
- **`dynamic` blocks**: [**language**](02-language.md#dynamic-blocks) · [optional nested block](12-patterns-and-anti-patterns.md#optional-nested-block-from-an-optional-object)

### E

- **Emergency changes**: [**incidents**](10-operations.md#emergency-change-needed-now)
- **Environments** (directories vs workspaces vs tfvars): [**comparison**](03-project-structure.md#environments-directories-vs-workspaces-vs-tfvars) · [environment profiles](12-patterns-and-anti-patterns.md#environment-profiles)
- **Environment variables (`TF_*`)**: [**CLI reference**](16-cli-reference.md#environment-variables) · [in CI](08-cicd-github-actions.md#useful-ci-environment)
- **Ephemeral values / resources** (1.10): [**sensitive, ephemeral, const**](02-language.md#sensitive-ephemeral-const-what-each-really-does) · [secrets strategy 2](09-security.md#strategy-2-ephemeral-values--write-only-arguments-110--111) · [lab 06](../labs/06-sensitive-vs-ephemeral)
- **Exit codes (`-detailed-exitcode`)**: [**CLI reference**](16-cli-reference.md#exit-codes)
- **`expect_failures`**: [**anatomy**](07-testing-and-policy.md#anatomy) · [not produced](11-troubleshooting.md#expect_failures-test-fails-with-expected-failure-was-not-produced)

### F

- **Feature toggles**: [**patterns**](12-patterns-and-anti-patterns.md#feature-toggles-that-leave-no-trace)
- **File layout**: [**inside a module or stack**](03-project-structure.md#file-layout-inside-a-module-or-stack) · [files and blocks](02-language.md#files-and-blocks)
- **Floci (local AWS emulator)**: [**quick start**](18-local-aws-with-floci.md#quick-start) · [limits](18-local-aws-with-floci.md#what-an-emulator-cant-tell-you) · [cheat sheet](../CHEATSHEET.md#local-aws-floci)
- **`for` expressions**: [**language**](02-language.md#for-expressions) · [lab 01](../labs/01-expressions)
- **`for_each`**: [**vs `count`**](02-language.md#for_each-vs-count) · [flattening nested data](02-language.md#flattening-nested-data-for-for_each) · [unknown keys error](11-troubleshooting.md#invalid-for_each-argument--depends-on-resource-attributes-that-cannot-be-determined-until-apply) · [on modules](04-modules.md#module-for_each) · [lab 02](../labs/02-for-each)
- **Formatting and style**: [**style conventions**](02-language.md#style-conventions)
- **Functions**: [**worth knowing cold**](02-language.md#functions-worth-knowing-cold) · [recipes](02-language.md#recipes) · [provider-defined](02-language.md#provider-defined-functions-18)

### G

- **GitHub Actions**: [**CI/CD chapter**](08-cicd-github-actions.md#the-flow) · [workflows in this repo](08-cicd-github-actions.md#workflow-files-in-this-repo) · [posting plans to PRs](08-cicd-github-actions.md#posting-plans-to-prs)
- **GitHub provider**: [**provider notes**](13-providers.md#github-integrationsgithub)
- **Google Cloud provider**: [**provider notes**](13-providers.md#google-cloud-hashicorpgoogle) · [backend](05-state-and-backends.md#google-cloud-storage) · [OIDC in CI](08-cicd-github-actions.md#google-cloud)
- **Guardrails**: [**layers of "this can't happen"**](09-security.md#guardrails-layers-of-this-cant-happen)

### H

- **Helm provider**: [**the Helm provider**](19-docker-and-kubernetes.md#the-helm-provider) · [v3 syntax](19-docker-and-kubernetes.md#syntax-v3) · [lab 08](../labs/08-kubernetes)

### I

- **`ignore_changes`**: [**lifecycle**](01-core-concepts.md#lifecycle-meta-arguments) · [perpetual diffs](11-troubleshooting.md#perpetual-diff-plan-always-shows-the-same-change)
- **`import` blocks** (1.5): [**import blocks**](06-refactoring-and-import.md#import-blocks) · [generate config](06-refactoring-and-import.md#generate-the-configuration) · [bulk with `for_each`](06-refactoring-and-import.md#bulk-import-with-for_each-17) · [by identity](06-refactoring-and-import.md#import-by-identity-112) · [inside modules (1.16)](06-refactoring-and-import.md#import-blocks-inside-modules-116) · [adopt click-ops](06-refactoring-and-import.md#playbook-adopt-click-ops-infrastructure)
- **Init problems**: [**troubleshooting**](11-troubleshooting.md#init-problems)
- **Integration tests**: [**testing**](07-testing-and-policy.md#integration-tests) · [against Floci](18-local-aws-with-floci.md#integration-tests-tests-floci)

### J

- **jq recipes for plans**: [**CLI reference**](16-cli-reference.md#jq-recipes-for-plans)

### K

- **Kubernetes provider**: [**the Kubernetes provider**](19-docker-and-kubernetes.md#the-kubernetes-provider) · [when to use which tool](19-docker-and-kubernetes.md#when-to-use-which) · [`kubernetes_manifest`](19-docker-and-kubernetes.md#custom-resources-kubernetes_manifest) · [gotchas](19-docker-and-kubernetes.md#kubernetes-gotchas) · [`modules/k8s-app`](../modules/k8s-app)

### L

- **Learning path / skills matrix**: [**chapter 0**](00-learning-path.md#skills-matrix)
- **Least privilege**: [**identities**](09-security.md#identities-and-least-privilege) · [scoping state access](09-security.md#scoping-state-access-aws-example)
- **`lifecycle`**: [**meta-arguments**](01-core-concepts.md#lifecycle-meta-arguments) · [language](02-language.md#depends_on-provider-lifecycle)
- **Linting (TFLint)**: [**testing and policy**](07-testing-and-policy.md#linting-with-tflint)
- **Lock file (`.terraform.lock.hcl`)**: [**providers and lock file**](16-cli-reference.md#providers-and-lock-file) · [across platforms](08-cicd-github-actions.md#lock-file-across-platforms) · [inconsistent lock file](11-troubleshooting.md#error-inconsistent-dependency-lock-file) · [checksum mismatch](11-troubleshooting.md#the-cached-package--does-not-match-any-of-the-checksums-recorded-in-the-dependency-lock-file)
- **Locking (state)**: [**locking**](05-state-and-backends.md#locking) · [error acquiring the lock](11-troubleshooting.md#error-acquiring-the-state-lock) · [lock stuck](10-operations.md#lock-stuck)
- **Locals**: [**language**](02-language.md#locals)

### M

- **Meta-arguments**: [**language**](02-language.md#meta-arguments) · [cheat sheet](../CHEATSHEET.md#meta-arguments)
- **Mocks (`mock_provider`, 1.7)**: [**unit tests with mocks**](07-testing-and-policy.md#unit-tests-with-mocks-17-no-cloud-no-credentials) · [overrides](07-testing-and-policy.md#overrides-replace-one-thing-keep-the-rest-real) · [mocked values break logic](11-troubleshooting.md#mocked-values-break-logic-eg-invalid-json-for-a-policy)
- **Modules**: [**when to write one**](04-modules.md#when-to-write-a-module) · [interface design](04-modules.md#designing-the-interface) · [sources and versioning](04-modules.md#sources-and-versioning) · [evolving without breaking callers](04-modules.md#evolving-a-module-without-breaking-callers) · [releasing](04-modules.md#releasing) · [review checklist](04-modules.md#module-review-checklist)
- **"Module not installed"**: [**troubleshooting**](11-troubleshooting.md#error-module-not-installed)
- **Monorepo vs polyrepo**: [**repository layouts**](03-project-structure.md#repository-layouts)
- **`moved` blocks** (1.1): [**moved blocks**](06-refactoring-and-import.md#moved-blocks) · [rules and tips](06-refactoring-and-import.md#rules-and-tips) · [lab 04](../labs/04-refactor-with-moved) · [solutions](../labs/SOLUTIONS.md#lab-04-refactor-with-moved)
- **Multi-account / multi-region**: [**AWS multi-account**](13-providers.md#multi-account) · [multi-region](13-providers.md#multi-region-6x)

### N

- **Naming**: [**conventions**](03-project-structure.md#naming-conventions) · [`modules/naming`](../modules/naming)
- **`null` / `nullable`**: [**language**](02-language.md#null-nullable-and-defaults)

### O

- **OIDC**: [**CI authentication**](08-cicd-github-actions.md#authentication-oidc-never-static-keys) · [`modules/github-oidc-role`](../modules/github-oidc-role)
- **OPA / Conftest**: [**policy as code**](07-testing-and-policy.md#opa--conftest-vendor-neutral)
- **OpenTofu**: [**when the differences matter**](14-opentofu.md#when-the-differences-matter) · [OpenTofu-only features](14-opentofu.md#opentofu-only-features-selection) · [migrating](14-opentofu.md#migrating-terraform--opentofu) · [version-agnostic tips](14-opentofu.md#version-agnostic-writing-tips)
- **`optional()`** (1.3): [**types**](02-language.md#optional-13-the-most-useful-type-feature)
- **Outputs**: [**language**](02-language.md#outputs) · [module outputs](04-modules.md#outputs)

### P

- **Performance at scale**: [**operations**](10-operations.md#performance-at-scale) · [CI speed](08-cicd-github-actions.md#speed)
- **Perpetual diff**: [**troubleshooting**](11-troubleshooting.md#perpetual-diff-plan-always-shows-the-same-change)
- **Plan** (what it really does): [**core concepts**](01-core-concepts.md#what-plan-actually-does) · [plan symbols](../CHEATSHEET.md#plan-symbols) · [plan problems](11-troubleshooting.md#plan-problems) · [unexpected replace](11-troubleshooting.md#plan-wants-to-replace-something-you-didnt-touch)
- **Plan files contain secrets**: [**lab 06 solution**](../labs/SOLUTIONS.md#lab-06-sensitive-vs-ephemeral) · [secrets: never](09-security.md#never)
- **Policy as code** (Sentinel, OPA, Terraform Policy 1.17): [**on plans**](07-testing-and-policy.md#policy-as-code-on-plans) · [Terraform Policy](07-testing-and-policy.md#terraform-policy-ga-in-117)
- **Postconditions / preconditions**: [**preconditions**](07-testing-and-policy.md#preconditions-assumptions-about-inputs-or-the-environment) · [postconditions](07-testing-and-policy.md#postconditions-guarantees-about-results) · [lab 03](../labs/03-validation)
- **PR review checklist**: [**patterns chapter**](12-patterns-and-anti-patterns.md#pr-review-checklist)
- **pre-commit**: [**testing and policy**](07-testing-and-policy.md#pre-commit)
- **`prevent_destroy`**: [**lifecycle**](01-core-concepts.md#lifecycle-meta-arguments) · [cannot be destroyed](11-troubleshooting.md#instance-cannot-be-destroyed--lifecycleprevent_destroy)
- **Providers**: [**how they work**](01-core-concepts.md#providers) · [in modules](04-modules.md#providers-in-modules) · [upgrading](10-operations.md#upgrading-providers) · [major upgrades](10-operations.md#major-eg-aws-5--6) · ["provider configuration not present"](11-troubleshooting.md#provider-configuration-not-present) · [utility providers](13-providers.md#utility-providers-worth-knowing)
- **"Provider produced inconsistent result"**: [**troubleshooting**](11-troubleshooting.md#error-provider-produced-inconsistent-final-plan--inconsistent-result-after-apply)
- **Provisioners**: [**use actions instead**](12-patterns-and-anti-patterns.md#running-something-after-a-change-actions-114-instead-of-provisioners)

### R

- **References**: [**expressions**](02-language.md#references) · [undeclared resource / unsupported attribute](11-troubleshooting.md#reference-to-undeclared-resource--unsupported-attribute)
- **Refactoring playbooks**: [**playbooks**](06-refactoring-and-import.md#playbooks) · [split a stack](06-refactoring-and-import.md#playbook-split-a-stack-in-two) · [merge stacks](06-refactoring-and-import.md#playbook-merge-two-stacks) · [resource type rename](06-refactoring-and-import.md#playbook-provider-resource-type-rename)
- **`removed` blocks** (1.7): [**removed blocks**](06-refactoring-and-import.md#removed-blocks) · [keep the object](06-refactoring-and-import.md#stop-managing-keep-the-object)
- **`replace_triggered_by` / forcing replacement**: [**triggering replacement on purpose**](12-patterns-and-anti-patterns.md#triggering-replacement-on-purpose)
- **Repo layouts**: [**options A–D**](03-project-structure.md#repository-layouts)
- **Runbook template**: [**operations**](10-operations.md#operational-runbook-template)

### S

- **Secrets**: [**strategies**](09-security.md#secrets) · [what `sensitive` does and doesn't do](09-security.md#what-sensitive-does-and-doesnt-do) · [never](09-security.md#never) · [lab 06](../labs/06-sensitive-vs-ephemeral)
- **Security review checklist**: [**security**](09-security.md#security-review-checklist)
- **`sensitive`**: [**sensitive, ephemeral, const**](02-language.md#sensitive-ephemeral-const-what-each-really-does)
- **Splat (`[*]`)**: [**expressions**](02-language.md#splat)
- **State**: [**in depth**](01-core-concepts.md#state-in-a-bit-more-depth) · [reading safely](05-state-and-backends.md#reading-state-safely) · [modifying](05-state-and-backends.md#modifying-state) · [security checklist](05-state-and-backends.md#state-security-checklist) · [key naming](05-state-and-backends.md#key-naming) · [CLI commands](16-cli-reference.md#state) · [config-driven ops](../CHEATSHEET.md#state-operations-config-driven)
- **State encryption (OpenTofu)**: [**example**](14-opentofu.md#state-encryption-example)
- **Strings and templates (heredoc, `%{}`)**: [**language**](02-language.md#strings-and-templates)
- **Supply chain**: [**security**](09-security.md#supply-chain) · [hardening GitHub Actions](08-cicd-github-actions.md#hardening-github-actions)

### T

- **Tagging**: [**project structure**](03-project-structure.md#tagging)
- **`terraform query`** (1.14): [**discovering infrastructure**](06-refactoring-and-import.md#discovering-infrastructure-with-terraform-query-114)
- **`terraform test`** (1.6): [**terraform test**](07-testing-and-policy.md#terraform-test-16) · [what to test](07-testing-and-policy.md#what-to-test-in-a-module) · [useful options](07-testing-and-policy.md#useful-options) · [testing problems](11-troubleshooting.md#testing-problems) · [lab 05](../labs/05-testing) · [cheat sheet](../CHEATSHEET.md#testing)
- **`terraform_remote_state`**: [**sharing data between stacks**](03-project-structure.md#sharing-data-between-stacks)
- **Test pyramid**: [**testing and policy**](07-testing-and-policy.md#the-test-pyramid-for-terraform) · [with Floci](18-local-aws-with-floci.md#where-it-fits-in-the-test-pyramid)
- **Thin root stacks**: [**patterns**](12-patterns-and-anti-patterns.md#thin-root-stacks)
- **Throttling / timeouts**: [**throttling**](11-troubleshooting.md#throttling-rate-exceeded-toomanyrequests) · [timeouts](11-troubleshooting.md#timeouts)
- **Types and conversion**: [**types**](02-language.md#types) · [conversion](02-language.md#type-conversion)

### U

- **Unknown values ("known after apply")**: [**core concepts**](01-core-concepts.md#known-and-unknown-values)
- **Upgrading Terraform**: [**operations**](10-operations.md#upgrading-terraform) · [version policy](10-operations.md#version-policy) · [spotting legacy code](15-whats-new.md#spotting-legacy-code)

### V

- **Validation (variables)**: [**language**](02-language.md#validation) · [contracts in code](07-testing-and-policy.md#input-validation) · [lab 03](../labs/03-validation)
- **Variables, precedence**: [**where values come from**](02-language.md#where-values-come-from-lowest--highest-precedence) · [module inputs](04-modules.md#inputs) · [`-var` replaces whole maps](../labs/SOLUTIONS.md#lab-01-expressions)
- **Version constraints (`~>`)**: [**cheat sheet**](04-modules.md#version-constraint-cheat-sheet) · [minimum versions per feature](15-whats-new.md#minimum-version-recommendations)
- **Versions, what's new**: [**timeline 1.0 → 1.17**](15-whats-new.md#timeline)

### W

- **Workspaces (CLI)**: [**core concepts**](01-core-concepts.md#workspaces-cli) · [vs directories](03-project-structure.md#environments-directories-vs-workspaces-vs-tfvars) · [commands](16-cli-reference.md#workspaces)
- **Write-only arguments** (1.11): [**secrets strategy 2**](09-security.md#strategy-2-ephemeral-values--write-only-arguments-110--111)

### Y

- **YAML-driven configuration**: [**patterns**](12-patterns-and-anti-patterns.md#data-driven-configuration-with-yaml) · [recipes](02-language.md#recipes)
