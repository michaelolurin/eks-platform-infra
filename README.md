# eks-platform-infra

Terraform, GitOps manifests, and operational scripts for the EKS platform. Staging and prod share modules; they diverge on NAT layout, node size, RDS class, backup retention, and deletion protection.

Application source does not live here. Service repos own image builds and their Argo CD Applications. This repo owns the VPC, cluster, database, IRSA roles, and the platform add-ons those services depend on.

## Layout

```
terraform/modules/          vpc, eks, rds-postgres
terraform/environments/     staging and prod, separate state keys
gitops/argocd/              app-of-apps root and platform Applications
gitops/platform/            Karpenter, Prometheus, External Secrets
gitops/charts/              shared service Helm chart
scripts/                    state bootstrap, cluster health
docs/                       architecture and upgrade runbook
```

## Prerequisites

- Terraform >= 1.6
- AWS CLI v2
- kubectl, helm 3
- Credentials that can create VPC, EKS, IAM, KMS, RDS, S3, DynamoDB

## Bring-up

```bash
make bootstrap-state

cp terraform/environments/staging/terraform.tfvars.example \
   terraform/environments/staging/terraform.tfvars
# edit public_access_cidrs and any name overrides

make plan ENV=staging
make apply ENV=staging

aws eks update-kubeconfig --name platform-staging --region us-east-1
```

Install Argo CD once the API answers. The upstream Helm chart is fine; pin a version and put the server on the system node group:

```bash
helm repo add argo https://argoproj.github.io/argo-helm
helm upgrade --install argocd argo/argo-cd \
  --namespace argocd --create-namespace \
  --set server.nodeSelector.role=system \
  --set controller.nodeSelector.role=system \
  --set repoServer.nodeSelector.role=system
```

Replace `CLUSTER_NAME`, `ACCOUNT_ID`, and `VPC_ID` in `gitops/argocd/apps/` with the Terraform outputs, then:

```bash
kubectl apply -f gitops/argocd/app-of-apps/root.yaml
./scripts/check-cluster-health.sh
```

Prod is the same sequence with `ENV=prod`. `public_access_cidrs` is required in prod and has no default.

## State

| Environment | State key |
|---|---|
| staging | `staging/terraform.tfstate` |
| prod | `prod/terraform.tfstate` |

Bucket: `olurin-eks-platform-tfstate`. Lock table: `olurin-eks-platform-tflock`. Versioning and default encryption are enabled by the bootstrap script. `*.tfvars` is gitignored; commit only the `.example` files.

RDS master credentials are generated in Terraform and stored in Secrets Manager at `CLUSTER_NAME/rds/postgres`. External Secrets syncs that secret into the cluster. Do not put the password in values files.

## Day-2

```bash
make health
kubectl -n argocd get applications
terraform -chdir=terraform/environments/staging plan
```

Upgrade checklist: `docs/runbooks/eks-upgrade.md`.

Design notes, including why staging uses a single NAT gateway: `docs/architecture.md`.

## CI

Pull requests run:

- `terraform fmt -check` and `terraform validate` for both environments
- Trivy config scan on `terraform/`
- `helm lint` and kubeconform on the shared chart and platform manifests

CI does not apply. A green plan in CI is not a substitute for reading the plan.

## Make targets

```
make bootstrap-state
make fmt
make validate
make plan ENV=staging
make apply ENV=staging
make helm-lint
make health
make ci
```
