output "repository_url" {
  description = "URL of the ECR repository, used to tag and push images"
  value       = aws_ecr_repository.app_repo.repository_url
}

output "repository_arn" {
  description = "ARN of the ECR repository, used in IAM policies"
  value       = aws_ecr_repository.app_repo.arn
}

output "repository_name" {
  description = "Name of the ECR repository"
  value       = aws_ecr_repository.app_repo.name
}