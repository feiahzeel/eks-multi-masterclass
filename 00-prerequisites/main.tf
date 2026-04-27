# ═══════════════════════════════════════════════════════════════════════════════
#  00-prerequisites/main.tf
#
#  Crea TODOS los recursos que los demás stacks necesitan antes de ejecutarse:
#    1. KMS Key   → cifra el estado Terraform y los secrets de EKS
#    2. S3 Bucket → almacena el estado remoto de todos los stacks
#    3. DynamoDB  → lock anti-concurrencia del estado Terraform
#    4. IAM Roles → TerraformDeployRole, TerraformNetworkingRole, TerraformDevOpsRole
# ═══════════════════════════════════════════════════════════════════════════════

# ── 1. KMS Key ─────────────────────────────────────────────────────────────────
resource "aws_kms_key" "terraform_state" {
  provider                = aws.devops
  description             = "Cifrado del estado Terraform y secrets EKS — ${var.environment}"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "RootAccountFullAccess"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.devops_account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      },
      {
        Sid    = "AllowDevAccountAccess"
        Effect = "Allow"
        Principal = {
          AWS = [
            "arn:aws:iam::${var.dev_account_id}:root",
            "arn:aws:iam::${var.devops_account_id}:root",
          ]
        }
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt",
          "kms:DescribeKey",
          "kms:ReEncrypt*",
          "kms:CreateGrant",
        ]
        Resource = "*"
      },
    ]
  })

  tags = { Name = "${var.environment}-terraform-state-kms" }
}

resource "aws_kms_alias" "terraform_state" {
  provider      = aws.devops
  name          = "alias/${var.environment}-terraform-state"
  target_key_id = aws_kms_key.terraform_state.key_id
}

# ── 2. S3 Bucket — Estado Remoto ───────────────────────────────────────────────
resource "aws_s3_bucket" "terraform_state" {
  provider = aws.devops
  bucket   = var.tf_state_bucket_name
  tags     = { Name = var.tf_state_bucket_name }

  lifecycle {
    prevent_destroy = true  # Nunca destruir accidentalmente el estado
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  provider = aws.devops
  bucket   = aws_s3_bucket.terraform_state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  provider = aws.devops
  bucket   = aws_s3_bucket.terraform_state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.terraform_state.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  provider                = aws.devops
  bucket                  = aws_s3_bucket.terraform_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_lifecycle_configuration" "terraform_state" {
  provider = aws.devops
  bucket   = aws_s3_bucket.terraform_state.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"
    filter { prefix = "" }
    noncurrent_version_expiration { noncurrent_days = 90 }
  }
}

# Política del bucket — permite acceso solo desde cuentas autorizadas
resource "aws_s3_bucket_policy" "terraform_state" {
  provider = aws.devops
  bucket   = aws_s3_bucket.terraform_state.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DenyInsecureConnections"
        Effect = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [
          aws_s3_bucket.terraform_state.arn,
          "${aws_s3_bucket.terraform_state.arn}/*",
        ]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      },
      {
        Sid    = "AllowTerraformRoles"
        Effect = "Allow"
        Principal = {
          AWS = [
            "arn:aws:iam::${var.dev_account_id}:role/TerraformDeployRole",
            "arn:aws:iam::${var.devops_account_id}:role/TerraformDevOpsRole",
            "arn:aws:iam::${var.devops_account_id}:root",
          ]
        }
        Action = [
          "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
          "s3:ListBucket", "s3:GetBucketVersioning",
        ]
        Resource = [
          aws_s3_bucket.terraform_state.arn,
          "${aws_s3_bucket.terraform_state.arn}/*",
        ]
      },
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.terraform_state]
}

# ── 3. DynamoDB — Lock de Estado ───────────────────────────────────────────────
resource "aws_dynamodb_table" "terraform_lock" {
  provider     = aws.devops
  name         = var.tf_lock_table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.terraform_state.arn
  }

  point_in_time_recovery { enabled = true }

  tags = { Name = var.tf_lock_table_name }
}

# ── 4a. IAM Role — TerraformDeployRole (Cuenta DEV) ───────────────────────────
resource "aws_iam_role" "terraform_deploy" {
  provider = aws.dev
  name     = "TerraformDeployRole"
  description = "Rol asumido por Terraform/CodeBuild para desplegar en la Cuenta DEV"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowDevOpsAccount"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.devops_account_id}:root"
        }
        Action = "sts:AssumeRole"
      },
      {
        Sid    = "AllowCodeBuild"
        Effect = "Allow"
        Principal = {
          Service = "codebuild.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      },
    ]
  })

  tags = { Name = "TerraformDeployRole" }
}

resource "aws_iam_role_policy_attachment" "terraform_deploy_admin" {
  provider   = aws.dev
  role       = aws_iam_role.terraform_deploy.name
  # En producción reemplaza por un policy más restrictivo
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# ── 4b. IAM Role — TerraformNetworkingRole (Cuenta Networking) ────────────────
resource "aws_iam_role" "terraform_networking" {
  provider    = aws.networking
  name        = "TerraformNetworkingRole"
  description = "Rol asumido por Terraform para gestionar recursos de red en la Cuenta Networking"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AllowDevOpsAccount"
      Effect = "Allow"
      Principal = {
        AWS = "arn:aws:iam::${var.devops_account_id}:root"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = { Name = "TerraformNetworkingRole" }
}

resource "aws_iam_role_policy" "terraform_networking" {
  provider = aws.networking
  role     = aws_iam_role.terraform_networking.name
  name     = "TerraformNetworkingPolicy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ec2:*TransitGateway*",
        "ec2:DescribeVpcs",
        "ec2:DescribeSubnets",
        "ec2:DescribeRouteTables",
        "ec2:AcceptTransitGatewayVpcAttachment",
        "ec2:CreateRoute",
        "ec2:DeleteRoute",
      ]
      Resource = "*"
    }]
  })
}

# ── 4c. IAM Role — TerraformDevOpsRole (Cuenta DevOps) ────────────────────────
resource "aws_iam_role" "terraform_devops" {
  provider    = aws.devops
  name        = "TerraformDevOpsRole"
  description = "Rol asumido por CodePipeline/CodeBuild en la Cuenta DevOps"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowSameAccount"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${var.devops_account_id}:root"
        }
        Action = "sts:AssumeRole"
      },
      {
        Sid    = "AllowCodeBuildCodePipeline"
        Effect = "Allow"
        Principal = {
          Service = ["codebuild.amazonaws.com", "codepipeline.amazonaws.com"]
        }
        Action = "sts:AssumeRole"
      },
    ]
  })

  tags = { Name = "TerraformDevOpsRole" }
}

resource "aws_iam_role_policy_attachment" "terraform_devops_admin" {
  provider   = aws.devops
  role       = aws_iam_role.terraform_devops.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
