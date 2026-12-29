variable "name_prefix" {
  description = "Prefix used in resource naming"
  type        = string
}

variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC, for endpoint egress"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 80
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository the execution role may pull from"
  type        = string
}

variable "log_group_arn" {
  description = "ARN of the CloudWatch log group the execution role may write to"
  type        = string
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "aws_region" {
  description = "AWS region, used for the S3 prefix list lookup"
  type        = string
}