variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes minor version. Keep this one minor behind the latest EKS release unless an upgrade window is scheduled."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for the control plane ENIs and the system node group."
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Expose the Kubernetes API on a public endpoint. Restrict with public_access_cidrs."
  type        = bool
  default     = true
}

variable "public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint. Tighten this in prod."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "system_node_instance_types" {
  description = "Instance types for the managed system node group. Karpenter handles workload capacity."
  type        = list(string)
  default     = ["m6i.large"]
}

variable "system_node_desired" {
  type    = number
  default = 2
}

variable "system_node_min" {
  type    = number
  default = 2
}

variable "system_node_max" {
  type    = number
  default = 4
}

variable "system_node_disk_gb" {
  type    = number
  default = 50
}

variable "enabled_cluster_log_types" {
  description = "Control plane logs shipped to CloudWatch."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "cluster_log_retention_days" {
  type    = number
  default = 90
}

variable "kms_deletion_window_days" {
  type    = number
  default = 30
}

variable "rds_secret_arns" {
  description = "Secrets Manager ARNs the External Secrets Operator is allowed to read. Empty list denies all secret reads."
  type        = list(string)
  default     = []
}

variable "rds_kms_key_arns" {
  description = "KMS keys used to encrypt RDS secrets. Required if those secrets use a CMK."
  type        = list(string)
  default     = []
}

variable "tags" {
  type    = map(string)
  default = {}
}
