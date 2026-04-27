# EKS Migration — Infraestructura Multi-Ambiente

Migración de ~100 aplicaciones a Amazon EKS para **Dev**, **Preproducción** y **Producción**.

## Estructura

```
eks-migration/
├── 01-network/          # VPC, subnets, TGW, Security Groups
├── 02-eks-cluster/      # EKS, IAM, Node Groups, EFS, StorageClass
├── 03-workloads/        # ALB Controller, Grafana, 10 apps piloto
├── 04-cicd/             # CodeCommit, CodeBuild, CodePipeline, SNS
├── modules/helm-app/    # Módulo reutilizable para apps Kubernetes
├── envs/
│   ├── dev.tfvars       # Variables de desarrollo
│   ├── preprod.tfvars   # Variables de preproducción
│   └── prod.tfvars      # Variables de producción
├── tests/               # Tests de propiedades por stack
├── scripts/deploy.sh    # Script de despliegue
└── Makefile             # Atajos de comandos
```

## Diferencias por ambiente

| Parámetro           | Dev           | Preprod        | Prod               |
|---------------------|---------------|----------------|--------------------|
| VPC CIDR            | 10.10.0.0/16  | 10.20.0.0/16   | 10.30.0.0/16       |
| Instancias apps     | m6i.xlarge    | m6i.2xlarge    | m6i.4xlarge        |
| Nodos min/max       | 1 / 4         | 2 / 6          | 3 / 10             |
| K8s version         | 1.29          | 1.29           | 1.28 (estable)     |
| Aprobación CI/CD    | Automática    | 1 aprobador    | 2 aprobadores      |

## Primeros pasos

```bash
# 1. Editar variables con tus valores reales
nano envs/dev.tfvars

# 2. Configurar credenciales AWS
export AWS_PROFILE=my-profile

# 3. Dar permisos al script
chmod +x scripts/deploy.sh

# 4. Desplegar en dev (orden correcto de dependencias)
./scripts/deploy.sh dev 01-network    plan
./scripts/deploy.sh dev 01-network    apply --auto-approve
./scripts/deploy.sh dev 01-network    test

./scripts/deploy.sh dev 02-eks-cluster plan
./scripts/deploy.sh dev 02-eks-cluster apply --auto-approve

./scripts/deploy.sh dev 03-workloads  plan
./scripts/deploy.sh dev 03-workloads  apply --auto-approve

./scripts/deploy.sh dev 04-cicd       plan
./scripts/deploy.sh dev 04-cicd       apply --auto-approve
```

## Comandos del script

```
./scripts/deploy.sh <ambiente> <stack> <acción> [opciones]

Ambientes : dev | preprod | prod
Stacks    : 01-network | 02-eks-cluster | 03-workloads | 04-cicd | all
Acciones  : plan | apply | destroy | validate | output | test | fmt

Opciones  :
  --auto-approve   Sin confirmación interactiva (BLOQUEADO en prod)
  --target <res>   Limita a un recurso específico
  --dry-run        Muestra comandos sin ejecutar
  --no-color       Sin colores (útil en CI)
```

## Seguridad

- `--auto-approve` bloqueado en producción
- `destroy` en producción requiere escribir `"destruir-prod"`
- Estado Terraform cifrado con KMS + lock DynamoDB
- Passwords deben migrarse a AWS SSM Parameter Store en prod
