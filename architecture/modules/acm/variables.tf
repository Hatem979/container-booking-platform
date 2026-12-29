variable "domain_name" {
  description = "Domain name for the certificate"
  type        = string
}

variable "common_tags" {
  description = "Common tags applied to all resources"
  type        = map(string)
  default     = {}
}