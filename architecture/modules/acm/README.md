# ACM Module

This module requests the TLS certificate for the platform's public domain, `courses.hatem99.cv`, using DNS validation. The certificate lives in this project's AWS account and region, while its validation record lives in the Route 53 hosted zone of a different AWS account — the main account that owns the domain. That split is deliberate, and this README explains how it works.

## What it creates

| Resource | Purpose |
|---|---|
| ACM certificate | A public TLS certificate for the configured domain, validated by DNS. |

That is the whole module. The interesting part is not the resource; it is where the pieces live.

## The cross-account setup

This platform runs in a second AWS account in `eu-north-1`, separate from the main account where the domain `hatem99.cv` and its Route 53 hosted zone live. Two rules of AWS shape the design:

1. **A certificate must live in the same account and region as the load balancer that uses it.** So the certificate is requested here, in the project account, in `eu-north-1`, next to the ALB.
2. **DNS validation records must live in the domain's hosted zone.** That zone is in the main account, so the validation CNAME record was created there, in the main account's Route 53 hosted zone for `hatem99.cv`.

The flow during the first deployment was:

1. Apply this module in the project account. ACM creates the certificate in `Pending validation` state and exposes the validation record name and value as outputs.
2. Read the two outputs and create a CNAME record with exactly that name and value in the main account's Route 53 hosted zone.
3. ACM finds the record, proves domain control, and moves the certificate to `Issued`.
4. Only then is the ALB HTTPS listener created, using the certificate ARN output.

The same split applies to the site's own DNS record: `courses.hatem99.cv` is a CNAME in the main account's hosted zone pointing at the ALB's DNS name in the project account. An alias record cannot be used here, because Route 53 alias records to load balancers do not cross account boundaries; a CNAME works fine for a subdomain.

### Why two accounts at all

The main account holds the domain, the hosted zone, and a separate production-like project. Running this platform in its own account isolates its costs, its IAM surface, and its blast radius: nothing done here can touch the domain registration or the other project's resources, and the bill for this platform is visible on its own. The price of that isolation is exactly this manual DNS step — a fair trade, and a realistic one: in real organizations, DNS and workloads very often live in different accounts.

## Design decisions

### DNS validation, not email

DNS validation is automatic once the record exists, and — more importantly — it renews automatically. ACM renews the certificate before expiry as long as the validation CNAME record remains in the hosted zone. **That record must never be deleted.** Deleting it does not break the current certificate, but renewal will fail months later, and the site will eventually present an expired certificate.

### `create_before_destroy`

If the certificate ever needs replacement — for example, changing the domain — Terraform creates the new certificate first and only destroys the old one after dependents have moved. Without this, replacing a certificate that a listener is using would fail or force downtime.

### Single-domain certificate

The certificate covers exactly one name, `courses.hatem99.cv`. No wildcard: a wildcard would let this account obtain certificates usable for any subdomain of the domain, which is more power than this platform needs. Least privilege applies to certificates too.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `domain_name` | `string` | — | Domain name for the certificate. |
| `common_tags` | `map(string)` | `{}` | Common tags applied to all resources. |

## Outputs

| Name | Description |
|---|---|
| `certificate_arn` | ARN of the certificate. Consumed by the ALB module's HTTPS listener. |
| `validation_record_name` | Name of the CNAME record to create in the main account's Route 53 hosted zone. |
| `validation_record_value` | Value of that CNAME record. |

The validation outputs read the first entry of the certificate's domain validation options. That is correct for a single-domain certificate; adding subject alternative names would require exposing all entries.

## Known limitation

There is no `aws_acm_certificate_validation` resource, which is the resource that makes Terraform wait for issuance. It is omitted because validation depends on a manual record in another account. The practical consequence: on a fresh deployment, the certificate must reach `Issued` before the ALB module's HTTPS listener is applied, or AWS rejects the listener. The safe order is: apply this module, create the validation record in the main account, wait for `Issued`, then apply the rest. Automating the cross-account record — for example with a second provider configuration assuming a DNS-only role in the main account — is a planned improvement.
