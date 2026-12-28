# Basic Example

Simplest deployment of Novelty on AWS ECS Fargate with minimal configuration.

## Prerequisites

- AWS CLI configured with credentials
- Terraform >= 1.5.0
- Default VPC in the target region
- A public Route53 hosted zone for your domain
- Novelty Docker image pushed to your private ECR repository
- Novelty license key stored in AWS Secrets Manager (see [License Key](../../README.md#license-key)); you pass the secret's ARN as `license_key_secret_arn`

## Usage

1. Create `terraform.tfvars`:

```hcl
container_image        = "YOUR_ACCOUNT_ID.dkr.ecr.us-west-2.amazonaws.com/thatdot/novelty:1.2.2"
license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"
domain_name            = "novelty.example.com"
hosted_zone_id         = "Z0123456789ABCDEFGHIJ"

# Opens the load balancer to the internet: narrow this to your own IPv4 ranges
alb_ingress_cidr_blocks = ["0.0.0.0/0"]
```

2. Deploy:

```bash
terraform init
terraform plan
terraform apply
```

After deployment, access Novelty at the URL shown in outputs:

```bash
terraform output url
```

## Cleanup

```bash
terraform destroy
```

## What Gets Created

- ECS Fargate cluster with Container Insights
- ECS service running 1 Novelty container (2 vCPU, 4 GB)
- Internet-facing Application Load Balancer: HTTPS on 443 under a CNSA 2.0 policy, and HTTP on 80 redirecting to it
- ACM certificate with an ECDSA P-384 key, and Route53 records for validation and for your domain
- Security groups for ALB and ECS tasks
- CloudWatch log group
- IAM roles for task execution

## Outputs

| Name                 | Description               |
| -------------------- | ------------------------- |
| url                  | URL to access Novelty     |
| alb_dns_name         | ALB DNS name              |
| ecs_cluster_name     | ECS cluster name          |
| ecs_service_name     | ECS service name          |
| cloudwatch_log_group | CloudWatch log group name |

## CNSA Level

This example uses the module's defaults: CNSA 1.0 algorithms on every hop, and CNSA 2.0 key exchange (ML-KEM-1024) between clients and the load balancer for clients that offer it.

See [CNSA Level](../../README.md#cnsa-level) in the module README for each hop, the limits, and the settings that lower the level.

## Next Steps

See the [complete example](../complete/) for custom VPCs, your own certificate, and advanced configuration.
