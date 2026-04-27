output "vpc_id"              { value = aws_vpc.main.id }
output "public_subnet_ids"   { value = [aws_subnet.public_az_a.id, aws_subnet.public_az_b.id] }
output "private_subnet_ids"  { value = [aws_subnet.private_az_a.id, aws_subnet.private_az_b.id] }
output "sg_eks_cluster_id"   { value = aws_security_group.eks_cluster.id }
output "sg_eks_nodes_id"     { value = aws_security_group.eks_nodes.id }
output "sg_efs_id"           { value = aws_security_group.efs.id }
output "sg_rancher_id"       { value = aws_security_group.rancher.id }
output "sg_grafana_id"       { value = aws_security_group.grafana.id }
