# ALB Module

This module creates the Application Load Balancer that is the platform's single public entry point: an HTTPS listener with the ACM certificate, an HTTP listener that only redirects to HTTPS, and a target group that registers ECS Fargate tasks by IP address.

## What it creates

| Resource | Purpose |
|---|---|
| Application Load Balancer | Internet-facing, placed in the public subnets of both Availability Zones. |
| Target group | Registers Fargate tasks by private IP, health-checks them, and drains them quickly on deployment. |
| HTTPS listener (443) | Terminates TLS with the ACM certificate and forwards to the target group. |
| HTTP listener (80) | Redirects every request to HTTPS with a permanent `301`. Serves no content. |

## Design decisions

### Target type `ip`, not `instance`

Fargate tasks are not EC2 instances. Each task gets its own network interface and private IP address in the private subnets, so the target group registers IP addresses directly. This is the standard pairing for the `awsvpc` network mode, and it is also what allows the security module to chain the task security group to the ALB security group with no CIDR ranges involved.

### TLS terminates at the load balancer

Visitors connect over HTTPS to the ALB, which presents the certificate for `courses.hatem99.cv`. From the ALB to the tasks, traffic is plain HTTP on the container port, inside the private subnets, reachable only from the ALB security group. The container therefore needs no certificate management of its own. End-to-end TLS to the container is possible, but it would add certificate distribution and renewal inside the image for traffic that never leaves the VPC; for this platform the termination point is a deliberate, documented choice.

The listener uses `ELBSecurityPolicy-TLS13-1-2-2021-06`, which allows TLS 1.2 and 1.3 only. Older protocol versions are refused.

### Health check on `/`

The target group requests `/` every 30 seconds and expects `200`. For a static frontend served by Nginx, that is a true proof of life: the web server is up and serving the application. Two consecutive successes mark a task healthy; three consecutive failures mark it unhealthy and remove it from rotation.

When a backend tier is added later, its health endpoint should check the application without depending on downstream services — a database outage must not make every task look dead. That distinction was a core design point in my previous project and will apply here too.

### Fast draining: `deregistration_delay = 30`

When a task is being replaced during a deployment, the ALB stops sending it new requests and waits for in-flight requests to finish. The AWS default wait is 300 seconds, which makes every deployment take five extra minutes for a stateless static site whose requests finish in milliseconds. Thirty seconds is generous for this workload and keeps deployments and rollbacks fast.

### Invalid headers are dropped

`drop_invalid_header_fields = true` makes the ALB discard HTTP headers with invalid characters instead of forwarding them. It is a one-line hardening measure against header-based request smuggling tricks, with no downside for a normal web application.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name_prefix` | `string` | — | Prefix used in resource naming. |
| `vpc_id` | `string` | — | ID of the VPC for the target group. |
| `public_subnet_ids` | `list(string)` | — | IDs of the public subnets for the ALB. |
| `alb_security_group_id` | `string` | — | ID of the ALB security group, from the security module. |
| `container_port` | `number` | `80` | Port the container listens on. |
| `certificate_arn` | `string` | — | ARN of the ACM certificate for the HTTPS listener. The certificate must be in `Issued` state before this module is applied; see the ACM module README. |
| `common_tags` | `map(string)` | `{}` | Common tags applied to all resources. |

## Outputs

| Name | Description |
|---|---|
| `alb_dns_name` | DNS name of the ALB. The public record `courses.hatem99.cv` is a CNAME to this name, created in the main account's Route 53 hosted zone, because alias records do not cross account boundaries. |
| `alb_zone_id` | Hosted zone ID of the ALB. Currently unused, since DNS lives in another account; kept so the module interface is complete if DNS ever moves into this account and an alias record becomes possible. |
| `target_group_arn` | ARN of the target group. Consumed by the ECS service. |
| `alb_arn_suffix` | ARN suffix of the ALB, used as a CloudWatch metric dimension by the monitoring module. |
| `target_group_arn_suffix` | ARN suffix of the target group, used as a CloudWatch metric dimension by the monitoring module. |

## Operational notes

- **A `503` from the ALB means no healthy targets**, not a broken load balancer. During the first deployment, before the ECS service existed, the ALB correctly answered `503` behind the certificate — proof the edge was alive and waiting for tasks. The monitoring module alarms on unhealthy host count and target 5xx rate, so this state pages instead of surprising.
- **No deletion protection, by choice.** This platform is torn down and rebuilt as part of its lifecycle, and deletion protection would block that. In a production account it would be enabled.
- **No access logs yet.** ALB access logs require a dedicated S3 bucket and policy. Application-level visibility currently comes from CloudWatch metrics, alarms, and container logs; access logs are a planned addition.
- **No WAF attached.** The ALB is directly internet-facing. Unlike my previous project, where CloudFront and WAF sat in front, this platform's edge protection is currently TLS, security groups, and a static application with no input handling. Adding AWS WAF to this ALB is the first hardening step when the backend tier arrives.
