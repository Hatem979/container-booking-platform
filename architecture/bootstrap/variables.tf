variable "aws_region" {
  description = "AWS region for the state bucket"
  type        = string
  default     = "eu-north-1"
}

variable "bucket_name" {
  description = "Globally unique name for the Terraform state bucket"
  type        = string
}