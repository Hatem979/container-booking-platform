# ECR Module

This module creates the Amazon ECR repository that stores the application container image, with immutable tags, vulnerability scanning on every push, and a lifecycle policy that keeps only the most recent images.

## What it creates

| Resource | Purpose |
|---|---|
| ECR repository | Stores the application image. Tags are immutable and every pushed image is scanned. |
| Lifecycle policy | Expires images beyond the 10 most recent, so the repository does not grow forever. |

## Design decisions

### Immutable tags

`image_tag_mutability = "IMMUTABLE"` means a tag, once pushed, can never point to a different image. This matters for two reasons:

- **Traceability.** The tag recorded in a task definition always refers to exactly one image. What was tested is what runs.
- **Rollback.** Returning to a previous version means pointing the service at the previous tag, with a guarantee that the image behind it has not changed.

The cost of this guarantee is discipline: every fix is a new tag, never an overwrite. During the first deployment of this platform, the first image (`1.0`) carried 164 scan findings from an outdated base image. The fix was a new base image pushed as `1.1` — `1.0` could not be overwritten, by design.

### Scan on push

Every image is scanned for known vulnerabilities as soon as it is pushed. The scan result is part of the deployment decision, not decoration:

- Findings with an available fix are fixed before deployment, usually by updating the base image.
- Findings without a fix, or in packages the workload never executes, are recorded as accepted and tracked rather than ignored silently.

Pinning a base image version and updating it are one practice: pin for reproducible builds, and rebuild on a new tag when the base image moves. The CI pipeline is responsible for proposing those updates so the pinned version never silently ages.

### Lifecycle policy: keep the last 10

Without a lifecycle policy, every pushed image is stored forever. Keeping the 10 most recent images bounds storage cost while preserving enough history for rollback. The trade-off is explicit: a version older than the last 10 cannot be rolled back to, because its image no longer exists. For this platform's deployment pace, 10 versions is a comfortable window.

### Encryption

Images are encrypted at rest with AES256 (Amazon S3-managed keys). A customer-managed KMS key would add key-policy control and audit detail; it is not required for this workload and can be adopted later without changing how images are pushed or pulled.

## Inputs

| Name | Type | Description |
|---|---|---|
| `repository_name` | `string` | Name of the ECR repository for the application image. |
| `common_tags` | `map(string)` | Common tags applied to all resources. Defaults to `{}`. |

## Outputs

| Name | Description |
|---|---|
| `repository_url` | URL of the repository. Used to tag and push images, and to build the image reference in the ECS task definition. |
| `repository_arn` | ARN of the repository. Used to scope the ECS task execution role's pull permissions to this repository only. |
| `repository_name` | Name of the repository. |

## Operational notes

- **One push, several records.** A single `docker push` can appear in the console as multiple rows: an image index, the image it points to, and a build provenance attestation. That is one stored image, not duplicate uploads.
- **Destroy protection.** The repository is created without `force_delete`, so Terraform cannot delete it while it contains images. Teardown requires emptying the repository first. This is deliberate: a registry holding the only copies of deployable images should not disappear as a side effect.
- **Pull path.** Tasks pull from this repository through VPC endpoints, not the internet. The networking module provides the `ecr.api` and `ecr.dkr` interface endpoints and the S3 gateway endpoint for image layers; the security module scopes the execution role to this repository's ARN.
