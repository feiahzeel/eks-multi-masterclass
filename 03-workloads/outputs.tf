output "alb_controller_role_arn" { value = aws_iam_role.alb_controller.arn }
output "grafana_namespace"        { value = kubernetes_namespace.monitoring.metadata[0].name }
output "apps_namespace"           { value = kubernetes_namespace.apps.metadata[0].name }
