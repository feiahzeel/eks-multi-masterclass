#!/usr/bin/env python3
"""Tests de propiedades — Stack 04-cicd. Uso: python3 test_cicd.py plan.json"""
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

print("\n══ 04-cicd Tests ══")

print("\n[P1] Tags obligatorios")
for r in res:
    tags = r.get("values",{}).get("tags",{}) or {}
    missing = TAGS - set(tags.keys())
    check(f"Tags {r['type']}.{r['name']}", not missing, f"Faltan: {missing}")

print("\n[U1] CodeCommit")
repos = bytype(res,"aws_codecommit_repository")
check("Repositorio CodeCommit existe", len(repos)>=1)

print("\n[U2] S3 Artifacts")
buckets = bytype(res,"aws_s3_bucket")
check("Bucket de artefactos existe", len(buckets)>=1)
enc = bytype(res,"aws_s3_bucket_server_side_encryption_configuration")
check("Bucket cifrado con KMS", len(enc)>=1)
pub = bytype(res,"aws_s3_bucket_public_access_block")
check("Acceso público bloqueado", len(pub)>=1)

print("\n[U3] CodeBuild")
cb = bytype(res,"aws_codebuild_project")
check("Project plan existe",  any("plan"  in r["name"] for r in cb))
check("Project apply existe", any("apply" in r["name"] for r in cb))

print("\n[U4] CodePipeline")
pipelines = bytype(res,"aws_codepipeline")
check("Pipeline existe", len(pipelines)>=1)

print("\n[U5] SNS")
check("SNS topic existe", len(bytype(res,"aws_sns_topic"))>=1)

passed = sum(1 for _,ok in results if ok)
print(f"\n{'='*40}\n  {passed}/{len(results)} tests pasaron\n{'='*40}")
sys.exit(0 if passed==len(results) else 1)
