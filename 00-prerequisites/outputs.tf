# ═══════════════════════════════════════════════════════════════════
#  Estos outputs son exactamente los valores que debes pegar en
#  envs/dev.tfvars, envs/preprod.tfvars y envs/prod.tfvars
#
#  Después del apply corre:
#    terraform output -json > prerequisites-values.json
# ═══════════════════════════════════════════════════════════════════

output "tf_state_bucket" {
  description = "→ tf_state_bucket en tu .tfvars"
  value       = aws_s3_bucket.terraform_state.bucket
}

output "tf_state_kms_key_arn" {
  description = "→ tf_state_kms_key_arn en tu .tfvars"
  value       = aws_kms_key.terraform_state.arn
}

output "tf_lock_table" {
  description = "→ tf_lock_table en tu .tfvars"
  value       = aws_dynamodb_table.terraform_lock.name
}

output "dev_role_arn" {
  description = "→ dev_role_arn en tu .tfvars"
  value       = aws_iam_role.terraform_deploy.arn
}

output "networking_role_arn" {
  description = "→ networking_role_arn en tu .tfvars"
  value       = aws_iam_role.terraform_networking.arn
}

output "devops_role_arn" {
  description = "→ devops_role_arn en tu .tfvars"
  value       = aws_iam_role.terraform_devops.arn
}

output "kms_key_arn" {
  description = "Usado por 02-eks-cluster via terraform_remote_state"
  value       = aws_kms_key.terraform_state.arn
}

output "kms_key_id" {
  description = "ID corto de la KMS Key (para referencias internas)"
  value       = aws_kms_key.terraform_state.key_id
}

output "resumen_instrucciones" {
  description = "Qué pegar en cada .tfvars"
  value = <<-EOT
    ════════════════════════════════════════════════════
    Copia estos valores en envs/dev.tfvars:
    ════════════════════════════════════════════════════
    dev_role_arn        = "${aws_iam_role.terraform_deploy.arn}"
    networking_role_arn = "${aws_iam_role.terraform_networking.arn}"
    devops_role_arn     = "${aws_iam_role.terraform_devops.arn}"
    tf_state_bucket     = "${aws_s3_bucket.terraform_state.bucket}"
    tf_state_kms_key_arn= "${aws_kms_key.terraform_state.arn}"
    tf_lock_table       = "${aws_dynamodb_table.terraform_lock.name}"
    ════════════════════════════════════════════════════
  EOT
}
