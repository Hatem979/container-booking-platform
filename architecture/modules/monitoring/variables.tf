variable "name_prefix" {
  description = "Prefix used in resource naming"
  type        = string
}

variable "aws_region" {
  description = "AWS region, used in dashboard widgets"
  type        = string
}

variable "notification_email" {
  description = "Email address for alarm notifications, null disables the subscription"
  type        = string
  default     = null
}

variable "alb_arn_suffix" {
  description = "ARN suffix of the ALB, for metric dimensions"
  type        = string
}

variable "target_group_arn_suffix" {
  description = "ARN suffix of the target group, for metric dimensions"
  type        = string
}

variable "cluster_name" {
  description = "Name of the ECS cluster, for metric dimensions"
  type        = string
}

variable "service_name" {
  description = "Name of the ECS service, for metric dimensions"
  type        = string
}

variable "min_task_count" {
  description = "Minimum expected running tasks, alarm threshold"
  type        = number
  default     = 2
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}