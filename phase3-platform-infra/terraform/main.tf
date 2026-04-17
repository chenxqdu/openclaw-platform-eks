provider "aws" {
  region = var.region
}

data "terraform_remote_state" "eks" {
  backend = "local"
  config = {
    path = var.phase2_state_path
  }
}

data "aws_caller_identity" "current" {}

data "aws_vpc" "eks" {
  id = local.vpc_id
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [local.vpc_id]
  }
  tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }
}

locals {
  region          = var.region
  name            = var.name
  is_china_region = startswith(local.region, "cn-")
  partition       = local.is_china_region ? "aws-cn" : "aws"
  dns_suffix      = local.is_china_region ? "amazonaws.com.cn" : "amazonaws.com"

  vpc_id       = data.terraform_remote_state.eks.outputs.vpc_id
  cluster_name = data.terraform_remote_state.eks.outputs.cluster_name

  tags = {
    Project   = local.name
    Component = "platform-infra"
    ManagedBy = "terraform"
  }
}

module "rds" {
  source = "./modules/rds"

  name                  = local.name
  vpc_id                = local.vpc_id
  vpc_cidr              = data.aws_vpc.eks.cidr_block
  private_subnet_ids    = data.aws_subnets.private.ids
  instance_class        = var.db_instance_class
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = var.db_max_allocated_storage
  engine_version        = var.db_engine_version
  tags                  = local.tags
}

module "sqs" {
  source = "./modules/sqs"

  name = local.name
  tags = local.tags
}

module "s3_backup" {
  source = "./modules/s3"
  count  = var.enable_s3_backup ? 1 : 0

  name = local.name
  tags = local.tags
}

module "platform_iam" {
  source = "./modules/platform-iam"

  name               = local.name
  cluster_name       = local.cluster_name
  platform_namespace = var.platform_namespace
  partition          = local.partition
  dns_suffix         = local.dns_suffix
  sqs_queue_arn      = module.sqs.queue_arn
  rds_secret_arn     = module.rds.secret_arn
  tags               = local.tags
}
