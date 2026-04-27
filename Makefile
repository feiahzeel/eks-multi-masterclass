SCRIPT := ./scripts/deploy.sh
.DEFAULT_GOAL := help

.PHONY: help \
  plan-dev apply-dev plan-preprod apply-preprod plan-prod apply-prod \
  plan-dev-network apply-dev-network test-dev-network \
  plan-dev-cluster apply-dev-cluster test-dev-cluster \
  plan-dev-workloads apply-dev-workloads plan-dev-cicd apply-dev-cicd \
  fmt validate-all

help:
	@echo ""
	@echo "  EKS Migration Multi-Ambiente — Comandos"
	@echo "  ─────────────────────────────────────────────────────"
	@echo "  make plan-dev               Plan todos los stacks en dev"
	@echo "  make apply-dev              Apply todos los stacks en dev"
	@echo "  make plan-preprod           Plan todos los stacks en preprod"
	@echo "  make apply-preprod          Apply todos los stacks en preprod"
	@echo "  make plan-prod              Plan todos los stacks en prod"
	@echo ""
	@echo "  make plan-dev-network       Plan 01-network en dev"
	@echo "  make apply-dev-network      Apply 01-network en dev"
	@echo "  make test-dev-network       Tests 01-network en dev"
	@echo "  make plan-dev-cluster       Plan 02-eks-cluster en dev"
	@echo "  make apply-dev-cluster      Apply 02-eks-cluster en dev"
	@echo "  make plan-dev-workloads     Plan 03-workloads en dev"
	@echo "  make plan-dev-cicd          Plan 04-cicd en dev"
	@echo ""
	@echo "  make fmt                    Formatear todos los archivos .tf"
	@echo "  make validate-all           Validar todos los stacks en dev"
	@echo ""

plan-dev:            ; $(SCRIPT) dev all plan
apply-dev:           ; $(SCRIPT) dev all apply
plan-preprod:        ; $(SCRIPT) preprod all plan
apply-preprod:       ; $(SCRIPT) preprod all apply
plan-prod:           ; $(SCRIPT) prod all plan
apply-prod:          ; $(SCRIPT) prod all apply

plan-dev-network:    ; $(SCRIPT) dev 01-network plan
apply-dev-network:   ; $(SCRIPT) dev 01-network apply --auto-approve
test-dev-network:    ; $(SCRIPT) dev 01-network test

plan-dev-cluster:    ; $(SCRIPT) dev 02-eks-cluster plan
apply-dev-cluster:   ; $(SCRIPT) dev 02-eks-cluster apply --auto-approve
test-dev-cluster:    ; $(SCRIPT) dev 02-eks-cluster test

plan-dev-workloads:  ; $(SCRIPT) dev 03-workloads plan
apply-dev-workloads: ; $(SCRIPT) dev 03-workloads apply --auto-approve

plan-dev-cicd:       ; $(SCRIPT) dev 04-cicd plan
apply-dev-cicd:      ; $(SCRIPT) dev 04-cicd apply --auto-approve

fmt:
	@for s in 01-network 02-eks-cluster 03-workloads 04-cicd modules; do \
	  echo "→ fmt $$s"; terraform fmt -recursive $$s 2>/dev/null || true; done
	@echo "✓ Formato aplicado"

validate-all:
	@for s in 01-network 02-eks-cluster 03-workloads 04-cicd; do \
	  $(SCRIPT) dev $$s validate; done
	@echo "✓ Todos los stacks validados"
