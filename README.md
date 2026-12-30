# Container Booking Platform

[![CI](https://github.com/Hatem979/container-booking-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/Hatem979/container-booking-platform/actions/workflows/ci.yml)
[![CD](https://github.com/Hatem979/container-booking-platform/actions/workflows/cd.yml/badge.svg)](https://github.com/Hatem979/container-booking-platform/actions/workflows/cd.yml)

A production-like container platform on AWS, built and operated end to end with Terraform and GitHub Actions. A Dockerized web application runs on ECS Fargate in private subnets with **no NAT Gateway and no internet route**, reaches AWS services only through VPC endpoints, and is delivered through a CI/CD pipeline that uses short-lived OIDC credentials and a human approval gate before every deployment.

**Live:** https://courses.hatem99.cv

![Architecture](docs/architecture.svg)

## The business problem

Shipping a containerized application is easy. Shipping it **safely, repeatedly, and observably** is the hard part:

- **Exposure.** Containers placed in public subnets, or given a general internet route "just in case", widen the attack surface for no business reason. A booking page needs to serve traffic and pull its image — nothing else.
- **Untraceable releases.** Mutable image tags and manual deployments make it impossible to answer a basic operational question: *which exact code is running right now, and how did it get there?*
- **Long-lived credentials.** AWS access keys stored in a CI system are a permanent liability. One leak gives an attacker standing access to the account.
- **Silent failures.** Without alarms on unhealthy targets, error rates, latency, and running task count, the first sign of an outage is a user complaint.
- **Cost creep.** NAT Gateways, oversized tasks, and always-on extras quietly turn a small workload into a meaningful monthly bill.

This project is my answer to those problems at small scale: least-privilege networking, immutable and scanned images, keyless delivery with approval, and monitoring that pages me before users notice.

## Architecture

```mermaid
flowchart LR
    Users --> Route53["Route 53<br/>(main account)"]
    Route53 -->|CNAME| ALB["Application Load Balancer<br/>HTTPS 443"]
    ALB -->|HTTP 80, ALB SG only| ECS["ECS Fargate tasks<br/>private subnets"]
    ECS -->|VPC endpoints only| ECR["Amazon ECR"]
    ECS --> CW["CloudWatch<br/>logs · metrics · alarms"]
    CW --> SNS["SNS email alerts"]
    GH["GitHub Actions"] -->|OIDC, scoped role| ECR
    GH -->|plan, approved apply| ECS
```

### Request path

1. DNS for `courses.hatem99.cv` lives in my main AWS account's Route 53 hosted zone and points with a CNAME to the load balancer in the project account (alias records do not cross accounts).
2. The Application Load Balancer terminates TLS with an ACM certificate and redirects HTTP to HTTPS.
3. Traffic reaches ECS Fargate tasks in private subnets across two Availability Zones. Tasks accept port 80 **only from the load balancer's security group**.
4. Tasks have no public IPs and no route to the internet. Image pulls and log delivery go through VPC endpoints: interface endpoints for `ecr.api`, `ecr.dkr`, `logs`, and `sts` with private DNS, plus an S3 gateway endpoint for image layers.

### Network layout

| Subnet | CIDR | Purpose |
| --- | --- | --- |
| Public A (eu-north-1a) | 10.30.1.0/24 | Load balancer node |
| Public B (eu-north-1b) | 10.30.2.0/24 | Load balancer node |
| Private A (eu-north-1a) | 10.30.11.0/24 | Fargate tasks |
| Private B (eu-north-1b) | 10.30.12.0/24 | Fargate tasks |

VPC: `10.30.0.0/16`, DNS support and DNS hostnames enabled (required for interface endpoint private DNS). The default security group is locked down with no rules.

## Design decisions

- **No NAT Gateway.** The workload only needs ECR, S3, STS, and CloudWatch Logs. VPC endpoints are cheaper at this scale and remove the outbound internet path entirely. The trade-off is precision: every dependency of the image-pull chain must be mapped, including DNS egress and the S3 managed prefix list. I learned that the hard way during the first deployment, when tasks failed with `CannotPullContainerError` until the egress design matched the real pull chain.
- **Immutable, scanned images.** ECR tags cannot be overwritten, every push is vulnerability-scanned, and a lifecycle policy keeps the last 10 images. Deployments are tagged with the Git commit SHA, so the running image always maps to an exact commit.
- **Two IAM roles, separated.** The task execution role can only pull from this project's repository and write to this project's log group. The task role — the identity the application itself runs with — has **zero permissions**, because the application calls no AWS APIs.
- **Cross-account DNS.** The domain and hosted zone stay in my main account; the workload runs in a separate account in `eu-north-1`. The ACM certificate lives with the load balancer, and its DNS validation record lives in the main account's zone. The validation record must never be deleted, or renewal breaks.
- **Self-healing service.** Desired count 2, CPU target-tracking autoscaling between 2 and 4, deployment circuit breaker with automatic rollback, and `ignore_changes` on desired count so Terraform never fights the autoscaler.
- **Simple first, then evolve.** The application is deliberately a single static tier (Nginx serving a tech-course booking page) so the platform — networking, delivery, security, observability — gets the engineering attention. Backend and database tiers are planned evolution stages, documented below.

## CI/CD

### CI — every push and pull request

- Terraform `fmt` check and `validate`
- Checkov security scan as a **gate**, with a triaged skip list: every skipped check is a documented trade-off or a cross-module false positive, so new findings fail the build
- Docker image build, a smoke test that the container actually serves traffic, and a Trivy vulnerability scan

CI holds no AWS credentials at all, so pull requests are safe by construction.

### CD — manual dispatch, human approval

1. Build the image and scan it **before** pushing
2. Push to ECR tagged with the commit SHA (idempotent: re-running on the same commit skips the push instead of failing on immutable tags)
3. `terraform plan` always runs and is reviewed
4. `terraform apply` runs only when I choose `deploy` **and** approve the `production` environment deployment

Authentication is keyless: GitHub Actions federates into AWS with OIDC and assumes a scoped IAM role — ECR push to this repository only, state access to this environment's path only, project services in `eu-north-1` only, and IAM limited to roles named `container-booking-*`. No `AdministratorAccess`, no stored keys. The trust policy pins the numeric account and repository IDs in the OIDC subject.

## Observability

CloudWatch with Container Insights, a four-widget dashboard (healthy/unhealthy tasks, requests and 5xx, CPU/memory, running vs desired tasks), and six alarms wired to SNS email for both ALARM and OK states:

- Unhealthy hosts ≥ 1
- Target 5xx rate > 5% (with a minimum-traffic guard, so one failed request at 3 a.m. does not page me)
- p95 latency > 2 seconds
- ECS CPU > 80% and memory > 85%
- Running tasks below the minimum, treating missing data as breaching — silence is a failure signal, not a pass


## Evidence

The platform running live, captured from the AWS Console and the public site:

| Live site | ECS service |
| --- | --- |
| ![Live site](docs/screenshots/01-live-site.png) | ![ECS service healthy](docs/screenshots/02-ecs-service-healthy.png) |

| CloudWatch dashboard | Alarms |
| --- | --- |
| ![CloudWatch dashboard](docs/screenshots/03-cloudwatch-dashboard.png) | ![Alarms OK](docs/screenshots/04-alarms-ok.png) |

- The booking site serving traffic at `courses.hatem99.cv`, with a completed enrollment.
- The ECS service with 2 running tasks, 0 pending, both targets healthy, and a successful deployment.
- The CloudWatch dashboard showing requests, zero target 5xx errors, CPU/memory, and running vs desired tasks.
- All six custom alarms in OK state with actions enabled.

## Repository layout

```text
.
├── app/                        # TechBook booking page (HTML/CSS/JS)
├── Dockerfile                  # Nginx image serving the app
├── docs/                       # Architecture diagram (SVG/PNG/Draw.io)
├── architecture/
│   ├── bootstrap/              # One-time remote-state bucket (own local state)
│   ├── environments/dev/       # Root module wiring everything together
│   └── modules/
│       ├── networking/         # VPC, subnets, VPC endpoints
│       ├── security/           # Security groups and IAM roles
│       ├── ecr/                # Image registry
│       ├── acm/                # TLS certificate
│       ├── alb/                # Load balancer and listeners
│       ├── ecs/                # Cluster, service, autoscaling
│       └── monitoring/         # Dashboard, alarms, SNS
└── .github/workflows/          # ci.yml and cd.yml
```

Every module has its own README explaining its resources, inputs, outputs, and the reasoning behind its choices.

## Getting started

Prerequisites: an AWS account, Terraform >= 1.10, Docker, and a domain in Route 53.

1. Create the remote-state bucket once from `architecture/bootstrap/` (it uses local state by necessity — it creates the bucket state will live in).
2. Set `alert_email` in `architecture/environments/dev/terraform.tfvars` (gitignored, never committed).
3. `terraform init` in `architecture/environments/dev/` and migrate state when prompted.
4. Build and push an image, or run the CD workflow and approve the deployment.
5. Point a DNS record at the load balancer and confirm the SNS subscription email.

Running cost is roughly **$1/day**: the load balancer, four interface endpoints, and two small Fargate tasks dominate. There is no NAT Gateway bill.

## Security posture

- Tasks in private subnets, no public IPs, no internet route
- Chained security groups: internet → ALB (443, plus 80 for redirect only) → tasks (80, ALB group only)
- Egress allow-listed per dependency: DNS, VPC endpoints, S3 prefix list
- Least-privilege IAM everywhere, including the CI/CD role
- Immutable, scanned images; deployments traceable to a commit
- Remote state versioned, encrypted, public-access blocked, with native S3 locking
- Secrets never committed: `terraform.tfvars` is gitignored, the alert email is a GitHub Actions secret

Known, documented trade-offs: no WAF yet (planned with the backend tier, when there is an API worth protecting), no ALB access logs, no VPC Flow Logs, and CloudWatch/SNS without customer-managed KMS keys. Each is recorded in the relevant module README with its reasoning.

## Future improvements

The next evolution stage makes the application real and tests the container platform more deeply:

- **Backend tier.** A small API service (course catalog, enrollment) running as a second ECS service behind the same load balancer with path-based routing, so service-to-service communication, health checks, and independent deployments get exercised.
- **Database tier.** RDS in private database subnets, credentials in Secrets Manager, and the task role finally earning scoped permissions — which also tests secret injection and rotation in containers.
- **Docker Compose for local development.** The full stack — frontend, backend, database — runnable locally with one command, mirroring the cloud topology closely enough that "works on my machine" means something. This deepens my Docker practice beyond a single image: multi-service networking, volumes, health checks, and environment parity.
- **Delivery hardening.** Trivy as a failing gate after triage, base-image update proposals from the pipeline, and blue/green deployments with automatic rollback verification.
- **Observability depth.** VPC Flow Logs, ALB access logs, and a Prometheus/Grafana comparison stage against the current CloudWatch setup.
- **Fault-injection scenarios.** Documented incidents for the container platform — broken image deployment, task failure, endpoint removal, load-driven scaling — with measured detection and recovery times, in the same style as my [CloudOps platform project](https://github.com/Hatem979/cloudops-platform).

## Authorship note

The application code was generated with AI assistance to requirements I specified, then reviewed and tested by me. The infrastructure, architecture decisions, pipeline, security design, and documentation are my work.

## Author

**Hatem Nasser** — Junior Cloud & Infrastructure Engineer, AWS Certified Solutions Architect – Associate.
