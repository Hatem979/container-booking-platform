# Monitoring Module

This module provides deliberately lean observability: six CloudWatch alarms that each answer a real operational question, one four-widget dashboard, and email notifications through SNS. Nothing here exists for decoration.

## What it creates

| Resource | Purpose |
|---|---|
| SNS topic | Single destination for alarm and recovery notifications. |
| Email subscription | Created only when a notification email is configured. Must be confirmed from the inbox before alerts are delivered. |
| Six metric alarms | Listed below. Every alarm notifies on both entering ALARM and returning to OK. |
| CloudWatch dashboard | Four widgets: task health, requests and errors, CPU/memory, running vs desired tasks. |

## The alarms

| Alarm | Fires when | Question it answers |
|---|---|---|
| `unhealthy-hosts` | At least 1 task is unhealthy behind the ALB for 2 minutes | Is capacity degraded right now? |
| `target-5xx-rate` | More than 5% of requests return 5xx from tasks, with at least 20 requests in the period | Are users seeing errors? |
| `latency-p95-high` | p95 target response time above 2 seconds for 2 minutes | Are users waiting too long? |
| `ecs-cpu-high` | Service average CPU above 80% for 10 minutes | Is auto scaling keeping up with load? |
| `ecs-memory-high` | Service average memory above 85% for 10 minutes | Are tasks at risk of being killed for memory? |
| `running-tasks-low` | Running tasks below the minimum for 3 minutes, or the metric disappears entirely | Can tasks start at all? |

## Design decisions

### Only important targets

The brief for this module was explicit: monitor what matters, skip the rest. Every alarm above maps to a user-visible problem or a capacity emergency. There are no alarms on raw counts that a rate already covers, no average-latency alarm hiding behind the p95, and no dashboard widgets that repeat another widget's answer. In my previous project the alarm set grew to 17 and had to be pruned to 14; this module starts pruned.

### Error rate, not error count

Five errors out of ten requests is an outage; five errors out of a million is noise. The 5xx alarm therefore computes a percentage with metric math, and only evaluates when at least 20 requests arrived in the period — at very low traffic, a single error would otherwise look like a 100% failure rate and page for nothing.

### p95 latency, not average

Averages hide the slow tail that real users feel. If 5% of visitors wait ten seconds, the average can still look healthy. The p95 is the number that represents the worst normal experience.

### Missing data means different things

Five alarms use `treat_missing_data = "notBreaching"`: no data usually means no traffic, which is not an emergency. The running-tasks alarm is the opposite — `breaching` — because if the `RunningTaskCount` metric disappears entirely, the service itself is in trouble. That alarm exists because of this platform's first deployment, when tasks could not pull their image: with this alarm in place, that failure emails within about three minutes instead of waiting for a human to notice.

### CPU and memory alarms are slow on purpose

Container metrics are noisy minute to minute, and auto scaling already reacts to CPU. These alarms evaluate over 5-minute periods to answer a different question: not "is there a spike?" but "is scaling failing to keep up?" A fast alarm here would cry wolf during every legitimate scale-out.

### Recovery notifications

Every alarm sends to SNS on both ALARM and OK transitions. Knowing a problem ended — and when — is half of incident response, and it is how the first night's verification worked: the OK emails proved the whole notification path end to end.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name_prefix` | `string` | — | Prefix used in resource naming; also the dashboard name. |
| `aws_region` | `string` | — | AWS region, used in dashboard widgets. |
| `notification_email` | `string` | `null` | Email address for alarm notifications. `null` disables the subscription. |
| `alb_arn_suffix` | `string` | — | ARN suffix of the ALB, for metric dimensions. |
| `target_group_arn_suffix` | `string` | — | ARN suffix of the target group, for metric dimensions. |
| `cluster_name` | `string` | — | Name of the ECS cluster, for metric dimensions. |
| `service_name` | `string` | — | Name of the ECS service, for metric dimensions. |
| `min_task_count` | `number` | `2` | Minimum expected running tasks; threshold of the running-tasks alarm. |
| `common_tags` | `map(string)` | `{}` | Common tags applied to all resources. |

## Outputs

| Name | Description |
|---|---|
| `alerts_topic_arn` | ARN of the SNS alerts topic. |
| `dashboard_name` | Name of the CloudWatch dashboard. |

## Operational notes

- **Confirm the subscription.** SNS email subscriptions deliver nothing until the confirmation link in the inbox is clicked. After any teardown and rebuild, the subscription is recreated and must be confirmed again.
- **Thresholds are starting points, tuned by evidence.** The values here come from the previous project's measured behavior. As this platform accumulates real traffic and fault-scenario results, thresholds should be adjusted to observed baselines — an alarm set above the healthy baseline pages for nothing, and one set below it never pages at all.
- **CloudWatch now, Prometheus/Grafana later.** This module uses platform-native observability because ECS, ALB, and Container Insights metrics already flow with zero extra moving parts. A Prometheus/Grafana stage is on the project roadmap as a deliberate comparison, starting with managed Grafana reading CloudWatch as a data source.
- **The SNS topic is not KMS-encrypted.** It carries alarm names, thresholds, and timestamps only. Encrypting it with a customer-managed key is possible later if the notification content ever becomes sensitive.
