# Networking Module

This module builds the network foundation for the platform: one VPC across two Availability Zones, public subnets for the load balancer, private subnets for the ECS Fargate tasks, and VPC endpoints that let the private tasks reach the AWS services they need — with no NAT Gateway and no route to the internet.

## What it creates

| Resource | Purpose |
|---|---|
| VPC | The isolated network. DNS support and DNS hostnames are both enabled; private DNS for the interface endpoints depends on them. |
| Internet Gateway | Internet entry point for the public subnets only. |
| Public subnets (one per AZ) | Host the Application Load Balancer. |
| Private subnets (one per AZ) | Host the ECS Fargate tasks. No public IPs, no internet route. |
| Public route table | Default route to the Internet Gateway, associated with the public subnets. |
| Private route table | No default route at all. Associated with the private subnets. |
| Interface VPC endpoints | `ecr.api`, `ecr.dkr`, `logs`, and `sts`, each with private DNS, placed in both private subnets. |
| Gateway VPC endpoint | `s3`, attached to the private route table. |
| Endpoint security group | Allows HTTPS (443) from inside the VPC CIDR to the interface endpoints. |

## Design decisions

### No NAT Gateway

The tasks run a pre-built container image. They never install packages and never call the public internet. Everything a task needs at startup is an AWS service, so the design gives it exactly those services through VPC endpoints and nothing else:

- **`ecr.api`** — ECR authentication and image metadata.
- **`ecr.dkr`** — the Docker registry protocol used to pull the image manifest.
- **`s3`** (gateway endpoint) — the image layers themselves, which ECR stores in S3.
- **`logs`** — CloudWatch Logs, so container output reaches its log group.
- **`sts`** — credential calls the platform makes for the task role.

This is both cheaper than NAT Gateways at this scale and more secure: there is no outbound internet path to abuse, and each endpoint is a specific, auditable door instead of a general exit. If the application later needs general internet access, a NAT Gateway can be added per AZ without changing the subnet layout.

### Private DNS on interface endpoints

Each interface endpoint has `private_dns_enabled = true`, so the standard AWS service hostnames resolve to the endpoint's private addresses inside the VPC. The ECS agent and the AWS SDKs need no special configuration; they use the normal endpoints and the traffic stays inside the VPC. This depends on the VPC having DNS support and DNS hostnames enabled, which is why both are set explicitly.

### Subnets keyed by Availability Zone

Subnets are created with `for_each` over a map keyed by AZ name. Adding a third AZ later means adding one entry to each input list; existing subnets keep their addresses in state and are not recreated. This avoids the index-shifting problem that `count` would cause.

### One shared private route table

Both private subnets share a single route table because it contains no AZ-specific routes — only the implicit local route and the S3 gateway endpoint route. If NAT Gateways are ever added, each AZ will need its own private route table so traffic stays in its AZ.

### No public IPs anywhere

`map_public_ip_on_launch = false` is set on every subnet, including the public ones. The ALB is internet-facing by design and gets its public addresses from the load balancer service; nothing else should ever receive a public IP by accident.

## Inputs

| Name | Type | Description |
|---|---|---|
| `name_prefix` | `string` | Prefix used in resource naming. |
| `aws_region` | `string` | AWS region, used in VPC endpoint service names. |
| `vpc_cidr` | `string` | CIDR block for the VPC. |
| `availability_zones` | `list(string)` | Availability Zones for the subnets. |
| `public_subnet_cidrs` | `list(string)` | CIDR blocks for the public subnets, one per AZ, in the same order. |
| `private_subnet_cidrs` | `list(string)` | CIDR blocks for the private subnets, one per AZ, in the same order. |
| `common_tags` | `map(string)` | Common tags applied to all resources. Defaults to `{}`. |

The three lists are positional: the first CIDR in each subnet list belongs to the first AZ. They must have the same length.

## Outputs

| Name | Description |
|---|---|
| `vpc_id` | ID of the VPC. Consumed by the security and ALB modules. |
| `public_subnet_ids` | IDs of the public subnets. Consumed by the ALB module. |
| `private_subnet_ids` | IDs of the private subnets. Consumed by the ECS module. |

## Operational notes

- **Image pulling is a chain, not one connection.** A task needs DNS resolution, the two ECR endpoints, the S3 gateway endpoint for layers, and STS. If any link is missing, tasks fail with `CannotPullContainerError`. During the first deployment of this platform, exactly that happened: the egress rules were narrower than the pull chain. The fix and the lesson are documented in the project README.
- **Endpoint security group scope.** The endpoint security group accepts HTTPS from the whole VPC CIDR. Scoping it to only the ECS task security group, and adding endpoint policies that limit ECR access to this project's repository, are planned least-privilege improvements.
- **Default security group.** The VPC default security group is not modified by this module and is not used by any resource. Locking it down explicitly is a planned improvement.
- **Cost.** Interface endpoints are billed per AZ per hour plus data processed. Four interface endpoints across two AZs is the main fixed cost of this design; it is still less than two NAT Gateways at this traffic level, and the gateway endpoint for S3 is free.
