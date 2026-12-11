# Local quality gates. `make check` runs what CI runs (minus cloud plans).
SHELL       := /usr/bin/env bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

TF ?= terraform

# Directory discovery (ignores .terraform caches and lab 04 stage snapshots)
TF_DIRS     := $(shell find modules live labs -name '*.tf' -not -path '*/.terraform/*' -not -path '*/stages/*' -exec dirname {} \; | sort -u)
TEST_DIRS   := $(shell find modules labs -name '*.tftest.hcl' -not -path '*/.terraform/*' -exec dirname {} \; | xargs -n1 dirname | sort -u)
MODULE_DIRS := $(shell find modules -mindepth 1 -maxdepth 1 -type d | sort)
STACK_DIRS  := $(shell find live -name backend.tf -not -path '*/.terraform/*' -exec dirname {} \; | sort -u)
LINT_DIRS   := $(MODULE_DIRS) $(STACK_DIRS)
PLATFORMS   := -platform=linux_amd64 -platform=linux_arm64 -platform=darwin_amd64 -platform=darwin_arm64 -platform=windows_amd64

export TF_PLUGIN_CACHE_DIR ?= $(HOME)/.terraform.d/plugin-cache
export TF_IN_AUTOMATION := true

.PHONY: help
help: ## Show targets
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

.PHONY: check
check: fmt-check links validate test lint scan ## Run every local check (what CI runs)

.PHONY: fmt
fmt: ## Format all Terraform files
	$(TF) fmt -recursive

.PHONY: fmt-check
fmt-check: ## Fail if anything is unformatted
	$(TF) fmt -check -diff -recursive

.PHONY: links
links: ## Check every relative Markdown link and #anchor resolves
	python3 scripts/check-links.py

.PHONY: validate
validate: cache ## terraform validate every module, stack and lab
	@for d in $(TF_DIRS); do \
	  echo "==> validate $$d"; \
	  $(TF) -chdir=$$d init -backend=false -input=false >/dev/null; \
	  $(TF) -chdir=$$d validate -no-color; \
	done

.PHONY: test
test: cache ## terraform test every module and lab that has tests
	@for d in $(TEST_DIRS); do \
	  echo "==> test $$d"; \
	  $(TF) -chdir=$$d init -backend=false -input=false >/dev/null; \
	  $(TF) -chdir=$$d test; \
	done

.PHONY: lint
lint: ## tflint modules and stacks (labs contain anti-patterns on purpose)
	@tflint --init --config "$(CURDIR)/.tflint.hcl" >/dev/null
	@for d in $(LINT_DIRS); do \
	  echo "==> tflint $$d"; \
	  tflint --chdir=$$d --config "$(CURDIR)/.tflint.hcl"; \
	done

.PHONY: scan
scan: ## checkov security scan of modules and stacks
	checkov --config-file .checkov.yaml --directory modules --directory live

.PHONY: docs
docs: ## Regenerate module READMEs (inputs/outputs tables)
	@for d in $(MODULE_DIRS); do \
	  echo "==> terraform-docs $$d"; \
	  terraform-docs markdown table --output-file README.md --output-mode inject $$d; \
	done

.PHONY: lock
lock: cache ## Write lock files with checksums for all platforms, for every stack
	@for d in $(STACK_DIRS); do \
	  echo "==> lock $$d"; \
	  $(TF) -chdir=$$d init -backend=false -input=false >/dev/null; \
	  $(TF) -chdir=$$d providers lock $(PLATFORMS); \
	done

.PHONY: stacks
stacks: ## List stacks as CI sees them
	@python3 scripts/changed-stacks.py --all

.PHONY: labs-clean
labs-clean: ## Reset all labs (state, caches, lab 04 back to stage 1)
	find labs \( -name .terraform -o -name '.terraform.lock.hcl' -o -name 'terraform.tfstate*' -o -name tfplan \) -prune -exec rm -rf {} +
	cp labs/04-refactor-with-moved/stages/1-original.tf labs/04-refactor-with-moved/main.tf

.PHONY: clean
clean: labs-clean ## Remove every .terraform directory
	find . -name .terraform -type d -prune -exec rm -rf {} +

# ---------------------------------------------------------------------------
# Floci: local AWS emulator (docs/18-local-aws-with-floci.md)
# ---------------------------------------------------------------------------
FLOCI_COMPOSE  := docker compose -f local/compose.yaml
FLOCI_ENDPOINT ?= http://localhost:4566
FLOCI_TEST_DIRS := $(shell find modules -name '*.tftest.hcl' -path '*/tests-floci/*' -not -path '*/.terraform/*' -exec dirname {} \; | xargs -n1 dirname | sort -u)
STACK ?= live/dev/storage

.PHONY: floci-up
floci-up: ## Start Floci (local AWS on :4566) and wait until it answers
	$(FLOCI_COMPOSE) up -d
	@for i in $$(seq 1 30); do \
	  curl -s -o /dev/null "$(FLOCI_ENDPOINT)/_localstack/health" && { echo "Floci is up at $(FLOCI_ENDPOINT)"; exit 0; }; \
	  sleep 1; \
	done; echo "Floci did not start" >&2; exit 1

.PHONY: floci-down
floci-down: ## Stop Floci and forget local emulator state
	$(FLOCI_COMPOSE) down -v
	rm -rf .floci/state

.PHONY: floci-test
floci-test: cache ## Module integration tests against Floci (tests-floci/)
	@for d in $(FLOCI_TEST_DIRS); do \
	  echo "==> floci test $$d"; \
	  $(TF) -chdir=$$d init -backend=false -input=false -test-directory=tests-floci >/dev/null; \
	  $(TF) -chdir=$$d test -test-directory=tests-floci; \
	done

.PHONY: floci-plan floci-apply floci-destroy
floci-plan: ## Plan a real stack against Floci: make floci-plan STACK=live/prod/storage
	python3 scripts/floci.py plan $(STACK)
floci-apply: ## Apply a real stack to Floci (default STACK=live/dev/storage)
	python3 scripts/floci.py apply $(STACK)
floci-destroy: ## Destroy a stack from Floci
	python3 scripts/floci.py destroy $(STACK)

.PHONY: floci-rehearsal
floci-rehearsal: ## Full rehearsal: apply every stack to Floci, re-plan (expect no changes), destroy
	@for s in $$(python3 scripts/changed-stacks.py --all | python3 -c 'import json,sys; print(" ".join(t["stack"] for t in json.load(sys.stdin)))'); do \
	  echo "==> rehearsal $$s"; \
	  python3 scripts/floci.py apply $$s; \
	  python3 scripts/floci.py plan $$s -- -detailed-exitcode; \
	  python3 scripts/floci.py destroy $$s; \
	done

# ---------------------------------------------------------------------------
# Containers: Docker and Kubernetes labs (docs/19-docker-and-kubernetes.md)
# ---------------------------------------------------------------------------
KIND_CLUSTER ?= tf-lab

.PHONY: docker-lab
docker-lab: ## Apply lab 07 (Docker), smoke-test it, destroy it
	$(TF) -chdir=labs/07-docker init -input=false >/dev/null
	$(TF) -chdir=labs/07-docker apply -auto-approve
	@for i in $$(seq 1 30); do curl -sf localhost:9898/healthz >/dev/null && break; sleep 2; done
	curl -sf -X POST -d 'hello' localhost:9898/cache/smoke >/dev/null
	test "$$(curl -sf localhost:9898/cache/smoke)" = "hello"
	@echo "docker lab OK (web → redis round trip works)"
	$(TF) -chdir=labs/07-docker destroy -auto-approve

.PHONY: kind-up
kind-up: ## Create the kind cluster for lab 08
	kind get clusters | grep -qx $(KIND_CLUSTER) || kind create cluster --name $(KIND_CLUSTER) --config labs/08-kubernetes/kind.yaml --wait 120s

.PHONY: kind-down
kind-down: ## Delete the kind cluster
	kind delete cluster --name $(KIND_CLUSTER)

.PHONY: k8s-lab
k8s-lab: ## Apply lab 08 (Kubernetes + Helm) on kind, verify, destroy
	$(TF) -chdir=labs/08-kubernetes init -input=false >/dev/null
	$(TF) -chdir=labs/08-kubernetes apply -auto-approve -var kube_context=kind-$(KIND_CLUSTER)
	kubectl --context kind-$(KIND_CLUSTER) -n shop rollout status deploy/backend --timeout=120s
	kubectl --context kind-$(KIND_CLUSTER) -n shop rollout status deploy/frontend --timeout=120s
	kubectl --context kind-$(KIND_CLUSTER) -n vendor rollout status deploy/podinfo --timeout=120s
	@echo "--> re-plan must show no changes"
	$(TF) -chdir=labs/08-kubernetes plan -detailed-exitcode -var kube_context=kind-$(KIND_CLUSTER)
	@echo "--> autoscaling: the HPA, not Terraform, owns replicas"
	$(TF) -chdir=labs/08-kubernetes apply -auto-approve -var kube_context=kind-$(KIND_CLUSTER) -var frontend_autoscaling=true
	kubectl --context kind-$(KIND_CLUSTER) -n shop scale deploy/frontend --replicas=4
	$(TF) -chdir=labs/08-kubernetes plan -detailed-exitcode -var kube_context=kind-$(KIND_CLUSTER) -var frontend_autoscaling=true
	$(TF) -chdir=labs/08-kubernetes destroy -auto-approve -var kube_context=kind-$(KIND_CLUSTER) -var frontend_autoscaling=true

.PHONY: cache
cache:
	@mkdir -p "$(TF_PLUGIN_CACHE_DIR)"
