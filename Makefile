SHELL := /bin/bash
.DEFAULT_GOAL := help

AWS_REGION   ?= us-east-1
STATE_BUCKET ?= olurin-eks-platform-tfstate
LOCK_TABLE   ?= olurin-eks-platform-tflock

.PHONY: help
help:
	@echo "Targets:"
	@echo "  bootstrap-state     Create S3 state bucket and DynamoDB lock table"
	@echo "  fmt                 terraform fmt -recursive"

.PHONY: bootstrap-state
bootstrap-state:
	AWS_REGION=$(AWS_REGION) STATE_BUCKET=$(STATE_BUCKET) LOCK_TABLE=$(LOCK_TABLE) \
		./scripts/bootstrap-state.sh

.PHONY: fmt
fmt:
	terraform fmt -recursive terraform
