variable "name" {
  description = "Identifier prefix. The instance identifier is this value plus -postgres."
  type        = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for the DB subnet group. Span at least two AZs."
  type        = list(string)
}

variable "allowed_security_group_ids" {
  description = "Security groups allowed to reach Postgres. Pass the EKS node SG, not a CIDR."
  type        = list(string)
}

variable "engine_version" {
  type    = string
  default = "16.8"
}

variable "instance_class" {
  type    = string
  default = "db.t4g.medium"
}

variable "allocated_storage" {
  type    = number
  default = 50
}

variable "max_allocated_storage" {
  description = "Storage autoscaling ceiling. Set equal to allocated_storage to disable."
  type        = number
  default     = 200
}

variable "multi_az" {
  type    = bool
  default = true
}

variable "database_name" {
  type    = string
  default = "app"
}

variable "master_username" {
  type    = string
  default = "platform_admin"
}

variable "backup_retention_days" {
  type    = number
  default = 7
}

variable "deletion_protection" {
  type    = bool
  default = true
}

variable "skip_final_snapshot" {
  type    = bool
  default = false
}

variable "performance_insights" {
  type    = bool
  default = true
}

variable "secret_name" {
  description = "Secrets Manager secret name. Keep this under the cluster name prefix so the External Secrets IRSA policy can read it."
  type        = string
}

variable "secret_recovery_window_days" {
  type    = number
  default = 7
}

variable "tags" {
  type    = map(string)
  default = {}
}
