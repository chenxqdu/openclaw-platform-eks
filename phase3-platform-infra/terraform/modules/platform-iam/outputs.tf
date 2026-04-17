output "role_arn" {
  description = "Platform API IAM role ARN"
  value       = aws_iam_role.platform_api.arn
}

output "role_name" {
  description = "Platform API IAM role name"
  value       = aws_iam_role.platform_api.name
}
