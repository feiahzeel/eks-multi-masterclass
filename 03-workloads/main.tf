# ── IAM Role para AWS Load Balancer Controller (IRSA) ─────────────────────────
data "aws_caller_identity" "current" { provider = aws.dev }

resource "aws_iam_policy" "alb_controller" {
  provider    = aws.dev
  name        = "${var.environment}-alb-controller-policy"
  description = "Permisos para AWS Load Balancer Controller"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["iam:CreateServiceLinkedRole"]
        Resource = "*"
        Condition = {
          StringEquals = {
            "iam:AWSServiceName" = "elasticloadbalancing.amazonaws.com"
          }
        }
      },
      {
        Effect   = "Allow"
        Action   = [
          "ec2:DescribeAccountAttributes", "ec2:DescribeAddresses",
          "ec2:DescribeAvailabilityZones", "ec2:DescribeInternetGateways",
          "ec2:DescribeVpcs", "ec2:DescribeSubnets",
          "ec2:DescribeSecurityGroups", "ec2:DescribeInstances",
          "ec2:DescribeNetworkInterfaces", "ec2:DescribeTags",
          "ec2:GetCoipPoolUsage", "ec2:DescribeCoipPools",
          "elasticloadbalancing:*",
          "acm:ListCertificates", "acm:DescribeCertificate",
          "cognito-idp:DescribeUserPoolClient",
          "waf-regional:*", "wafv2:*",
          "shield:GetSubscriptionState", "shield:DescribeProtection",
          "iam:GetServerCertificate", "iam:ListServerCertificates",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role" "alb_controller" {
  provider = aws.dev
  name     = "${var.environment}-alb-controller-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRoleWithWebIdentity"
      Principal = {
        Federated = data.terraform_remote_state.eks.outputs.oidc_provider_arn
      }
      Condition = {
        StringEquals = {
          "${data.terraform_remote_state.eks.outputs.oidc_provider_url}:sub" = "system:serviceaccount:kube-system:aws-load-balancer-controller"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "alb_controller" {
  provider   = aws.dev
  role       = aws_iam_role.alb_controller.name
  policy_arn = aws_iam_policy.alb_controller.arn
}

# ── Helm: AWS Load Balancer Controller ─────────────────────────────────────────
resource "kubernetes_service_account" "alb_controller" {
  metadata {
    name      = "aws-load-balancer-controller"
    namespace = "kube-system"
    annotations = {
      "eks.amazonaws.com/role-arn" = aws_iam_role.alb_controller.arn
    }
  }
}

resource "helm_release" "alb_controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  namespace  = "kube-system"
  version    = "1.7.2"

  set { name = "clusterName";                          value = var.cluster_name }
  set { name = "serviceAccount.create";               value = "false" }
  set { name = "serviceAccount.name";                 value = "aws-load-balancer-controller" }
  set { name = "region";                              value = var.aws_region }
  set { name = "vpcId";                              value = data.terraform_remote_state.network.outputs.vpc_id }
  set { name = "replicaCount";                        value = "2" }

  depends_on = [kubernetes_service_account.alb_controller]
}

# ── Namespace monitoring ───────────────────────────────────────────────────────
resource "kubernetes_namespace" "monitoring" {
  metadata {
    name   = "monitoring"
    labels = { environment = var.environment }
  }
}

# ── Helm: Grafana ──────────────────────────────────────────────────────────────
resource "helm_release" "grafana" {
  name       = "grafana"
  repository = "https://grafana.github.io/helm-charts"
  chart      = "grafana"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name
  version    = "7.3.0"

  set { name = "adminPassword";             value = var.grafana_admin_password }
  set { name = "persistence.enabled";       value = "true" }
  set { name = "persistence.size";          value = "${var.grafana_ebs_size_gb}Gi" }
  set { name = "persistence.storageClassName"; value = "gp3" }
  set { name = "service.type";              value = "ClusterIP" }
  set { name = "ingress.enabled";           value = "true" }
  set { name = "ingress.ingressClassName";  value = "alb" }
  set {
    name  = "ingress.annotations.kubernetes\\.io/ingress\\.class"
    value = "alb"
  }
  set { name = "resources.requests.memory"; value = "256Mi" }
  set { name = "resources.requests.cpu";    value = "100m" }
  set { name = "resources.limits.memory";   value = "512Mi" }

  depends_on = [helm_release.alb_controller]
}

# ── Namespace pilot apps ───────────────────────────────────────────────────────
resource "kubernetes_namespace" "apps" {
  metadata {
    name   = "apps"
    labels = { environment = var.environment }
  }
}

# ── Módulo helm-app: 10 aplicaciones piloto ───────────────────────────────────
locals {
  pilot_apps = {
    "app-01" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-02" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-03" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-04" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-05" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-06" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-07" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-08" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-09" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
    "app-10" = { image = "nginx", tag = "1.25", replicas = 1, port = 80 }
  }
}

module "pilot_apps" {
  for_each    = local.pilot_apps
  source      = "../modules/helm-app"
  app_name    = each.key
  namespace   = kubernetes_namespace.apps.metadata[0].name
  image       = each.value.image
  image_tag   = each.value.tag
  replicas    = each.value.replicas
  port        = each.value.port
  environment = var.environment

  depends_on = [helm_release.alb_controller]
}
