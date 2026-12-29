output "certificate_arn" {
  description = "ARN of the ACM certificate"
  value       = aws_acm_certificate.main_cert.arn
}

output "validation_record_name" {
  description = "DNS record name to create in the Route 53 hosted zone"
  value       = tolist(aws_acm_certificate.main_cert.domain_validation_options)[0].resource_record_name
}

output "validation_record_value" {
  description = "DNS record value to create in the Route 53 hosted zone"
  value       = tolist(aws_acm_certificate.main_cert.domain_validation_options)[0].resource_record_value
}