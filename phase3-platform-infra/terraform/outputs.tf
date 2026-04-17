output "rds_endpoint" {
  description = "RDS PostgreSQL endpoint"
  value       = module.rds.endpoint
}

output "rds_port" {
  description = "RDS port"
  value       = module.rds.port
}

output "rds_secret_arn" {
  description = "Secrets Manager ARN for RDS password"
  value       = module.rds.secret_arn
}

output "rds_db_name" {
  description = "Database name"
  value       = module.rds.db_name
}

output "sqs_queue_url" {
  description = "SQS usage events queue URL"
  value       = module.sqs.queue_url
}

output "sqs_dlq_url" {
  description = "SQS DLQ URL"
  value       = module.sqs.dlq_url
}

output "platform_role_arn" {
  description = "Platform API Pod Identity IAM role ARN"
  value       = module.platform_iam.role_arn
}

output "s3_backup_bucket" {
  description = "S3 backup bucket name"
  value       = var.enable_s3_backup ? module.s3_backup[0].bucket_name : ""
}

output "ecr_registry" {
  description = "ECR registry URL"
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${local.region}.${local.dns_suffix}"
}
