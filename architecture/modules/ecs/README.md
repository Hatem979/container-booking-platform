# ECS Module

This module runs the application: an ECS cluster with Container Insights, a Fargate task definition for the container, a service that keeps the desired number of tasks healthy behind the ALB, and CPU-based auto scaling.

## What it creates

| Resource | Purpose |
|---|---|
| ECS cluster | Logical grouping for the service, with Container Insights enabled for per-task metrics. |
| CloudWatch log group | Receives container stdout/stderr through the `awslogs` driver. Retained for 14 days. |
| Task definition | The recipe for one task: image, CPU, memory, port, logging, and the two IAM roles. |
| ECS service | Keeps the desired number of tasks running in the private subnets, registered with the ALB target group. |
| Auto scaling target + policy | Scales the service between the minimum and maximum task counts to hold average CPU near 60%. |

## Design decisions

### Fargate, not EC2

There are no servers to patch, size, or babysit. Each task is a container with its own network interface in a private subnet, and AWS operates the host layer. The trade-off is less control and a higher per-unit compute price; for a small stateless frontend, the operational simplicity wins, and it is the modern default this project exists to demonstrate.

### Right-sized tasks

The task defaults to 256 CPU units (0.25 vCPU) and 512 MiB of memory — the smallest Fargate size. Nginx serving static files needs very little, and auto scaling adds tasks under load instead of running oversized tasks all day. Size is a variable, so growing the workload is a one-line change.

### Zero-downtime deployments

Two settings work together:

- `deployment_minimum_healthy_percent = 100` — during a deployment, the service never drops below the full desired count of healthy tasks.
- `deployment_maximum_percent = 200` — it may temporarily run double the tasks, so new tasks start and pass health checks before old ones stop.

The result: a new image version replaces the old one with no moment where capacity is reduced.

### Deployment circuit breaker with rollback

If new tasks repeatedly fail to start or fail health checks — a broken image, a bad configuration — the circuit breaker stops the deployment and automatically rolls back to the previous task definition revision. A bad release becomes a failed deployment event instead of an outage. Combined with immutable ECR tags, the rollback target is guaranteed to be the exact image that was running before.

### The service promise: desired count

The service continuously reconciles reality against `desired_count`. A task that crashes, is stopped, or fails health checks is replaced automatically, spread across both Availability Zones. `health_check_grace_period_seconds = 60` gives a new task a minute to start serving before health-check failures count against it, so slow starts are not mistaken for broken tasks.

### Auto scaling: fast out, slow in

Target tracking holds average CPU near 60%, scaling between 2 and 4 tasks. The cooldowns are asymmetric on purpose: scale out after 60 seconds, because users are waiting; scale in after 300 seconds, because removing capacity too eagerly causes flapping — tasks added and removed in a loop while load hovers near the threshold.

### Container Insights

Enabling Container Insights publishes per-task CPU, memory, and network metrics, plus the `RunningTaskCount` and `DesiredTaskCount` metrics the monitoring module alarms on. In my previous EC2-based project this required installing the CloudWatch Agent on every instance; on Fargate it is one cluster setting. It costs a small amount per task and is worth it for the visibility.

### Logging

The container's stdout and stderr go to a dedicated log group through the `awslogs` driver, with a stream per task. The log group is created by Terraform — not by the task — so retention (14 days) is controlled as code, and the execution role needs only stream-level permissions. Logs reach CloudWatch through the `logs` VPC endpoint; the tasks have no internet route.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name_prefix` | `string` | — | Prefix used in resource naming. |
| `aws_region` | `string` | — | AWS region, used in the log configuration. |
| `container_image` | `string` | — | Full ECR image URI including tag. Changing the tag is how a new version is deployed. |
| `container_port` | `number` | `80` | Port the container listens on. |
| `task_cpu` | `number` | `256` | CPU units for the task (256 = 0.25 vCPU). |
| `task_memory` | `number` | `512` | Memory for the task in MiB. |
| `desired_count` | `number` | `2` | Number of tasks the service keeps running. |
| `min_count` | `number` | `2` | Minimum tasks for auto scaling. |
| `max_count` | `number` | `4` | Maximum tasks for auto scaling. |
| `private_subnet_ids` | `list(string)` | — | IDs of the private subnets for the tasks. |
| `ecs_security_group_id` | `string` | — | ID of the ECS tasks security group, from the security module. |
| `target_group_arn` | `string` | — | ARN of the ALB target group. |
| `task_execution_role_arn` | `string` | — | ARN of the task execution role, from the security module. |
| `task_role_arn` | `string` | — | ARN of the task role, from the security module. |
| `log_group_name` | `string` | — | Name of the CloudWatch log group for the container. Must match the name used to build the log group ARN given to the security module. |
| `common_tags` | `map(string)` | `{}` | Common tags applied to all resources. |

## Outputs

| Name | Description |
|---|---|
| `cluster_name` | Name of the ECS cluster. Used as a CloudWatch metric dimension by the monitoring module. |
| `service_name` | Name of the ECS service. Used as a CloudWatch metric dimension by the monitoring module. |

## Operational notes

- **Deploying a new version** means pushing a new immutable image tag to ECR and changing the image tag variable. Terraform registers a new task definition revision, and the service performs the rolling replacement described above. The CD pipeline automates this behind a manual approval.
- **Terraform and auto scaling both touch `desired_count`.** If the service has scaled out under load, an unrelated `terraform apply` would try to return the count to the variable value. The standard remedy — a `lifecycle` rule ignoring `desired_count` changes after creation, so auto scaling owns the count — is a planned improvement.
- **No public IPs, ever.** `assign_public_ip = false` is explicit. Tasks are reachable only through the ALB, and their only outbound paths are the VPC endpoints and S3 layer downloads defined in the security module.
- **Platform version is not pinned**, so tasks run on the latest Fargate platform version. Pinning is available if a future platform change ever needs to be adopted deliberately rather than automatically.
- **First-deployment lesson.** The first tasks failed to pull the image because the egress design was narrower than the pull chain (DNS, ECR endpoints, S3 layers, STS). The full story is in the project README; the security and networking module READMEs document the final design.
