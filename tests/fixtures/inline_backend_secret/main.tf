# Test fixture: the backend TLS secret is created in the same configuration as
# the module, so its ARN is unknown at plan time and the module must still plan.

variable "container_image" {
  type = string
}

resource "aws_secretsmanager_secret" "backend_tls" {
  name = "novelty-test/backend-tls"
}

module "novelty" {
  source = "../../../"

  project_name           = "novelty-inline-backend"
  container_image        = var.container_image
  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  alb_ingress_cidr_blocks = ["203.0.113.0/24"]

  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"

  create_backend_tls_certificate = false
  backend_tls_secret_arn         = aws_secretsmanager_secret.backend_tls.arn
}
