# Terraform AWS Novelty Module

[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

Terraform module to deploy [Novelty](https://thatdot.com/) streaming graph on AWS ECS Fargate with an Application Load Balancer.

## Features

- **ECS Fargate** - Serverless container orchestration (no EC2 instances to manage)
- **Application Load Balancer** - HTTPS traffic distribution with health checks; HTTP redirects to HTTPS
- **Auto-discovery** - Automatically uses default VPC if none specified
- **HTTPS by Default** - A TLS policy from the CNSA 2.0 family (TLS 1.3, AES-256, ML-KEM-1024 key exchange with P-384 as the fallback), and an ECDSA P-384 ACM certificate the module issues for your domain
- **CloudWatch Integration** - Container logs with configurable retention
- **Container Insights** - Optional detailed container metrics
- **IAM Least Privilege** - Separate execution and task roles with minimal permissions
- **Secrets Management** - Native integration with AWS Secrets Manager and SSM Parameter Store
- **Production Ready** - Deployment circuit breaker, deletion protection, and proper tagging
- **Private ECR Support** - Pull images from your private ECR repository

## Architecture

```
                    Internet
                        |
                        v
              +-------------------+
              |        ALB        |
              | (Security Group)  |
              +-------------------+
                        |
                        v
              +-------------------+
              |    ECS Service    |
              | (Security Group)  |
              |                   |
              |  +-------------+  |
              |  | Novelty Task|  |
              |  +-------------+  |
              +-------------------+
                        |
                        v
              +-------------------+
              | CloudWatch Logs   |
              +-------------------+
```

## Prerequisites

Before using this module, you must:

1. **Have access to the Novelty Docker image** - Contact thatDot for access
2. **Push the image to your private ECR repository** - The module expects the image to be available in ECR
3. **Configure ECR authentication** - Ensure your ECS tasks can pull from your ECR repository
4. **Store your Novelty license key in AWS Secrets Manager** - See [License Key](#license-key)

### Setting up ECR

```bash
# Create an ECR repository (if you don't have one)
aws ecr create-repository --repository-name thatdot/novelty

# Authenticate Docker to ECR
aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin YOUR_ACCOUNT_ID.dkr.ecr.us-west-2.amazonaws.com

# Tag and push your image
docker tag thatdot/novelty:1.2.2 YOUR_ACCOUNT_ID.dkr.ecr.us-west-2.amazonaws.com/thatdot/novelty:1.2.2
docker push YOUR_ACCOUNT_ID.dkr.ecr.us-west-2.amazonaws.com/thatdot/novelty:1.2.2
```

## License Key

Novelty needs a license key to start. Keep it in AWS Secrets Manager and give the module the secret's ARN (the complete ARN, including the random suffix Secrets Manager adds to the name):

```bash
aws secretsmanager create-secret \
  --name novelty/license-key \
  --secret-string "$NOVELTY_LICENSE_KEY" \
  --query ARN --output text
```

```hcl
module "novelty" {
  # ...
  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"
}
```

Store the key as a plain string, as the command above does. If you keep it inside a JSON secret (the AWS console's key/value editor creates one), append `:<json-key>::` to the ARN, where `<json-key>` is the name of the JSON field holding the key (for example `...license-key-AbCdEf:license::`), so only that value is injected.

ECS reads the secret when a task starts and passes it to the container as the `CONFIG_FORCE_thatdot_novelty_license__key` environment variable, which Novelty reads as its `thatdot.novelty.license-key` setting. The module grants the task execution role read access to that secret. The key does not appear in the task definition or in the container logs, and it stays out of Terraform state as long as the secret's value is set outside Terraform (as above).

Two things follow from ECS fetching the secret at task start:

- The task's subnets need a route to Secrets Manager (or SSM): a NAT gateway, a public IP, or a `secretsmanager`/`ssm` VPC interface endpoint.
- Changing the secret's value does not restart running tasks. After rotating the key, run `aws ecs update-service --cluster <cluster> --service <service> --force-new-deployment`.

**Do not pass the license key through `java_opts` or `container_environment`.** Both are stored in plain text in the ECS task definition, and the JVM prints the full `JDK_JAVA_OPTIONS` value to the log every time the container starts.

## Quick Start

### Minimal Configuration

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name = "my-novelty"

  # Required: Your ECR image URI
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  # Required: ARN of the Secrets Manager secret holding your license key
  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  # HTTPS is on by default: the module issues a certificate for this domain
  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"
}

output "url" {
  value = module.novelty.alb_url
}
```

### Production Configuration

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name = "novelty-prod"
  environment  = "prod"

  # Required: Your ECR image URI
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  # Required: ARN of the Secrets Manager secret holding your license key
  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  # Custom VPC
  vpc_id     = "vpc-0123456789abcdef0"
  subnet_ids = ["subnet-111", "subnet-222"]

  # Container sizing
  container_cpu    = 4096
  container_memory = 8192

  # HTTPS (on by default)
  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"

  # Production settings
  enable_deletion_protection = true
  log_retention_days         = 30

  tags = {
    Team = "platform"
  }
}
```

## CNSA Level

CNSA is the NSA's suite of approved algorithms. CNSA 1.0 is the classical set: P-384, SHA-384, AES-256, and RSA 3072 or larger. CNSA 2.0 adds the post-quantum algorithms ML-KEM-1024 and ML-DSA-87.

The defaults of this version do not meet CNSA 1.0. This is what each setting gives, hop by hop:

| Hop                        | Setting                                                                                            | CNSA level                                                                                                                                                                                      |
| -------------------------- | -------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Client to load balancer    | `enable_https = false` (the default)                                                               | Not encrypted                                                                                                                                                                                   |
| Client to load balancer    | `enable_https = true`, default `ssl_policy`                                                        | Below CNSA 1.0. Clients that offer hybrid ML-KEM get post-quantum key exchange, but the policy also allows TLS 1.2, AES-128 and X25519                                                          |
| Client to load balancer    | `enable_https = true`, `ssl_policy = "ELBSecurityPolicy-TLS13-1-3-CNSA2-INTEROP1-FIPS-PQ-2026-07"` | CNSA 1.0 at minimum: TLS 1.3, AES-256-GCM and P-384 only. CNSA 2.0 key exchange (ML-KEM-1024) for clients that offer it                                                                         |
| Certificate                | The certificate you pass as `certificate_arn`                                                      | CNSA 1.0 with an ECDSA P-384 key, or RSA 3072 or larger. ACM issues RSA 2048 unless told otherwise, which is below CNSA 1.0. Never CNSA 2.0: a load balancer cannot serve an ML-DSA certificate |
| Load balancer to container | Always                                                                                             | Not encrypted: HTTP inside the VPC                                                                                                                                                              |

The highest level this version reaches is CNSA 1.0 or better between clients and the load balancer: set `enable_https`, pass a P-384 certificate, and set the CNSA policy above. The hop to the container stays unencrypted, so the deployment as a whole does not meet CNSA 1.0.

Most browsers today offer the hybrid `X25519MLKEM768` and not ML-KEM-1024. Under the CNSA policy they connect with classical P-384. Under the default policy they get post-quantum key exchange.

## Requirements

| Name      | Version       |
| --------- | ------------- |
| terraform | >= 1.5.0      |
| aws       | >= 5.0, < 6.0 |

The container health check runs under `bash` inside the container and needs no `curl` or `wget`, so it works with the minimal images as well as earlier ones.

## Providers

| Name | Version       |
| ---- | ------------- |
| aws  | >= 5.0, < 6.0 |

## Usage

See the [examples](./examples/) directory for complete usage examples:

- [Basic](./examples/basic/) - Minimal configuration with ECR image
- [Complete](./examples/complete/) - Production setup with all options

## Inputs

### Required

| Name              | Description                                                                            | Type     |
| ----------------- | -------------------------------------------------------------------------------------- | -------- |
| `project_name`    | Project name for resource naming (3-32 chars, alphanumeric with hyphens)               | `string` |
| `container_image` | Docker image URI from your ECR repository (e.g., 'account.dkr.ecr.region.amazonaws.com/thatdot/novelty:tag') | `string` |
| `license_key_secret_arn` | ARN of the Secrets Manager secret (or SSM parameter) holding the license key. See [License Key](#license-key) | `string` |

### Environment

| Name          | Description                               | Type          | Default |
| ------------- | ----------------------------------------- | ------------- | ------- |
| `environment` | Environment name (2-16 lowercase letters) | `string`      | `"dev"` |
| `tags`        | Additional tags for all resources         | `map(string)` | `{}`    |

### Network

| Name               | Description                                  | Type           | Default |
| ------------------ | -------------------------------------------- | -------------- | ------- |
| `vpc_id`           | VPC ID (uses default VPC if null)            | `string`       | `null`  |
| `subnet_ids`       | Subnet IDs (min 2, uses VPC subnets if null) | `list(string)` | `null`  |
| `assign_public_ip` | Assign public IP to ECS tasks                | `bool`         | `true`  |

### ECS Cluster

| Name                        | Description                                             | Type     | Default |
| --------------------------- | ------------------------------------------------------- | -------- | ------- |
| `cluster_name`              | ECS cluster name (defaults to `{project_name}-cluster`) | `string` | `null`  |
| `enable_container_insights` | Enable CloudWatch Container Insights                    | `bool`   | `true`  |

### ECS Service

| Name           | Description                                             | Type     | Default |
| -------------- | ------------------------------------------------------- | -------- | ------- |
| `service_name` | ECS service name (defaults to `{project_name}-service`) | `string` | `null`  |

### Container

| Name                    | Description                      | Type           | Default       |
| ----------------------- | -------------------------------- | -------------- | ------------- |
| `container_name`        | Container name                   | `string`       | `"novelty"`   |
| `container_port`        | Container port                   | `number`       | `8080`        |
| `container_cpu`         | CPU units (256-16384)            | `number`       | `2048`        |
| `container_memory`      | Memory in MB                     | `number`       | `4096`        |
| `container_environment` | Environment variables (plain text) | `list(object)` | `[]`        |
| `container_secrets`     | Secrets from SSM/Secrets Manager | `list(object)` | `[]`          |
| `java_opts`             | Additional JVM options, passed via `JDK_JAVA_OPTIONS`. Plain text and logged at startup: no secrets | `string` | `""` |

### Load Balancer

| Name                               | Description                        | Type     | Default                    |
| ---------------------------------- | ---------------------------------- | -------- | -------------------------- |
| `internal_alb`                     | Internal ALB (not internet-facing) | `bool`   | `false`                    |
| `health_check_path`                | Health check path                  | `string` | `"/api/v2/system/liveness"` |
| `health_check_interval`            | Health check interval (seconds)    | `number` | `30`                       |
| `health_check_timeout`             | Health check timeout (seconds)     | `number` | `5`                        |
| `health_check_healthy_threshold`   | Healthy threshold                  | `number` | `2`                        |
| `health_check_unhealthy_threshold` | Unhealthy threshold                | `number` | `3`                        |
| `health_check_grace_period`        | Startup grace period (seconds)     | `number` | `60`                       |
| `deregistration_delay`             | Deregistration delay (seconds)     | `number` | `30`                       |
| `enable_deletion_protection`       | Enable ALB deletion protection     | `bool`   | `false`                    |

### HTTPS

HTTPS is on by default and needs a certificate: set `domain_name` and `hosted_zone_id`, or set `create_certificate = false` and `certificate_arn`.

HTTPS ends at the load balancer. From there to the containers, traffic is plain HTTP inside your VPC, limited by security group to the load balancer.

| Name              | Description                                                                                     | Type     | Default                                                        |
| ----------------- | ----------------------------------------------------------------------------------------------- | -------- | -------------------------------------------------------------- |
| `enable_https`    | Serve HTTPS and redirect HTTP to it. Set `false` for plain HTTP                                 | `bool`   | `true`                                                         |
| `domain_name`     | Domain name. The module issues an ECDSA P-384 ACM certificate for it and creates its DNS record | `string` | `null`                                                         |
| `hosted_zone_id`  | Public Route53 hosted zone that serves `domain_name`                                            | `string` | `null`                                                         |
| `create_certificate` | Issue the certificate for `domain_name`. Set `false` to use your own | `bool` | `true` |
| `certificate_arn` | Existing ACM certificate. Requires `create_certificate = false` | `string` | `null` |
| `ssl_policy`      | TLS security policy. The default is CNSA 2.0; see [TLS Policy](#tls-policy)                     | `string` | `"ELBSecurityPolicy-TLS13-1-3-CNSA2-INTEROP1-FIPS-PQ-2026-07"` |

#### TLS Policy

The default policy is TLS 1.3 only and AES-256 only, with ML-KEM-1024 post-quantum key exchange and classical P-384 as the fallback.

- A client that offers ML-KEM-1024 gets post-quantum key exchange. Other clients fall back to P-384.
- A client that supports neither, such as one that offers only X25519, or one limited to TLS 1.2, cannot connect.
- To accept those clients, opt in to the hybrid post-quantum policy: `ssl_policy = "ELBSecurityPolicy-TLS13-1-2-PQ-2025-09"`.

### Logging

| Name                 | Description                     | Type     | Default |
| -------------------- | ------------------------------- | -------- | ------- |
| `log_retention_days` | CloudWatch log retention (days) | `number` | `7`     |

### Security

| Name                                    | Description                                                                                                             | Type           | Default         |
| --------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- | -------------- | --------------- |
| `alb_ingress_cidr_blocks`               | CIDR blocks allowed to access ALB                                                                                       | `list(string)` | `["0.0.0.0/0"]` |
| `additional_task_role_policy_arns`      | Additional IAM policies for task role                                                                                   | `list(string)` | `[]`            |
| `additional_execution_role_policy_arns` | Additional IAM policies for execution role                                                                              | `list(string)` | `[]`            |
| `secrets_kms_key_arns`                  | Customer managed KMS keys the execution role may decrypt secrets with. Secrets under the AWS managed keys need no entry | `list(string)` | `[]`            |

## Outputs

### Load Balancer

| Name               | Description                                      |
| ------------------ | ------------------------------------------------ |
| `alb_id`           | ALB ID                                           |
| `alb_arn`          | ALB ARN                                          |
| `alb_dns_name`     | ALB DNS name                                     |
| `alb_zone_id`      | ALB Route53 zone ID                              |
| `alb_url`          | Application URL                                  |
| `certificate_arn`  | ARN of the ACM certificate on the HTTPS listener |
| `target_group_arn` | Target group ARN                                 |

### ECS

| Name                           | Description              |
| ------------------------------ | ------------------------ |
| `ecs_cluster_id`               | ECS cluster ID           |
| `ecs_cluster_arn`              | ECS cluster ARN          |
| `ecs_cluster_name`             | ECS cluster name         |
| `ecs_service_id`               | ECS service ID           |
| `ecs_service_name`             | ECS service name         |
| `ecs_task_definition_arn`      | Task definition ARN      |
| `ecs_task_definition_family`   | Task definition family   |
| `ecs_task_definition_revision` | Task definition revision |

### CloudWatch

| Name                        | Description    |
| --------------------------- | -------------- |
| `cloudwatch_log_group_name` | Log group name |
| `cloudwatch_log_group_arn`  | Log group ARN  |

### IAM

| Name                           | Description         |
| ------------------------------ | ------------------- |
| `ecs_task_execution_role_arn`  | Execution role ARN  |
| `ecs_task_execution_role_name` | Execution role name |
| `ecs_task_role_arn`            | Task role ARN       |
| `ecs_task_role_name`           | Task role name      |

### Security Groups

| Name                          | Description                 |
| ----------------------------- | --------------------------- |
| `alb_security_group_id`       | ALB security group ID       |
| `ecs_tasks_security_group_id` | ECS tasks security group ID |

### Network

| Name         | Description |
| ------------ | ----------- |
| `vpc_id`     | VPC ID      |
| `subnet_ids` | Subnet IDs  |

## Examples

### Using with Custom VPC

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name    = "novelty"
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets
}
```

### With Environment Variables

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name    = "novelty"
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"

  # JVM options go through java_opts, which the module passes as JDK_JAVA_OPTIONS
  # (the variable the JVM reads; the image ignores JAVA_OPTS).
  # Keep the heap below container_memory (4096 MB by default).
  java_opts = "-Xms2g -Xmx3g"

  # Any Novelty setting can be set with a CONFIG_FORCE_* variable:
  # "." becomes "_" and "-" becomes "__".
  container_environment = [
    {
      name  = "CONFIG_FORCE_thatdot_novelty_webserver_address"
      value = "0.0.0.0"
    }
  ]
}
```

Values in `java_opts` and `container_environment` are stored in plain text. Use `container_secrets` for anything sensitive.

### With Secrets

The license key has its own input, `license_key_secret_arn` (see [License Key](#license-key)). Use `container_secrets` for any other secret; each `valueFrom` must be a full ARN.

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name    = "novelty"
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"

  container_secrets = [
    {
      name      = "DATABASE_PASSWORD"
      valueFrom = "arn:aws:secretsmanager:us-west-2:123456789012:secret:db-pass-AbCdEf"
    }
  ]
}
```

### With Your Own Certificate

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name    = "novelty"
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  # Use an existing certificate. With hosted_zone_id also set, the module still
  # creates the DNS record for domain_name.
  create_certificate = false
  certificate_arn    = "arn:aws:acm:us-west-2:123456789012:certificate/..."
  domain_name     = "novelty.example.com"
}
```

### With the Hybrid TLS Policy

```hcl
module "novelty" {
  source = "github.com/thatdot/terraform-aws-novelty?ref=v3.0.0"

  project_name    = "novelty"
  container_image = "<your-account-id>.dkr.ecr.<region>.amazonaws.com/thatdot/novelty:<tag>"

  license_key_secret_arn = "arn:aws:secretsmanager:us-west-2:123456789012:secret:novelty/license-key-AbCdEf"

  domain_name    = "novelty.example.com"
  hosted_zone_id = "Z0123456789ABCDEFGHIJ"

  # Accept clients that offer only X25519, or only TLS 1.2
  ssl_policy = "ELBSecurityPolicy-TLS13-1-2-PQ-2025-09"
}
```

## Upgrading

### From 2.x to 3.0

Version 3.0 makes the secure settings the defaults. Review each row before you upgrade.

| Change                                                         | What you must do                                                                                                                                             |
| -------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| HTTPS is on by default (`enable_https = true`)                 | Set `domain_name` and `hosted_zone_id`, or `create_certificate = false` and `certificate_arn`. To keep plain HTTP, set `enable_https = false`.                                                |
| The module issues the certificate and DNS record               | If you created them yourself, either keep passing `certificate_arn` and add `create_certificate = false`, or remove yours and let the module create them.                                         |
| `ssl_policy` defaults to a CNSA 2.0 policy                     | Nothing if your clients support TLS 1.3 with AES-256 and either ML-KEM-1024 or P-384. Otherwise set `ssl_policy = "ELBSecurityPolicy-TLS13-1-2-PQ-2025-09"`. |
| `kms:Decrypt` is no longer granted on every key                | If a secret is encrypted with a customer managed KMS key, list the key in `secrets_kms_key_arns`. Secrets under the AWS managed keys need nothing.           |
| `alb_url` reports `https://<domain_name>` when a domain is set | Update anything that parses this output.                                                                                                                     |

`create_certificate` is new in 3.0. `enable_https`, `certificate_arn`, `ssl_policy` and `secrets_kms_key_arns` all exist in 2.1. Set them explicitly there first, and the upgrade to 3.0 changes nothing for those settings.

### From Direct Terraform to Module

If you were previously using this as a standalone Terraform configuration:

1. Add provider configuration to your root module
2. Call this as a module instead of applying directly
3. Run `terraform state mv` commands to move resources into the module

## Contributing

Contributions are welcome! Please read the [contributing guidelines](CONTRIBUTING.md) first.

## License

Apache 2.0 - See [LICENSE](LICENSE) for details.

## Authors

- Your Organization

## Related Projects

- [Novelty](https://thatdot.com/) - Streaming graph for connected data
- [thatDot](https://thatdot.com/) - Company behind Novelty
