module "ecr" {
  source = "../../modules/ecr"

  repository_name = "${local.name_prefix}-techbook"
  common_tags     = local.common_tags
}

module "networking" {
  source = "../../modules/networking"

  name_prefix          = local.name_prefix
  aws_region           = var.aws_region
  vpc_cidr             = var.vpc_cidr
  availability_zones   = var.availability_zones
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  common_tags          = local.common_tags
}

module "security" {
  source = "../../modules/security"

  name_prefix        = local.name_prefix
  vpc_id             = module.networking.vpc_id
  vpc_cidr           = var.vpc_cidr
  aws_region         = var.aws_region
  ecr_repository_arn = module.ecr.repository_arn
  log_group_arn      = local.log_group_arn
  common_tags        = local.common_tags
}

module "acm" {
  source = "../../modules/acm"

  domain_name = var.domain_name
  common_tags = local.common_tags
}

output "acm_validation_record_name" {
  value = module.acm.validation_record_name
}

output "acm_validation_record_value" {
  value = module.acm.validation_record_value
}

module "alb" {
  source = "../../modules/alb"

  name_prefix           = local.name_prefix
  vpc_id                = module.networking.vpc_id
  public_subnet_ids     = module.networking.public_subnet_ids
  alb_security_group_id = module.security.alb_security_group_id
  certificate_arn       = module.acm.certificate_arn
  common_tags           = local.common_tags
}

output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

module "ecs" {
  source = "../../modules/ecs"

  name_prefix             = local.name_prefix
  aws_region              = var.aws_region
  container_image         = "${module.ecr.repository_url}:${var.image_tag}"
  private_subnet_ids      = module.networking.private_subnet_ids
  ecs_security_group_id   = module.security.ecs_security_group_id
  target_group_arn        = module.alb.target_group_arn
  task_execution_role_arn = module.security.task_execution_role_arn
  task_role_arn           = module.security.task_role_arn
  log_group_name          = local.log_group_name
  common_tags             = local.common_tags
}

module "monitoring" {
  source = "../../modules/monitoring"

  name_prefix             = local.name_prefix
  aws_region              = var.aws_region
  notification_email      = var.alert_email
  alb_arn_suffix          = module.alb.alb_arn_suffix
  target_group_arn_suffix = module.alb.target_group_arn_suffix
  cluster_name            = module.ecs.cluster_name
  service_name            = module.ecs.service_name
  common_tags             = local.common_tags
}