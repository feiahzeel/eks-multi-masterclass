locals {
  common_tags = {
    Environment = var.environment
    Project     = var.project
    ManagedBy   = "Terraform"
    Owner       = var.owner
    CostCenter  = var.cost_center
  }

  # Subred base extraída del CIDR de la VPC (ej: "10.10" de "10.10.0.0/16")
  vpc_base = join(".", slice(split(".", var.vpc_cidr), 0, 2))
}
