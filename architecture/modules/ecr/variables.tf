variable "repository_name" {
  description = "Name of the ECR repository for the application image"
  type        = string
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}
