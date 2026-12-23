# Architecture

Staging and prod are separate VPCs and separate EKS clusters in `us-east-1`. They share this repository and the same Terraform modules. State is split by key so a staging apply cannot lock or corrupt prod.

```
                     Internet
                         |
                    [ IGW ]
                         |
          +--------------+--------------+
          |         public subnets      |
          |   (ALB / NLB, NAT gateways) |
          +--------------+--------------+
                         |
              NAT (1 in staging, 1 per AZ in prod)
                         |
          +--------------+--------------+
          |        private subnets      |
          |                             |
          |  EKS control plane ENIs     |
          |  system node group          |
          |    CoreDNS, Karpenter,      |
          |    Argo CD, Prometheus      |
          |  Karpenter nodes            |
          |    on-demand + spot pools   |
          |  RDS Postgres (Multi-AZ)    |
          +-----------------------------+

GitHub  -->  Argo CD app-of-apps  -->  platform Applications
                                      (Karpenter, ALB controller,
                                       External Secrets, Prometheus)

Terraform  -->  VPC, EKS, IRSA roles, RDS, Secrets Manager
```

## Traffic

Internet-facing load balancers land in public subnets. The AWS Load Balancer Controller discovers those subnets from `kubernetes.io/role/elb=1`. Internal load balancers use private subnets tagged `kubernetes.io/role/internal-elb=1`.

Workloads run on private subnets. Nodes reach ECR, STS, and package mirrors through NAT. VPC endpoints for ECR/S3/STS are not in this revision; they would cut NAT data processing charges and are the next cost item if egress grows.

RDS sits in the same private subnets. The DB security group only accepts 5432 from the EKS node security group. There is no public RDS endpoint and no CIDR-based allow list.

## Identity

The cluster OIDC provider backs three IRSA roles:

| Role | Service account | Purpose |
|---|---|---|
| `CLUSTER-alb-controller` | `kube-system/aws-load-balancer-controller` | Manage ALBs/NLBs |
| `CLUSTER-external-secrets` | `external-secrets/external-secrets` | Read Secrets Manager under `CLUSTER/*` |
| `CLUSTER-karpenter` | `kube-system/karpenter` | Launch and terminate nodes |

Karpenter nodes use a separate instance role from the managed node group so the two can be rotated independently. Access entries (`EC2_LINUX`) let Karpenter nodes join; we are not maintaining an `aws-auth` ConfigMap.

Secrets encryption uses a customer-managed KMS key. RDS storage and the master secret use a second CMK. Key rotation is on. Deletion window is 30 days.

## Capacity

The managed node group is tainted `CriticalAddonsOnly=true`. It exists so Karpenter, CoreDNS, and Argo CD still have somewhere to run if Karpenter itself is wedged. Desired size is 2 in staging and 3 in prod.

Karpenter owns everything else:

- `on-demand` NodePool, weight 10, consolidation after 5 minutes
- `spot` NodePool, weight 50, taint `capacity=spot`, consolidation after 2 minutes

The shared service chart tolerates the spot taint. Workloads that cannot take interruption must drop that toleration and set a node selector for `capacity=on-demand`.

Spot interruption, rebalance, and instance state-change events go to an SQS queue that the Karpenter controller consumes. Without that queue, spot nodes disappear with less drain time.

## GitOps

Argo CD is installed once with Helm after the API is reachable. After that, `gitops/argocd/app-of-apps/root.yaml` owns the platform Applications. Sync waves:

1. Karpenter, ALB controller, External Secrets
2. kube-prometheus-stack

Application charts are not in this repo. Service teams point their own Argo CD Applications at their repos and use `gitops/charts/service-template` as a dependency or a copy.

Placeholders `CLUSTER_NAME`, `ACCOUNT_ID`, and `VPC_ID` in the Application values must be replaced per cluster before the first sync. Leaving them in place fails closed: IRSA annotations will not match a real role ARN.

## State and apply path

`scripts/bootstrap-state.sh` creates the bucket and lock table. Backend config is in each environment's `backend.tf`. CI validates; it does not apply. Apply is a human step with a reviewed plan.

## Cost trade-offs

| Choice | Staging | Prod | Why |
|---|---|---|---|
| NAT | single | per AZ | A staging AZ outage taking outbound traffic is acceptable. Prod is not. Three NAT gateways are roughly 3x the hourly NAT charge plus data processing. |
| System nodes | 2x m6i.large | 3x m6i.xlarge | Prod add-ons need headroom during a node roll. |
| RDS | db.t4g.medium, 3 day backups, deletion protection off | db.r6g.large, 14 day backups, deletion protection on | Staging is rebuilt more often. Prod snapshots are the recovery path. |
| Flow logs | 30 day retention | 90 day retention | Investigations in prod go back further. Flow logs are not free; we keep ALL traffic because REJECT-only misses exfil. |
| API endpoint | public, CIDR-restricted | public, CIDR-restricted | Private-only API needs a VPN or SSM tunnel for kubectl. Public access stays on; the allow list is required in both stacks and must not be `0.0.0.0/0`. |
| Prometheus retention | 15d / 50Gi | same values today | Long-term metrics belong in remote write, not a bigger PVC. |

Single-NAT staging saves two NAT gateway hours. It also means a NAT AZ failure is a staging incident, which is the point of staging.

## What we did not do

- No service mesh. NetworkPolicy on the shared chart plus security groups is enough until we have a concrete mTLS requirement.
- No cluster autoscaler. Karpenter replaced it.
- No Terraform Cloud. S3 + DynamoDB is enough for two environments and two operators.
- Control plane logs go to CloudWatch. Shipping them to the same Loki/ELK stack as app logs can wait until someone actually queries audit logs more than once a quarter.
