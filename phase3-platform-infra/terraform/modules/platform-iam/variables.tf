variable "name" {
  description = "Project/stack name"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "platform_namespace" {
  description = "Kubernetes namespace for Platform API"
  type        = string
}

variable "partition" {
  description = "AWS partition (aws or aws-cn)"
  type        = string
}

variable "dns_suffix" {
  description = "AWS DNS suffix (amazonaws.com or amazonaws.com.cn)"
  type        = string
}

variable "sqs_queue_arn" {
  description = "ARN of the SQS usage events queue"
  type        = string
}

variable "rds_secret_arn" {
  description = "ARN of the Secrets Manager secret for RDS password"
  type        = string
}

variable "tags" {
  description = "Resource tags"
  type        = map(string)
}
