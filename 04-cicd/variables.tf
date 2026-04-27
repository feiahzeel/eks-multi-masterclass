variable "aws_region"          { type = string; default = "us-east-1" }
variable "environment"          { type = string }
variable "project"              { type = string }
variable "owner"                { type = string }
variable "cost_center"          { type = string }
variable "dev_role_arn"         { type = string }
variable "networking_role_arn"  { type = string }
variable "devops_role_arn"      { type = string }
variable "tf_state_bucket"      { type = string }
variable "tf_state_kms_key_arn" { type = string }
variable "tf_lock_table"        { type = string }
variable "cicd_require_approval"   { type = bool;         default = false }
variable "cicd_approval_min_count" { type = number;       default = 0 }
variable "sns_subscription_emails" { type = list(string); default = [] }
variable "cluster_name"            { type = string }

# Unused — single tfvars pattern
variable "vpc_cidr"             { type = string;         default = "" }
variable "existing_tgw_cidrs"   { type = list(string);   default = [] }
variable "tgw_id"               { type = string;         default = "" }
variable "corporate_cidrs"      { type = list(string);   default = [] }
variable "kubernetes_version"   { type = string;         default = "" }
variable "allowed_cidrs"        { type = list(string);   default = [] }
variable "apps_instance_type"   { type = string;         default = "" }
variable "apps_min_size"        { type = number;         default = 1 }
variable "apps_desired_size"    { type = number;         default = 2 }
variable "apps_max_size"        { type = number;         default = 4 }
variable "db_instance_type"     { type = string;         default = "" }
variable "db_min_size"          { type = number;         default = 1 }
variable "db_desired_size"      { type = number;         default = 1 }
variable "db_max_size"          { type = number;         default = 2 }
variable "grafana_instance_type"  { type = string;  default = "" }
variable "grafana_admin_password" { type = string;  default = ""; sensitive = true }
variable "grafana_ebs_size_gb"    { type = number;  default = 10 }
variable "rancher_instance_type"  { type = string;  default = "" }
