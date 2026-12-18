# -----------------------------------------------------------------------------
# Variables for Post-Quantum TLS Example
# -----------------------------------------------------------------------------
# Copy terraform.tfvars.example to terraform.tfvars and customize.
# -----------------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region for deployment"
  type        = string
  default     = "us-west-2"
}

variable "container_image" {
  description = "Docker image to run in the ECS task (e.g., '<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>')."
  type        = string
}

variable "license_key_secret_arn" {
  description = "ARN of the AWS Secrets Manager secret that holds the Novelty license key. Create it outside Terraform so the key never enters Terraform variables or state."
  type        = string
}

variable "java_opts" {
  description = "Additional JVM options for Novelty (plain text, logged at startup: no secrets)."
  type        = string
  default     = ""
}

variable "domain_name" {
  description = "Domain name for Novelty (e.g., 'novelty.example.com'). The certificate and DNS record are created for it."
  type        = string
}

variable "hosted_zone_id" {
  description = "ID of the public Route53 hosted zone that serves domain_name."
  type        = string
}
