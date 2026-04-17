variable "name" {
  description = "Project/stack name (should match phase2)"
  type        = string
  default     = "openclaw-eks"
}

variable "region" {
  description = "AWS region (should match phase2)"
  type        = string
  default     = "cn-northwest-1"
}

variable "phase2_state_path" {
  description = "Path to phase2 terraform.tfstate"
  type        = string
  default     = "../../phase2-eks-infra/terraform/terraform.tfstate"
}

variable "db_instance_class" {
  description = "RDS instance class"
  type        = string
  default     = "db.t4g.medium"
}

variable "db_allocated_storage" {
  description = "Initial storage GB"
  type        = number
  default     = 50
}

variable "db_max_allocated_storage" {
  description = "Max auto-scaling storage GB"
  type        = number
  default     = 200
}

variable "db_engine_version" {
  description = "PostgreSQL engine version"
  type        = string
  default     = "16"
}

variable "enable_s3_backup" {
  description = "Enable S3 backup bucket"
  type        = bool
  default     = false
}

variable "platform_namespace" {
  description = "K8s namespace for Platform API"
  type        = string
  default     = "openclaw-platform"
}
