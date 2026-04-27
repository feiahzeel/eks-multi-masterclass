#!/usr/bin/env python3
"""Tests de propiedades — Stack 02-eks-cluster. Uso: python3 test_eks-cluster.py plan.json"""
import json, sys

PASS = "\033[32m✔\033[0m"; FAIL = "\033[31m✘\033[0m"
results = []

def check(name, condition, detail=""):
    print(f"  {PASS if condition else FAIL}  {name}")
    if not condition and detail: print(f"       ↳ {detail}")
    results.append((name, condition))

def resources(plan):
    res = []
    def _c(m): res.extend(m.get("resources",[])); [_c(c) for c in m.get("child_modules",[])]
    _c(plan.get("planned_values",{}).get("root_module",{}))
    return res

def bytype(res, t): return [r for r in res if r.get("type")==t]

plan = json.load(open(sys.argv[1])) if len(sys.argv)>1 else {}
res  = resources(plan)
TAGS = {"Environment","Project","ManagedBy","Owner","CostCenter"}

print("\n══ 02-eks-cluster Tests ══")

print("\n[P1] Tags obligatorios")
for r in res:
    tags = r.get("values",{}).get("tags",{}) or {}
    missing = TAGS - set(tags.keys())
    check(f"Tags {r['type']}.{r['name']}", not missing, f"Faltan: {missing}")

print("\n[U1] IAM")
roles = bytype(res,"aws_iam_role")
check("IAM role cluster existe", any("cluster" in r["name"] for r in roles))
check("IAM role nodes existe",   any("nodes"   in r["name"] for r in roles))
check("OIDC provider existe", len(bytype(res,"aws_iam_openid_connect_provider"))>=1)

print("\n[U2] EKS")
clusters = bytype(res,"aws_eks_cluster")
check("Cluster EKS existe", len(clusters)>=1)
if clusters:
    cfg = clusters[0].get("values",{})
    check("Endpoint privado habilitado", cfg.get("vpc_config",[{}])[0].get("endpoint_private_access",False))
    check("Endpoint público deshabilitado", not cfg.get("vpc_config",[{}])[0].get("endpoint_public_access",True))
    logs = cfg.get("enabled_cluster_log_types",[])
    check("Logs de auditoría habilitados", "audit" in logs, f"Logs: {logs}")

print("\n[U3] Node Groups")
ngs = bytype(res,"aws_eks_node_group")
check("Al menos 2 node groups (apps, db)", len(ngs)>=2)
for ng in ngs:
    sc = ng.get("values",{}).get("scaling_config",[{}])
    if sc: check(f"NG {ng['name']} tiene scaling_config", sc[0].get("max_size",0)>0)

print("\n[U4] EFS")
check("EFS file system existe", len(bytype(res,"aws_efs_file_system"))>=1)
check("EFS mount targets >= 2 AZs", len(bytype(res,"aws_efs_mount_target"))>=2)

passed = sum(1 for _,ok in results if ok)
print(f"\n{'='*40}\n  {passed}/{len(results)} tests pasaron\n{'='*40}")
sys.exit(0 if passed==len(results) else 1)
