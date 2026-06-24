output "ecr_repository_url" {
  description = "Push API Docker images here"
  value       = aws_ecr_repository.api.repository_url
}

output "ec2_instance_id" {
  value = aws_instance.api.id
}

output "ec2_private_ip" {
  value = aws_instance.api.private_ip
}

output "ec2_public_ip" {
  description = "Empty unless enable_elastic_ip = true"
  value       = try(aws_eip.api[0].public_ip, aws_instance.api.public_ip)
}

output "api_local_health_url" {
  description = "On the instance (SSH/SSM): curl this after deploy"
  value       = "http://127.0.0.1:3000/api/v1/health"
}

output "ssm_start_session_command" {
  value = "aws ssm start-session --target ${aws_instance.api.id} --region ${var.aws_region}"
}

output "api_secret_name" {
  description = "Set CARWASH_SECRET_ID to this on the instance when running load-env-from-secrets.sh"
  value       = local.api_secret_id
}
