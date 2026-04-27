locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project
    ManagedBy   = "Terraform"
    Owner       = var.owner
    CostCenter  = var.cost_center
  }
  pipeline_name = "${var.environment}-eks-migration-pipeline"
  repo_name     = "${var.environment}-eks-migration"
}

provider "aws" {
  alias  = "devops"
  region = var.aws_region
  assume_role { role_arn = var.devops_role_arn }
  default_tags { tags = local.common_tags }
}

data "aws_caller_identity" "current" { provider = aws.devops }
