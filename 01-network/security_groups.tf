# ── EKS Control Plane ─────────────────────────────────────────────────────────
resource "aws_security_group" "eks_cluster" {
  provider    = aws.dev
  name        = "${var.environment}-sg-eks-cluster"
  description = "EKS control plane — comunicación con nodos"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.environment}-sg-eks-cluster" }
}

resource "aws_security_group_rule" "cluster_ingress_443_from_nodes" {
  provider                 = aws.dev
  type                     = "ingress"
  description              = "HTTPS desde nodos al API server"
  from_port                = 443; to_port = 443; protocol = "tcp"
  source_security_group_id = aws_security_group.eks_nodes.id
  security_group_id        = aws_security_group.eks_cluster.id
}

resource "aws_security_group_rule" "cluster_egress_kubelet" {
  provider                 = aws.dev
  type                     = "egress"
  description              = "Kubelet API en nodos"
  from_port                = 10250; to_port = 10250; protocol = "tcp"
  source_security_group_id = aws_security_group.eks_nodes.id
  security_group_id        = aws_security_group.eks_cluster.id
}

# ── EKS Nodos ─────────────────────────────────────────────────────────────────
resource "aws_security_group" "eks_nodes" {
  provider    = aws.dev
  name        = "${var.environment}-sg-eks-nodes"
  description = "Nodos EKS — trafico entre nodos y desde control plane"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "${var.environment}-sg-eks-nodes" }
}

resource "aws_security_group_rule" "nodes_ingress_self" {
  provider          = aws.dev
  type              = "ingress"
  description       = "Trafico inter-nodos"
  from_port         = 0; to_port = 0; protocol = "-1"
  self              = true
  security_group_id = aws_security_group.eks_nodes.id
}

resource "aws_security_group_rule" "nodes_ingress_kubelet" {
  provider                 = aws.dev
  type                     = "ingress"
  description              = "Kubelet desde control plane"
  from_port                = 10250; to_port = 10250; protocol = "tcp"
  source_security_group_id = aws_security_group.eks_cluster.id
  security_group_id        = aws_security_group.eks_nodes.id
}

resource "aws_security_group_rule" "nodes_ingress_https" {
  provider                 = aws.dev
  type                     = "ingress"
  description              = "HTTPS desde control plane"
  from_port                = 443; to_port = 443; protocol = "tcp"
  source_security_group_id = aws_security_group.eks_cluster.id
  security_group_id        = aws_security_group.eks_nodes.id
}

resource "aws_security_group_rule" "nodes_egress_all" {
  provider          = aws.dev
  type              = "egress"
  description       = "Egress sin restricciones"
  from_port         = 0; to_port = 0; protocol = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.eks_nodes.id
}

# ── EFS ───────────────────────────────────────────────────────────────────────
resource "aws_security_group" "efs" {
  provider    = aws.dev
  name        = "${var.environment}-sg-efs"
  description = "EFS — NFS solo desde nodos EKS"
  vpc_id      = aws_vpc.main.id
  ingress {
    description     = "NFS desde nodos"
    from_port       = 2049; to_port = 2049; protocol = "tcp"
    security_groups = [aws_security_group.eks_nodes.id]
  }
  tags = { Name = "${var.environment}-sg-efs" }
}

# ── Rancher ───────────────────────────────────────────────────────────────────
resource "aws_security_group" "rancher" {
  provider    = aws.dev
  name        = "${var.environment}-sg-rancher"
  description = "Rancher — HTTPS solo desde CIDRs corporativos"
  vpc_id      = aws_vpc.main.id
  ingress {
    description = "HTTPS corporativo"
    from_port   = 443; to_port = 443; protocol = "tcp"
    cidr_blocks = var.corporate_cidrs
  }
  egress {
    description = "HTTPS salida"
    from_port   = 443; to_port = 443; protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${var.environment}-sg-rancher" }
}

# ── Grafana ───────────────────────────────────────────────────────────────────
resource "aws_security_group" "grafana" {
  provider    = aws.dev
  name        = "${var.environment}-sg-grafana"
  description = "Grafana — puerto 3000 solo desde CIDRs corporativos"
  vpc_id      = aws_vpc.main.id
  ingress {
    description = "Grafana UI corporativo"
    from_port   = 3000; to_port = 3000; protocol = "tcp"
    cidr_blocks = var.corporate_cidrs
  }
  egress {
    description = "Egress sin restricciones"
    from_port   = 0; to_port = 0; protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "${var.environment}-sg-grafana" }
}
