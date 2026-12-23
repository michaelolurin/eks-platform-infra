variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "cluster_name" {
  type    = string
  default = "platform-prod"
}

variable "cluster_version" {
  type    = string
  default = "1.32"
}

variable "vpc_cidr" {
  type    = string
  default = "10.50.0.0/16"
}

variable "az_count" {
  type    = number
  default = 3
}

variable "single_nat_gateway" {
  description = "Must stay false in prod. Per-AZ NAT keeps private subnet egress up during an AZ event."
  type        = bool
  default     = false
}

variable "public_access_cidrs" {
  description = "API server allow list. Prod should be VPN and break-glass CIDRs only."
  type        = list(string)
}

variable "system_node_instance_types" {
  type    = list(string)
  default = ["m6i.xlarge"]
}

variable "system_node_desired" {
  type    = number
  default = 3
}

variable "rds_instance_class" {
  type    = string
  default = "db.r6g.large"
}

variable "rds_allocated_storage" {
  type    = number
  default = 100
}

variable "rds_multi_az" {
  type    = bool
  default = true
}
