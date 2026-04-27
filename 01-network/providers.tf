provider "aws" {
  alias  = "dev"
  region = var.aws_region
  assume_role { role_arn = var.dev_role_arn }
  default_tags { tags = local.common_tags }
}

provider "aws" {
  alias  = "networking"
  region = var.aws_region
  assume_role { role_arn = var.networking_role_arn }
  default_tags { tags = local.common_tags }
}
