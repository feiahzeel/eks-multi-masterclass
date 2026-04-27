#!/usr/bin/env python3
"""Tests de propiedades — Stack 01-network. Uso: python3 test_network.py plan.json"""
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
def byname(res, t, n): return next((r for r in res if r.get("type")==t and n in r.get("name","")), None)

plan = json.load(open(sys.argv[1])) if len(sys.argv)>1 else {}
res  = resources(plan)
TAGS = {"Environment","Project","ManagedBy","Owner","CostCenter"}

print("\n══ 01-network Tests ══")

print("\n[P1] Tags obligatorios")
for r in res:
    tags = r.get("values",{}).get("tags",{}) or {}
    missing = TAGS - set(tags.keys())
    check(f"Tags {r['type']}.{r['name']}", not missing, f"Faltan: {missing}")

print("\n[P2] Subnets ALB")
for s in bytype(res,"aws_subnet"):
    tags = s.get("values",{}).get("tags",{}) or {}
    if "public" in s["name"]:
        check(f"Subnet pública {s['name']} tag elb=1", tags.get("kubernetes.io/role/elb")=="1")
    elif "private" in s["name"]:
        check(f"Subnet privada {s['name']} tag internal-elb=1", tags.get("kubernetes.io/role/internal-elb")=="1")

print("\n[U1] Red")
check("IGW existe", len(bytype(res,"aws_internet_gateway"))>=1)
check("TGW attachment existe", len(bytype(res,"aws_ec2_transit_gateway_vpc_attachment"))>=1)
check("TGW accepter existe", len(bytype(res,"aws_ec2_transit_gateway_vpc_attachment_accepter"))>=1)
check("Sin NAT Gateway (DEV usa TGW)", len(bytype(res,"aws_nat_gateway"))==0)

print("\n[U2] Security Groups")
for sg in ["eks_cluster","eks_nodes","efs","rancher","grafana"]:
    check(f"SG '{sg}' existe", byname(res,"aws_security_group",sg) is not None)

passed = sum(1 for _,ok in results if ok)
print(f"\n{'='*40}\n  {passed}/{len(results)} tests pasaron\n{'='*40}")
sys.exit(0 if passed==len(results) else 1)
