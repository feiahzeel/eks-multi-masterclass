locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project
    ManagedBy   = "Terraform"
    Owner       = var.owner
    CostCenter  = var.cost_center
  }
}

# Provider en la Cuenta DevOps (donde viven S3, DynamoDB, IAM roles compartidos)
provider "aws" {
  alias  = "devops"
  region = var.aws_region
  assume_role { role_arn = var.devops_role_arn }
  default_tags { tags = local.common_tags }
}

# Provider en la Cuenta DEV (para crear el IAM Role TerraformDeployRole)
provider "aws" {
  alias  = "dev"
  region = var.aws_region
  # Para el bootstrap inicial se usan credenciales directas (no assume_role)
  # porque el role aún no existe. Configura con: AWS_PROFILE=dev-admin
  default_tags { tags = local.common_tags }
}

# Provider en la Cuenta Networking (para crear TerraformNetworkingRole)
provider "aws" {
  alias  = "networking"
  region = var.aws_region
  # Idem: usa credenciales directas de la cuenta Networking
  # Configura con: AWS_PROFILE=networking-admin
  default_tags { tags = local.common_tags }
}

data "aws_caller_identity" "devops" { provider = aws.devops }
