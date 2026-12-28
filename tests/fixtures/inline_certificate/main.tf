# Test fixture: the certificate is created in the same configuration as the
# module, so its ARN is unknown at plan time and the module must still plan.

variable "container_image" {
  type = string
}

resource "aws_acm_certificate" "own" {
  domain_name       = "novelty.example.com"
  validation_method = "DNS"
}

module "novelty" {
  source = "../../../"

  project_name           = "novelty-inline-cert"
  container_image        = var.container_image
  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  create_certificate = false
  certificate_arn    = aws_acm_certificate.own.arn

  alb_ingress_cidr_blocks = ["10.0.0.0/8"]
}
