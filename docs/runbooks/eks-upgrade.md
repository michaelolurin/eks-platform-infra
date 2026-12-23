# EKS upgrade runbook

Zero-downtime upgrade of the control plane and nodes. Staging first, then prod, with at least one business day between them unless the upgrade is a CVE response.

This cluster runs a managed system node group for add-ons and Karpenter for workloads. Both have to move. Skipping Karpenter AMIs is how you end up with a 1.32 control plane and 1.30 nodes.

## Preconditions

- Current version and target version are adjacent minors. EKS does not support skipping minors.
- `kubectl get nodes` shows every node Ready.
- `kubectl -n argocd get applications` shows Synced/Healthy, or you have accepted the drift.
- PDBs exist on platform add-ons and on services that cannot drop to zero. The shared chart sets `minAvailable: 1`.
- RDS is not in a maintenance window. Control plane upgrades do not touch RDS, but you do not want two changes in the same hour.
- A recent etcd snapshot is not something we take ourselves; EKS owns that. What we do take: confirm the last successful Terraform state version in S3.

```bash
aws eks describe-cluster --name platform-staging --query 'cluster.{version:version,status:status,endpoint:endpoint}'
aws eks describe-addon-versions --kubernetes-version 1.33 --query 'addons[].{name:addonName,versions:addonVersions[0].addonVersion}'
```

Replace `1.33` with the target minor.

## Staging

1. Read the EKS release notes for the target minor. Check removed APIs with `kubectl api-resources` against a staging clone of production manifests, or `pluto` / `kubent` if those are installed.

2. Bump add-on compatibility before the control plane if the vendor requires it. In practice we upgrade:
   - VPC CNI
   - kube-proxy
   - CoreDNS
   - then the control plane

   Managed add-ons, if used later, should be pinned in Terraform. Today CNI/kube-proxy/CoreDNS are the EKS defaults from cluster create; check their versions:

   ```bash
   kubectl -n kube-system get ds aws-node kube-proxy -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.template.spec.containers[0].image}{"\n"}{end}'
   kubectl -n kube-system get deploy coredns -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
   ```

3. Change `cluster_version` in `terraform/environments/staging/terraform.tfvars` and open a plan. The plan should show an in-place cluster update, not a replacement.

   ```bash
   terraform -chdir=terraform/environments/staging plan
   ```

4. Apply during a quiet window. Control plane upgrades typically take 20-40 minutes. The API stays up; expect brief controller restarts.

   ```bash
   terraform -chdir=terraform/environments/staging apply
   aws eks wait cluster-active --name platform-staging
   kubectl get --raw='/readyz?verbose'
   ```

5. Upgrade the system node group. Terraform `aws_eks_node_group` does not automatically roll AMI versions when only the cluster version changes unless the node group version is set. Check:

   ```bash
   aws eks describe-nodegroup --cluster-name platform-staging --nodegroup-name platform-staging-system \
     --query 'nodegroup.{version:version,release:releaseVersion,status:status}'
   ```

   If the node group Kubernetes version lags, update it:

   ```bash
   aws eks update-nodegroup-version \
     --cluster-name platform-staging \
     --nodegroup-name platform-staging-system
   aws eks wait nodegroup-active --cluster-name platform-staging --nodegroup-name platform-staging-system
   ```

   `max_unavailable = 1` is set on the node group. CoreDNS and Karpenter run two replicas on this pool; confirm they reschedule before continuing.

6. Roll Karpenter nodes. EC2NodeClass uses `al2023@latest`, so new nodes pick up a current AMI, but existing nodes stay until expiry or drift. Force a roll:

   ```bash
   kubectl get nodepools,ec2nodeclasses
   kubectl annotate nodepool on-demand karpenter.sh/do-not-disrupt-until-="" --overwrite || true
   # Drain one Karpenter node at a time if you need a faster roll than expiry.
   kubectl get nodes -l capacity=on-demand
   ```

   For a controlled roll, cordon and drain one node, wait for replacement, then continue. Do not drain the system node group and Karpenter nodes at the same time.

7. Run the health script and watch error rates for an hour.

   ```bash
   ./scripts/check-cluster-health.sh
   kubectl -n monitoring get prometheusrule platform-alerts
   ```

## Prod

Same steps with `platform-prod`. Additional constraints:

- `public_access_cidrs` must still include the operator path you are using, or the apply from a laptop will fail after a partial change. Prefer running the apply from the same network path used for kubectl.
- Notify the on-call channel before the control plane apply. This is not a page, but people should know why API latency blips.
- Do not start the prod node group roll until staging has been on the new version through a peak traffic period.
- If the control plane upgrade fails, do not retry in a loop. Collect `aws eks describe-cluster` and the CloudWatch control plane logs under `/aws/eks/platform-prod/cluster`, then open an AWS support case if the cluster is not `ACTIVE`.

## Rollback

EKS control plane upgrades are not reversible. Rollback means:

- Keep workloads compatible with the previous minor until the new control plane is proven (we already required adjacent minors, so n-1 kubelets still work during the node roll).
- If a node AMI is bad, pin `amiSelectorTerms` to a specific AMI ID in the EC2NodeClass and roll nodes again.
- Application rollback is independent: Argo CD can sync the previous Git revision without touching the cluster version.

## After

- Update the Karpenter Helm chart if the release notes require a newer controller for the new Kubernetes minor.
- Confirm `cluster_version` in both environment stacks matches reality.
- Close the change with the health script output attached to the ticket.
