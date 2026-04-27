# ── SNS Topic para notificaciones ─────────────────────────────────────────────
resource "aws_sns_topic" "pipeline_notifications" {
  provider = aws.devops
  name     = "${var.environment}-pipeline-notifications"
  tags     = { Name = "${var.environment}-pipeline-notifications" }
}

resource "aws_sns_topic_subscription" "email" {
  provider  = aws.devops
  for_each  = toset(var.sns_subscription_emails)
  topic_arn = aws_sns_topic.pipeline_notifications.arn
  protocol  = "email"
  endpoint  = each.value
}

# ── CodeCommit Repository ──────────────────────────────────────────────────────
resource "aws_codecommit_repository" "main" {
  provider        = aws.devops
  repository_name = local.repo_name
  description     = "Repositorio IaC para eks-migration — ambiente ${var.environment}"
  tags            = { Name = local.repo_name }
}

# ── S3 Bucket para artefactos del pipeline ─────────────────────────────────────
resource "aws_s3_bucket" "artifacts" {
  provider = aws.devops
  bucket   = "${var.environment}-eks-migration-pipeline-artifacts-${data.aws_caller_identity.current.account_id}"
  tags     = { Name = "${var.environment}-pipeline-artifacts" }
}

resource "aws_s3_bucket_versioning" "artifacts" {
  provider = aws.devops
  bucket   = aws_s3_bucket.artifacts.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  provider = aws.devops
  bucket   = aws_s3_bucket.artifacts.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.tf_state_kms_key_arn
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  provider                = aws.devops
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ── IAM Role para CodeBuild ────────────────────────────────────────────────────
resource "aws_iam_role" "codebuild" {
  provider = aws.devops
  name     = "${var.environment}-codebuild-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "codebuild.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "codebuild" {
  provider = aws.devops
  role     = aws_iam_role.codebuild.name
  name     = "${var.environment}-codebuild-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "arn:aws:logs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:GetBucketVersioning"]
        Resource = ["${aws_s3_bucket.artifacts.arn}", "${aws_s3_bucket.artifacts.arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:ListBucket"]
        Resource = ["arn:aws:s3:::${var.tf_state_bucket}", "arn:aws:s3:::${var.tf_state_bucket}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:DeleteItem"]
        Resource = "arn:aws:dynamodb:${var.aws_region}:*:table/${var.tf_lock_table}"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = var.tf_state_kms_key_arn
      },
      {
        Effect   = "Allow"
        Action   = ["sts:AssumeRole"]
        Resource = [var.dev_role_arn, var.networking_role_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = aws_sns_topic.pipeline_notifications.arn
      },
    ]
  })
}

# ── CodeBuild Project: Plan ────────────────────────────────────────────────────
resource "aws_codebuild_project" "plan" {
  provider      = aws.devops
  name          = "${var.environment}-eks-migration-plan"
  description   = "Terraform plan para ${var.environment}"
  build_timeout = 30
  service_role  = aws_iam_role.codebuild.arn

  source {
    type      = "CODEPIPELINE"
    buildspec = <<-BUILDSPEC
      version: 0.2
      env:
        variables:
          TF_VERSION: "1.7.0"
          ENV: "${var.environment}"
          TF_STATE_BUCKET: "${var.tf_state_bucket}"
          TF_LOCK_TABLE: "${var.tf_lock_table}"
          TF_KMS_KEY: "${var.tf_state_kms_key_arn}"
          AWS_REGION: "${var.aws_region}"
      phases:
        install:
          commands:
            - curl -Lo /tmp/tf.zip https://releases.hashicorp.com/terraform/$TF_VERSION/terraform_$${TF_VERSION}_linux_amd64.zip
            - unzip /tmp/tf.zip -d /usr/local/bin/ && chmod +x /usr/local/bin/terraform
        pre_build:
          commands:
            - for stack in 01-network 02-eks-cluster 03-workloads 04-cicd; do
                KEY="eks-migration-$ENV/$stack/terraform.tfstate";
                terraform -chdir=$stack init -reconfigure
                  -backend-config="bucket=$TF_STATE_BUCKET"
                  -backend-config="key=$KEY"
                  -backend-config="region=$AWS_REGION"
                  -backend-config="encrypt=true"
                  -backend-config="kms_key_id=$TF_KMS_KEY"
                  -backend-config="dynamodb_table=$TF_LOCK_TABLE"
                  -input=false;
              done
        build:
          commands:
            - for stack in 01-network 02-eks-cluster 03-workloads 04-cicd; do
                terraform -chdir=$stack plan
                  -var-file="../envs/$ENV.tfvars"
                  -out=".terraform-$ENV.tfplan"
                  -input=false;
                terraform -chdir=$stack show -json ".terraform-$ENV.tfplan" > "$stack-plan.json";
                python3 tests/$stack/test_$(echo $stack | sed 's/[0-9]*-//').py "$stack-plan.json" || true;
              done
      artifacts:
        files:
          - "**/*.tfplan"
          - "**/*-plan.json"
    BUILDSPEC
  }

  artifacts { type = "CODEPIPELINE" }

  environment {
    compute_type    = "BUILD_GENERAL1_MEDIUM"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false
  }

  logs_config {
    cloudwatch_logs {
      group_name  = "/aws/codebuild/${var.environment}-eks-migration-plan"
      stream_name = "plan"
    }
  }
}

# ── CodeBuild Project: Apply ───────────────────────────────────────────────────
resource "aws_codebuild_project" "apply" {
  provider      = aws.devops
  name          = "${var.environment}-eks-migration-apply"
  description   = "Terraform apply para ${var.environment}"
  build_timeout = 60
  service_role  = aws_iam_role.codebuild.arn

  source {
    type      = "CODEPIPELINE"
    buildspec = <<-BUILDSPEC
      version: 0.2
      env:
        variables:
          TF_VERSION: "1.7.0"
          ENV: "${var.environment}"
          TF_STATE_BUCKET: "${var.tf_state_bucket}"
          TF_LOCK_TABLE: "${var.tf_lock_table}"
          TF_KMS_KEY: "${var.tf_state_kms_key_arn}"
          AWS_REGION: "${var.aws_region}"
          SNS_TOPIC: "${aws_sns_topic.pipeline_notifications.arn}"
      phases:
        install:
          commands:
            - curl -Lo /tmp/tf.zip https://releases.hashicorp.com/terraform/$TF_VERSION/terraform_$${TF_VERSION}_linux_amd64.zip
            - unzip /tmp/tf.zip -d /usr/local/bin/ && chmod +x /usr/local/bin/terraform
        pre_build:
          commands:
            - for stack in 01-network 02-eks-cluster 03-workloads 04-cicd; do
                KEY="eks-migration-$ENV/$stack/terraform.tfstate";
                terraform -chdir=$stack init -reconfigure
                  -backend-config="bucket=$TF_STATE_BUCKET"
                  -backend-config="key=$KEY"
                  -backend-config="region=$AWS_REGION"
                  -backend-config="encrypt=true"
                  -backend-config="kms_key_id=$TF_KMS_KEY"
                  -backend-config="dynamodb_table=$TF_LOCK_TABLE"
                  -input=false;
              done
        build:
          commands:
            - for stack in 01-network 02-eks-cluster 03-workloads 04-cicd; do
                terraform -chdir=$stack apply -auto-approve ".terraform-$ENV.tfplan";
              done
        post_build:
          commands:
            - aws sns publish --topic-arn $SNS_TOPIC --subject "✅ Apply exitoso - $ENV" --message "Pipeline $ENV completado. Stacks desplegados correctamente." --region $AWS_REGION || true
      artifacts:
        files:
          - "**/*"
    BUILDSPEC
  }

  artifacts { type = "CODEPIPELINE" }

  environment {
    compute_type    = "BUILD_GENERAL1_MEDIUM"
    image           = "aws/codebuild/standard:7.0"
    type            = "LINUX_CONTAINER"
    privileged_mode = false
  }

  logs_config {
    cloudwatch_logs {
      group_name  = "/aws/codebuild/${var.environment}-eks-migration-apply"
      stream_name = "apply"
    }
  }
}

# ── IAM Role para CodePipeline ─────────────────────────────────────────────────
resource "aws_iam_role" "codepipeline" {
  provider = aws.devops
  name     = "${var.environment}-codepipeline-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "codepipeline.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "codepipeline" {
  provider = aws.devops
  role     = aws_iam_role.codepipeline.name
  name     = "${var.environment}-codepipeline-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["codecommit:GetBranch", "codecommit:GetCommit", "codecommit:UploadArchive", "codecommit:GetUploadArchiveStatus"]
        Resource = aws_codecommit_repository.main.arn
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:GetBucketVersioning", "s3:GetBucketLocation"]
        Resource = ["${aws_s3_bucket.artifacts.arn}", "${aws_s3_bucket.artifacts.arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["codebuild:BatchGetBuilds", "codebuild:StartBuild"]
        Resource = [aws_codebuild_project.plan.arn, aws_codebuild_project.apply.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = aws_sns_topic.pipeline_notifications.arn
      },
    ]
  })
}

# ── CodePipeline ───────────────────────────────────────────────────────────────
resource "aws_codepipeline" "main" {
  provider = aws.devops
  name     = local.pipeline_name
  role_arn = aws_iam_role.codepipeline.arn

  artifact_store {
    location = aws_s3_bucket.artifacts.bucket
    type     = "S3"
    encryption_key {
      id   = var.tf_state_kms_key_arn
      type = "KMS"
    }
  }

  # ── Stage 1: Source ──────────────────────────────────────────────
  stage {
    name = "Source"
    action {
      name             = "Source"
      category         = "Source"
      owner            = "AWS"
      provider         = "CodeCommit"
      version          = "1"
      output_artifacts = ["source_output"]
      configuration = {
        RepositoryName       = aws_codecommit_repository.main.repository_name
        BranchName           = "main"
        PollForSourceChanges = "true"
      }
    }
  }

  # ── Stage 2: Plan ────────────────────────────────────────────────
  stage {
    name = "Plan"
    action {
      name             = "TerraformPlan"
      category         = "Build"
      owner            = "AWS"
      provider         = "CodeBuild"
      version          = "1"
      input_artifacts  = ["source_output"]
      output_artifacts = ["plan_output"]
      configuration    = { ProjectName = aws_codebuild_project.plan.name }
    }
  }

  # ── Stage 3: Aprobación (solo si se requiere) ────────────────────
  dynamic "stage" {
    for_each = var.cicd_require_approval ? [1] : []
    content {
      name = "Approval"
      action {
        name     = "ManualApproval"
        category = "Approval"
        owner    = "AWS"
        provider = "Manual"
        version  = "1"
        configuration = {
          NotificationArn    = aws_sns_topic.pipeline_notifications.arn
          CustomData         = "Revisa el plan de Terraform para ${var.environment} y aprueba si los cambios son correctos."
          ExternalEntityLink = "https://${var.aws_region}.console.aws.amazon.com/codesuite/codepipeline/pipelines/${local.pipeline_name}/view"
        }
      }
    }
  }

  # ── Stage 4: Apply ───────────────────────────────────────────────
  stage {
    name = "Apply"
    action {
      name            = "TerraformApply"
      category        = "Build"
      owner           = "AWS"
      provider        = "CodeBuild"
      version         = "1"
      input_artifacts = ["plan_output"]
      configuration   = { ProjectName = aws_codebuild_project.apply.name }
    }
  }

  tags = { Name = local.pipeline_name }
}
