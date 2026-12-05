output "instance_id" {
  description = "ID of the direct EC2 instance"
  value       = aws_instance.direct.id
}

output "public_ip" {
  description = "Public IP address of the direct EC2 instance"
  value       = aws_instance.direct.public_ip
}

output "iam_role_arn" {
  description = "ARN of the direct host IAM role"
  value       = aws_iam_role.direct.arn
}

output "iam_role_name" {
  description = "Name of the direct host IAM role"
  value       = aws_iam_role.direct.name
}
