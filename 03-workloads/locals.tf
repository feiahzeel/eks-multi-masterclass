locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project
    ManagedBy   = "Terraform"
    Owner       = var.owner
    CostCenter  = var.cost_center
  }
  eks_state_key = "eks-migration-${var.environment}/02-eks-cluster/terraform.tfstate"
  net_state_key = "eks-migration-${var.environment}/01-network/terraform.tfstate"
}

provider "aws" {
  alias  = "dev"
  region = var.aws_region
  assume_role { role_arn = var.dev_role_arn }
  default_tags { tags = local.common_tags }
}

data "terraform_remote_state" "eks" {
  backend = "s3"
  config  = { bucket = var.tf_state_bucket; key = local.eks_state_key; region = var.aws_region }
}

data "terraform_remote_state" "network" {
  backend = "s3"
  config  = { bucket = var.tf_state_bucket; key = local.net_state_key; region = var.aws_region }
}

provider "helm" {
  kubernetes {
    host                   = data.terraform_remote_state.eks.outputs.cluster_endpoint
    cluster_ca_certificate = base64decode(data.terraform_remote_state.eks.outputs.cluster_certificate_authority_data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", var.cluster_name]
    }
  }
}

provider "kubernetes" {
  host                   = data.terraform_remote_state.eks.outputs.cluster_endpoint
  cluster_ca_certificate = base64decode(data.terraform_remote_state.eks.outputs.cluster_certificate_authority_data)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", var.cluster_name]
  }
}
