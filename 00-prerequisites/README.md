# Stack 00-prerequisites

Este stack se ejecuta **una sola vez** antes que todos los demás. Crea los recursos base que todos los otros stacks necesitan.

## Qué crea

| Recurso | Para qué sirve |
|---|---|
| KMS Key | Cifra el estado Terraform + secrets de EKS |
| S3 Bucket | Almacena el estado remoto de los 4 stacks |
| DynamoDB Table | Lock anti-concurrencia del estado |
| `TerraformDeployRole` | IAM Role en Cuenta DEV que usa Terraform |
| `TerraformNetworkingRole` | IAM Role en Cuenta Networking |
| `TerraformDevOpsRole` | IAM Role en Cuenta DevOps (CodeBuild/Pipeline) |

## Pre-requisitos para ejecutarlo

1. AWS CLI configurado con acceso de **administrador** a las 3 cuentas
2. Terraform >= 1.5 instalado

```bash
# Verifica acceso a las cuentas
aws sts get-caller-identity --profile dev-admin
aws sts get-caller-identity --profile networking-admin
aws sts get-caller-identity --profile devops-admin
```

## Cómo ejecutarlo

```bash
cd 00-prerequisites

# 1. Copiar y editar el tfvars
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars   # ← edita con tus IDs de cuenta reales

# 2. Inicializar (backend LOCAL, no necesita S3 todavía)
terraform init

# 3. Revisar qué va a crear
terraform plan

# 4. Aplicar
terraform apply

# 5. Ver los valores para copiar a tu .tfvars
terraform output resumen_instrucciones
```

## Qué hacer con los outputs

Después del apply verás algo así:

```
dev_role_arn        = "arn:aws:iam::111111111111:role/TerraformDeployRole"
networking_role_arn = "arn:aws:iam::222222222222:role/TerraformNetworkingRole"
devops_role_arn     = "arn:aws:iam::333333333333:role/TerraformDevOpsRole"
tf_state_bucket     = "my-company-tf-state"
tf_state_kms_key_arn= "arn:aws:kms:us-east-1:333333333333:key/xxxx-xxxx"
tf_lock_table       = "tf-state-lock"
```

Pega esos valores en `../envs/dev.tfvars` (y preprod/prod cuando corresponda).

## ⚠️ Importante

- El estado de este stack vive **localmente** en `terraform.tfstate`. Guárdalo en un lugar seguro.
- `prevent_destroy = true` protege el bucket S3. Para destruirlo deberás eliminar esa línea primero.
- Ejecuta este stack **una sola vez por organización**, no por ambiente.
