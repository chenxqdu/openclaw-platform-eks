output "endpoint" {
  description = "RDS instance endpoint"
  value       = aws_db_instance.this.endpoint
}

output "port" {
  description = "RDS instance port"
  value       = aws_db_instance.this.port
}

output "secret_arn" {
  description = "Secrets Manager secret ARN for the DB password"
  value       = aws_secretsmanager_secret.db_password.arn
}

output "security_group_id" {
  description = "RDS security group ID"
  value       = aws_security_group.this.id
}

output "db_name" {
  description = "Database name"
  value       = aws_db_instance.this.db_name
}

output "username" {
  description = "Database master username"
  value       = aws_db_instance.this.username
}
