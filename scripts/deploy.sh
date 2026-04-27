#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════════
#  deploy.sh  —  EKS Migration · Multi-ambiente
#  Uso: ./scripts/deploy.sh <ambiente> <stack> <acción> [opciones]
#
#  Ambientes : dev | preprod | prod
#  Stacks    : 01-network | 02-eks-cluster | 03-workloads | 04-cicd | all
#  Acciones  : plan | apply | destroy | validate | output | test | fmt
#  Opciones  : --auto-approve | --target <res> | --dry-run | --no-color
# ═══════════════════════════════════════════════════════════════════════════════
set -euo pipefail

RED='\033[0;31m'; YEL='\033[1;33m'; GRN='\033[0;32m'; CYN='\033[0;36m'; BLD='\033[1m'; RST='\033[0m'
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
ENVS_DIR="$ROOT_DIR/envs"
TESTS_DIR="$ROOT_DIR/tests"
LOG_DIR="$ROOT_DIR/.logs"
STACKS=("01-network" "02-eks-cluster" "03-workloads" "04-cicd")
VALID_ENVS=("dev" "preprod" "prod")
AUTO_APPROVE=false; DRY_RUN=false; TARGET_ARG=""

log()  { echo -e "${BLD}[$1]${RST} $2"; }
info() { log "INFO " "${CYN}$*${RST}"; }
ok()   { log "OK   " "${GRN}$*${RST}"; }
warn() { log "WARN " "${YEL}$*${RST}"; }
err()  { log "ERROR" "${RED}$*${RST}" >&2; exit 1; }
run()  { [[ "$DRY_RUN" == true ]] && echo -e "  ${YEL}[dry]${RST} $*" || "$@"; }

[[ $# -lt 3 ]] && { echo "Uso: $(basename $0) <dev|preprod|prod> <stack|all> <plan|apply|destroy|validate|output|test|fmt>"; exit 1; }

ENV="$1"; STACK="$2"; ACTION="$3"; shift 3
while [[ $# -gt 0 ]]; do
  case "$1" in
    --auto-approve) AUTO_APPROVE=true ;;
    --dry-run)      DRY_RUN=true ;;
    --target)       shift; TARGET_ARG="--target=$1" ;;
    --no-color)     RED=''; YEL=''; GRN=''; CYN=''; BLD=''; RST='' ;;
  esac; shift
done

# Validaciones
valid_env=false; for e in "${VALID_ENVS[@]}"; do [[ "$e" == "$ENV" ]] && valid_env=true; done
[[ "$valid_env" == false ]] && err "Ambiente inválido: $ENV. Usa: dev|preprod|prod"
[[ "$ENV" == "prod" && "$AUTO_APPROVE" == true ]] && err "--auto-approve BLOQUEADO en producción"
[[ "$ENV" == "prod" && "$ACTION" == "destroy" ]] && {
  warn "⚠️  Vas a destruir infraestructura de PRODUCCIÓN"
  read -rp "   Escribe 'destruir-prod' para confirmar: " c
  [[ "$c" != "destruir-prod" ]] && { warn "Cancelado."; exit 0; }
}

TFVARS="$ENVS_DIR/$ENV.tfvars"
[[ -f "$TFVARS" ]] || err "No encontrado: $TFVARS"

get_var() { grep -E "^${1}\s*=" "$TFVARS" | head -1 | sed 's/.*=\s*//' | tr -d '"' | xargs; }
TF_BUCKET=$(get_var tf_state_bucket); TF_KMS=$(get_var tf_state_kms_key_arn)
TF_LOCK=$(get_var tf_lock_table);     TF_REGION=$(get_var aws_region)
[[ -z "$TF_BUCKET" ]] && err "tf_state_bucket no encontrado en $TFVARS"

operate() {
  local stack="$1"
  local sdir="$ROOT_DIR/$stack"
  local key="eks-migration-${ENV}/${stack}/terraform.tfstate"
  local planfile="$sdir/.terraform-${ENV}.tfplan"
  [[ -d "$sdir" ]] || err "Directorio no encontrado: $sdir"

  echo -e "\n${BLD}${CYN}━━━  $stack | $ENV | $ACTION  ━━━${RST}"
  mkdir -p "$LOG_DIR"

  info "Init backend..."
  run terraform -chdir="$sdir" init -reconfigure \
    -backend-config="bucket=$TF_BUCKET" \
    -backend-config="key=$key" \
    -backend-config="region=$TF_REGION" \
    -backend-config="encrypt=true" \
    ${TF_KMS:+-backend-config="kms_key_id=$TF_KMS"} \
    ${TF_LOCK:+-backend-config="dynamodb_table=$TF_LOCK"} \
    -input=false 2>&1 | tee "$LOG_DIR/${stack}-${ENV}-init.log"

  case "$ACTION" in
    validate)
      run terraform -chdir="$sdir" validate
      ok "Validación OK — $stack" ;;
    fmt)
      run terraform -chdir="$sdir" fmt -recursive
      ok "Formato aplicado — $stack" ;;
    plan)
      info "Calculando plan..."
      run terraform -chdir="$sdir" plan \
        -var-file="$TFVARS" ${TARGET_ARG:+$TARGET_ARG} \
        -out="$planfile" -input=false 2>&1 | tee "$LOG_DIR/${stack}-${ENV}-plan.log"
      ok "Plan guardado: $planfile" ;;
    apply)
      if [[ -f "$planfile" ]]; then
        [[ "$AUTO_APPROVE" == false ]] && { read -rp "  ¿Aplicar $stack en $ENV? [s/N]: " c; [[ "$c" != [sS] ]] && { warn "Cancelado."; return; }; }
        run terraform -chdir="$sdir" apply -input=false "$planfile" 2>&1 | tee "$LOG_DIR/${stack}-${ENV}-apply.log"
      else
        [[ "$AUTO_APPROVE" == false ]] && { read -rp "  ¿Ejecutar plan+apply para $stack/$ENV? [s/N]: " c; [[ "$c" != [sS] ]] && { warn "Cancelado."; return; }; }
        run terraform -chdir="$sdir" apply -var-file="$TFVARS" ${TARGET_ARG:+$TARGET_ARG} \
          ${AUTO_APPROVE:+-auto-approve} -input=false 2>&1 | tee "$LOG_DIR/${stack}-${ENV}-apply.log"
      fi
      ok "Apply completado — $stack/$ENV" ;;
    destroy)
      [[ "$AUTO_APPROVE" == false ]] && { read -rp "  ¿DESTRUIR $stack en $ENV? [s/N]: " c; [[ "$c" != [sS] ]] && { warn "Cancelado."; return; }; }
      run terraform -chdir="$sdir" destroy -var-file="$TFVARS" -auto-approve -input=false 2>&1 | tee "$LOG_DIR/${stack}-${ENV}-destroy.log"
      ok "Destroy completado — $stack/$ENV" ;;
    output)
      run terraform -chdir="$sdir" output -json ;;
    test)
      local tname
      tname=$(echo "$stack" | sed 's/[0-9]*-//')
      local tfile="$TESTS_DIR/$stack/test_${tname}.py"
      [[ -f "$tfile" ]] || { warn "Test no encontrado: $tfile"; return; }
      [[ -f "$planfile" ]] || err "Ejecuta primero: ./scripts/deploy.sh $ENV $stack plan"
      run terraform -chdir="$sdir" show -json "$planfile" > "$sdir/.${ENV}-plan.json"
      run python3 "$tfile" "$sdir/.${ENV}-plan.json"
      ok "Tests OK — $stack/$ENV" ;;
  esac
}

echo -e "\n${BLD}╔══════════════════════════════════════╗"
echo     "║  EKS Migration — Deploy              ║"
printf   "║  Ambiente: %-26s║\n" "$ENV"
printf   "║  Stack   : %-26s║\n" "$STACK"
printf   "║  Acción  : %-26s║\n" "$ACTION"
echo -e  "╚══════════════════════════════════════╝${RST}"

aws sts get-caller-identity --query Account --output text &>/dev/null || err "Credenciales AWS no configuradas"

if [[ "$STACK" == "all" ]]; then
  if [[ "$ACTION" == "destroy" ]]; then
    for (( i=${#STACKS[@]}-1; i>=0; i-- )); do operate "${STACKS[$i]}"; done
  else
    for s in "${STACKS[@]}"; do operate "$s"; done
  fi
else
  operate "$STACK"
fi

echo ""
ok "✅  '$ACTION' completado — $STACK / $ENV  |  Logs: $LOG_DIR/"
