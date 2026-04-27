# ═══════════════════════════════════════════════════════════════════
#  IMPORTANTE: Este stack usa backend LOCAL porque es el que CREA
#  el bucket S3 y la tabla DynamoDB que usarán los demás stacks.
#
#  Pasos:
#  1. Primer apply: terraform apply (estado local en terraform.tfstate)
#  2. Copiar terraform.tfstate a un lugar seguro (backup manual)
#  3. Los demás stacks usan el bucket S3 que este stack creó
# ═══════════════════════════════════════════════════════════════════

terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}
