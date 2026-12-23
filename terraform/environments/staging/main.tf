locals {
  name = var.cluster_name
}

module "vpc" {
  source = "../../modules/vpc"

  name               = local.name
  cluster_name       = var.cluster_name
  vpc_cidr           = var.vpc_cidr
  az_count           = var.az_count
  single_nat_gateway = var.single_nat_gateway
  enable_flow_logs   = true
}

module "eks" {
  source = "../../modules/eks"

  cluster_name               = var.cluster_name
  cluster_version            = var.cluster_version
  vpc_id                     = module.vpc.vpc_id
  private_subnet_ids         = module.vpc.private_subnet_ids
  endpoint_public_access     = true
  public_access_cidrs        = var.public_access_cidrs
  system_node_instance_types = var.system_node_instance_types
  system_node_desired        = var.system_node_desired
  system_node_min            = 2
  system_node_max            = 4
  cluster_log_retention_days = 30

  # Secret is created by the RDS module under this prefix. Passing the ARN
  # here would cycle: RDS needs the node security group from EKS.
}

module "rds" {
  source = "../../modules/rds-postgres"

  name                        = local.name
  vpc_id                      = module.vpc.vpc_id
  subnet_ids                  = module.vpc.private_subnet_ids
  allowed_security_group_ids  = [module.eks.node_security_group_id]
  instance_class              = var.rds_instance_class
  allocated_storage           = var.rds_allocated_storage
  max_allocated_storage       = 100
  multi_az                    = var.rds_multi_az
  backup_retention_days       = 3
  deletion_protection         = false
  skip_final_snapshot         = true
  secret_name                 = "${var.cluster_name}/rds/postgres"
  secret_recovery_window_days = 0
}
