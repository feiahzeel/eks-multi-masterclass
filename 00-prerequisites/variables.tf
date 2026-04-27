# ── Identidad ────────────────────────────────────────────────────────────────
variable "aws_region"  { type = string; default = "us-east-1" }
variable "environment" { type = string }
variable "project"     { type = string; default = "eks-migration" }
variable "owner"       { type = string }
variable "cost_center" { type = string }

# ── Roles cross-account ───────────────────────────────────────────────────────
# ARN del rol en la Cuenta DEVOPS desde donde se ejecuta este stack
variable "devops_role_arn" {
  type        = string
  description = "ARN del rol en la Cuenta DevOps (333333333333) con permisos para crear IAM, S3, KMS, DynamoDB"
}

# ARNs de los roles que este stack VA A CREAR en cada cuenta
# (se usan en las trust policies de los roles)
variable "dev_account_id" {
  type        = string
  description = "ID de la Cuenta DEV (ej: 111111111111)"
}

variable "networking_account_id" {
  type        = string
  description = "ID de la Cuenta Networking (ej: 222222222222)"
}

variable "devops_account_id" {
  type        = string
  description = "ID de la Cuenta DevOps/Shared (ej: 333333333333)"
}

# ── S3 ────────────────────────────────────────────────────────────────────────
variable "tf_state_bucket_name" {
  type        = string
  description = "Nombre del bucket S3 para el estado remoto (debe ser único globalmente)"
  default     = "my-company-tf-state"
}

# ── DynamoDB ──────────────────────────────────────────────────────────────────
variable "tf_lock_table_name" {
  type        = string
  description = "Nombre de la tabla DynamoDB para el lock de estado"
  default     = "tf-state-lock"
}
