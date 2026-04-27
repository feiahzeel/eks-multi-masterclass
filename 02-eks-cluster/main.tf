# ── Leer outputs del stack 01-network ─────────────────────────────────────────
data "terraform_remote_state" "network" {
  backend = "s3"
  config = {
    bucket = var.tf_state_bucket
    key    = local.network_state_key
    region = var.aws_region
  }
}

locals {
  vpc_id             = data.terraform_remote_state.network.outputs.vpc_id
  private_subnet_ids = data.terraform_remote_state.network.outputs.private_subnet_ids
  sg_cluster_id      = data.terraform_remote_state.network.outputs.sg_eks_cluster_id
  sg_nodes_id        = data.terraform_remote_state.network.outputs.sg_eks_nodes_id
}

# ── IAM Role — EKS Control Plane ──────────────────────────────────────────────
resource "aws_iam_role" "eks_cluster" {
  provider = aws.dev
  name     = "${var.environment}-eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
    }]
  })
  tags = { Name = "${var.environment}-eks-cluster-role" }
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  provider   = aws.dev
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_iam_role_policy_attachment" "eks_vpc_resource_controller" {
  provider   = aws.dev
  role       = aws_iam_role.eks_cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"
}

# ── IAM Role — Node Groups ─────────────────────────────────────────────────────
resource "aws_iam_role" "eks_nodes" {
  provider = aws.dev
  name     = "${var.environment}-eks-nodes-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
  tags = { Name = "${var.environment}-eks-nodes-role" }
}

locals {
  node_policies = [
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
    "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
  ]
}

resource "aws_iam_role_policy_attachment" "node_policies" {
  provider   = aws.dev
  for_each   = toset(local.node_policies)
  role       = aws_iam_role.eks_nodes.name
  policy_arn = each.value
}

# ── EKS Cluster ───────────────────────────────────────────────────────────────
resource "aws_eks_cluster" "main" {
  provider = aws.dev
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.eks_cluster.arn

  vpc_config {
    subnet_ids              = local.private_subnet_ids
    security_group_ids      = [local.sg_cluster_id]
    endpoint_private_access = true
    endpoint_public_access  = false
  }

  kubernetes_network_config {
    service_cidr = "172.20.0.0/16"
  }

  enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy,
    aws_iam_role_policy_attachment.eks_vpc_resource_controller,
  ]
  tags = { Name = var.cluster_name }
}

# ── OIDC Provider (para IRSA) ──────────────────────────────────────────────────
data "tls_certificate" "eks_oidc" {
  url = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "eks" {
  provider        = aws.dev
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks_oidc.certificates[0].sha1_fingerprint]
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer
  tags            = { Name = "${var.cluster_name}-oidc" }
}

# ── Node Group: Apps ──────────────────────────────────────────────────────────
resource "aws_eks_node_group" "apps" {
  provider        = aws.dev
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.environment}-ng-apps"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  subnet_ids      = local.private_subnet_ids
  instance_types  = [var.apps_instance_type]
  ami_type        = "AL2_x86_64"
  capacity_type   = "ON_DEMAND"

  scaling_config {
    min_size     = var.apps_min_size
    desired_size = var.apps_desired_size
    max_size     = var.apps_max_size
  }

  update_config { max_unavailable = 1 }

  labels = {
    role        = "apps"
    environment = var.environment
  }

  taint {
    key    = "dedicated"
    value  = "apps"
    effect = "NO_SCHEDULE"
  }

  depends_on = [aws_iam_role_policy_attachment.node_policies]
  tags       = { Name = "${var.environment}-ng-apps" }
}

# ── Node Group: DB / Stateful ─────────────────────────────────────────────────
resource "aws_eks_node_group" "db" {
  provider        = aws.dev
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.environment}-ng-db"
  node_role_arn   = aws_iam_role.eks_nodes.arn
  subnet_ids      = local.private_subnet_ids
  instance_types  = [var.db_instance_type]
  ami_type        = "AL2_x86_64"
  capacity_type   = "ON_DEMAND"

  scaling_config {
    min_size     = var.db_min_size
    desired_size = var.db_desired_size
    max_size     = var.db_max_size
  }

  update_config { max_unavailable = 1 }

  labels = {
    role        = "db"
    environment = var.environment
  }

  taint {
    key    = "dedicated"
    value  = "db"
    effect = "NO_SCHEDULE"
  }

  depends_on = [aws_iam_role_policy_attachment.node_policies]
  tags       = { Name = "${var.environment}-ng-db" }
}

# ── EFS (almacenamiento compartido persistente) ───────────────────────────────
resource "aws_efs_file_system" "main" {
  provider         = aws.dev
  encrypted        = true
  performance_mode = "generalPurpose"
  throughput_mode  = "bursting"
  tags             = { Name = "${var.environment}-efs" }
}

resource "aws_efs_mount_target" "az_a" {
  provider        = aws.dev
  file_system_id  = aws_efs_file_system.main.id
  subnet_id       = local.private_subnet_ids[0]
  security_groups = [data.terraform_remote_state.network.outputs.sg_efs_id]
}

resource "aws_efs_mount_target" "az_b" {
  provider        = aws.dev
  file_system_id  = aws_efs_file_system.main.id
  subnet_id       = local.private_subnet_ids[1]
  security_groups = [data.terraform_remote_state.network.outputs.sg_efs_id]
}

# ── StorageClass EFS ──────────────────────────────────────────────────────────
resource "kubernetes_storage_class" "efs" {
  metadata { name = "efs-sc" }
  storage_provisioner    = "efs.csi.aws.com"
  reclaim_policy         = "Retain"
  volume_binding_mode    = "WaitForFirstConsumer"
  allow_volume_expansion = true

  parameters = {
    provisioningMode = "efs-ap"
    fileSystemId     = aws_efs_file_system.main.id
    directoryPerms   = "700"
  }

  depends_on = [aws_eks_node_group.apps]
}
