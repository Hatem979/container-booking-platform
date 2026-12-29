output "alb_dns_name" {
  description = "DNS name of the ALB"
  value       = aws_lb.main_alb.dns_name
}

output "alb_zone_id" {
  description = "Hosted zone ID of the ALB, for Route 53 alias records"
  value       = aws_lb.main_alb.zone_id
}

output "target_group_arn" {
  description = "ARN of the target group, used by the ECS service"
  value       = aws_lb_target_group.app.arn
}

output "alb_arn_suffix" {
  description = "ARN suffix of the ALB, used in CloudWatch metric dimensions"
  value       = aws_lb.main_alb.arn_suffix
}

output "target_group_arn_suffix" {
  description = "ARN suffix of the target group, used in CloudWatch metric dimensions"
  value       = aws_lb_target_group.app.arn_suffix
}