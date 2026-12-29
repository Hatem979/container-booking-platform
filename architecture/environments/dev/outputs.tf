output "ecr_repository_url" {
  description = "URL of the ECR repository, used to tag and push images"
  value       = module.ecr.repository_url
}