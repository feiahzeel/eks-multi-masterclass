# Backend dinámico — los valores se inyectan por deploy.sh via -backend-config
terraform {
  backend "s3" {}
}
