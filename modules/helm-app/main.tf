variable "app_name"    { type = string }
variable "namespace"   { type = string }
variable "image"       { type = string }
variable "image_tag"   { type = string; default = "latest" }
variable "replicas"    { type = number; default = 1 }
variable "port"        { type = number; default = 80 }
variable "environment" { type = string }

resource "kubernetes_deployment" "app" {
  metadata {
    name      = var.app_name
    namespace = var.namespace
    labels    = { app = var.app_name; environment = var.environment }
  }
  spec {
    replicas = var.replicas
    selector { match_labels = { app = var.app_name } }
    template {
      metadata { labels = { app = var.app_name; environment = var.environment } }
      spec {
        container {
          name  = var.app_name
          image = "${var.image}:${var.image_tag}"
          port  { container_port = var.port }
          resources {
            requests = { cpu = "50m";  memory = "64Mi" }
            limits   = { cpu = "200m"; memory = "128Mi" }
          }
          liveness_probe {
            http_get { path = "/"; port = var.port }
            initial_delay_seconds = 10
            period_seconds        = 30
          }
        }
        toleration {
          key      = "dedicated"
          value    = "apps"
          operator = "Equal"
          effect   = "NoSchedule"
        }
        node_selector = { role = "apps" }
      }
    }
  }
}

resource "kubernetes_service" "app" {
  metadata {
    name      = var.app_name
    namespace = var.namespace
    labels    = { app = var.app_name }
  }
  spec {
    selector = { app = var.app_name }
    port { port = 80; target_port = var.port; protocol = "TCP" }
    type = "ClusterIP"
  }
}
