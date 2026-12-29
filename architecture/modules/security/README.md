# Security Module

This module defines who may talk to whom, and what the platform may do on the application's behalf: two chained security groups for network access, and two IAM roles with deliberately different jobs.

## What it creates

| Resource | Purpose |
|---|---|
| ALB security group | The only internet-facing entry point. HTTPS (443) and HTTP (80, redirect only) from anywhere; egress only to the ECS tasks on the container port. |
| ECS tasks security group | Accepts traffic only from the ALB security group. Egress is limited to the exact services task startup needs. |
| Task execution role | Used by the ECS platform to start the task: pull this project's image and write to this project's log group. Nothing else. |
| Task role | Used by the application code itself. Currently has zero permissions, because the application calls no AWS services. |

## Design decisions

### Chained security groups

The ECS tasks accept connections only from the ALB security group, referenced by ID — not from a CIDR range. There is no network path from the internet, or from anywhere else in the VPC, directly to a task. The ALB is the single door, and the tasks trust the door, not an address range.

The ALB's own egress is equally narrow: it may send traffic only to the ECS security group on the container port. If the load balancer were ever misconfigured or compromised, it still could not reach anything else in the VPC.

Port 80 is open on the ALB for one reason only: the HTTP listener redirects every request to HTTPS and serves no content. Closing it would break visitors who type the plain domain; leaving it open exposes only a redirect.

### Egress designed around the image-pull chain

The task security group has no general internet egress. It has four specific exits, each one a dependency of starting and running the container:

| Rule | Why it exists |
|---|---|
| TCP 443 to the VPC CIDR | Reaches the interface VPC endpoints (`ecr.api`, `ecr.dkr`, `logs`, `sts`) inside the VPC. |
| UDP + TCP 53 to the VPC CIDR | DNS resolution through the VPC resolver. Without it, service names never resolve to the private endpoints. TCP is the fallback for large responses. |
| TCP 443 to the S3 managed prefix list | Image layers are downloaded from S3. The gateway endpoint routes this traffic, but the destination addresses are S3 ranges outside the VPC CIDR, so a VPC-only egress rule would block layer downloads. The managed prefix list keeps the rule scoped to S3 without hardcoding addresses. |

This list was learned the hard way during the first deployment: the original egress design was narrower than the pull chain, tasks failed with `CannotPullContainerError`, and each missing dependency was found from evidence. The lesson is recorded in the project README: map every dependency of the workload before closing the doors.

### Two IAM roles, two different jobs

ECS separates platform permissions from application permissions, and this module keeps that separation strict:

- **Task execution role** — assumed by the ECS platform, never by application code. Its policy is custom-written instead of using the AWS managed `AmazonECSTaskExecutionRolePolicy`, because the managed policy allows pulling from any repository and writing to any log group. Here, pull actions are scoped to this project's repository ARN, and log actions to this project's log group. The single exception is `ecr:GetAuthorizationToken` on `*`: AWS does not support resource-level restriction for that action, and it only issues a short-lived registry login token.
- **Task role** — assumed by the application. It has no policies at all. The current application is a static frontend that calls no AWS APIs, so the correct permission set is empty. When a backend tier is added, permissions are added here, scoped to exactly what that code calls — and the execution role stays unchanged.

The log group ARN is passed in as a variable rather than created here, so this module stays focused on access control and the ECS module owns the log group itself. Note that the execution role can create log *streams* and put events, but not create the log *group*: Terraform creates the group, so the platform never needs that permission.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name_prefix` | `string` | — | Prefix used in resource naming. |
| `vpc_id` | `string` | — | ID of the VPC the security groups belong to. |
| `vpc_cidr` | `string` | — | CIDR block of the VPC, for endpoint and DNS egress. |
| `container_port` | `number` | `80` | Port the container listens on. |
| `ecr_repository_arn` | `string` | — | ARN of the ECR repository the execution role may pull from. |
| `log_group_arn` | `string` | — | ARN of the CloudWatch log group the execution role may write to. |
| `aws_region` | `string` | — | AWS region, used for the S3 prefix list lookup. |
| `common_tags` | `map(string)` | `{}` | Common tags applied to all resources. |

## Outputs

| Name | Description |
|---|---|
| `alb_security_group_id` | ID of the ALB security group. Consumed by the ALB module. |
| `ecs_security_group_id` | ID of the ECS tasks security group. Consumed by the ECS module. |
| `task_execution_role_arn` | ARN of the task execution role. Consumed by the ECS module. |
| `task_role_arn` | ARN of the task role. Consumed by the ECS module. |

## Operational notes

- **No SSH, no bastion, no inbound management path.** Tasks are reached only through the ALB. Debugging uses CloudWatch Logs and ECS service events; a future option is ECS Exec, which would be enabled deliberately with its own scoped permissions.
- **IPv4 only.** The ALB security group has no IPv6 rules, matching the load balancer's IPv4 configuration. Enabling dual-stack later means adding `::/0` rules here and changing the ALB address type together.
- **Rule changes are safe to apply live.** Security group rule edits take effect immediately without replacing tasks, which is what made the egress fixes during the first deployment quick to verify.
