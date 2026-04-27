#!/usr/bin/env python3
"""Tests de propiedades — Stack 03-workloads. Uso: python3 test_workloads.py plan.json"""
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

print("\n══ 03-workloads Tests ══")

print("\n[U1] ALB Controller")
check("IAM role ALB controller existe", any("alb" in r["name"] for r in bytype(res,"aws_iam_role")))
check("IAM policy ALB controller existe", any("alb" in r["name"] for r in bytype(res,"aws_iam_policy")))
helm = bytype(res,"helm_release")
check("Helm release ALB controller existe", any("alb" in r["name"] for r in helm))

print("\n[U2] Grafana")
check("Helm release Grafana existe", any("grafana" in r["name"] for r in helm))

print("\n[U3] Namespaces")
ns = bytype(res,"kubernetes_namespace")
check("Namespace monitoring existe", any("monitoring" in r["name"] for r in ns))
check("Namespace apps existe", any("apps" in r["name"] for r in ns))

print("\n[U4] Apps piloto")
deployments = bytype(res,"kubernetes_deployment")
check("Al menos 10 deployments piloto", len(deployments)>=10, f"Encontrados: {len(deployments)}")
services = bytype(res,"kubernetes_service")
check("Al menos 10 services piloto", len(services)>=10)

passed = sum(1 for _,ok in results if ok)
print(f"\n{'='*40}\n  {passed}/{len(results)} tests pasaron\n{'='*40}")
sys.exit(0 if passed==len(results) else 1)
