output "queue_url" {
  description = "SQS usage events queue URL"
  value       = aws_sqs_queue.usage_events.url
}

output "queue_arn" {
  description = "SQS usage events queue ARN"
  value       = aws_sqs_queue.usage_events.arn
}

output "dlq_url" {
  description = "SQS dead-letter queue URL"
  value       = aws_sqs_queue.dlq.url
}

output "dlq_arn" {
  description = "SQS dead-letter queue ARN"
  value       = aws_sqs_queue.dlq.arn
}
