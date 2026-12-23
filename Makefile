SHELL := /bin/bash
.DEFAULT_GOAL := help

AWS_REGION     ?= us-east-1
STATE_BUCKET   ?= olurin-eks-platform-tfstate
LOCK_TABLE     ?= olurin-eks-platform-tflock
ENV            ?= staging
TF_DIR         := terraform/environments/$(ENV)

.PHONY: help
help:
	@echo "Targets:"
	@echo "  bootstrap-state     Create S3 state bucket and DynamoDB lock table"
	@echo "  fmt                 terraform fmt -recursive"
	@echo "  validate            terraform validate for staging and prod (backend disabled)"
	@echo "  plan                terraform plan for ENV=$(ENV)"
	@echo "  apply               terraform apply for ENV=$(ENV)"
	@echo "  helm-lint           helm lint gitops/charts/service-template"
	@echo "  health              Run cluster health checks against current kube context"
	@echo "  ci                  fmt check, validate, helm lint"

.PHONY: bootstrap-state
bootstrap-state:
	AWS_REGION=$(AWS_REGION) STATE_BUCKET=$(STATE_BUCKET) LOCK_TABLE=$(LOCK_TABLE) \
		./scripts/bootstrap-state.sh

.PHONY: fmt
fmt:
	terraform fmt -recursive terraform

.PHONY: validate
validate:
	@for env in staging prod; do \
		echo "==> validate $$env"; \
		terraform -chdir=terraform/environments/$$env init -backend=false -input=false >/dev/null; \
		if [ ! -f terraform/environments/$$env/terraform.tfvars ]; then \
			cp terraform/environments/$$env/terraform.tfvars.example terraform/environments/$$env/terraform.tfvars; \
		fi; \
		terraform -chdir=terraform/environments/$$env validate; \
	done

.PHONY: plan
plan:
	terraform -chdir=$(TF_DIR) init -input=false
	terraform -chdir=$(TF_DIR) plan -out=tfplan

.PHONY: apply
apply:
	terraform -chdir=$(TF_DIR) apply tfplan

.PHONY: helm-lint
helm-lint:
	helm lint gitops/charts/service-template

.PHONY: health
health:
	./scripts/check-cluster-health.sh

.PHONY: ci
ci:
	terraform fmt -check -recursive terraform
	$(MAKE) validate
	$(MAKE) helm-lint
