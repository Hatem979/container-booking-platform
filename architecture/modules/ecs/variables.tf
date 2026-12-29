variable "name_prefix" {
  description = "Prefix used in resource naming"
  type        = string
}

variable "aws_region" {
  description = "AWS region, used in the log configuration"
  type        = string
}

variable "container_image" {
  description = "Full ECR image URI including tag"
  type        = string
}

variable "container_port" {
  description = "Port the container listens on"
  type        = number
  default     = 80
}

variable "task_cpu" {
  description = "CPU units for the task (256 = 0.25 vCPU)"
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Memory for the task in MiB"
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Number of tasks the service keeps running"
  type        = number
  default     = 2
}

variable "min_count" {
  description = "Minimum tasks for auto scaling"
  type        = number
  default     = 2
}

variable "max_count" {
  description = "Maximum tasks for auto scaling"
  type        = number
  default     = 4
}

variable "private_subnet_ids" {
  description = "IDs of the private subnets for the tasks"
  type        = list(string)
}

variable "ecs_security_group_id" {
  description = "ID of the ECS tasks security group"
  type        = string
}

variable "target_group_arn" {
  description = "ARN of the ALB target group"
  type        = string
}

variable "task_execution_role_arn" {
  description = "ARN of the task execution role"
  type        = string
}

variable "task_role_arn" {
  description = "ARN of the task role"
  type        = string
}

variable "log_group_name" {
  description = "Name of the CloudWatch log group for the container"
  type        = string
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}