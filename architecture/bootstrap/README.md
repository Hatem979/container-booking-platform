# Bootstrap: Remote State Bucket

This folder creates the S3 bucket that stores Terraform state for the platform. It is a standalone root module, applied once, before any environment is initialized.

## Why this exists

Terraform state is the record of everything Terraform manages. It contains sensitive values in plain text inside the file, and losing or corrupting it while resources exist is one of the worst accidents in infrastructure work. State therefore belongs in a dedicated, protected, versioned bucket — not on a laptop, and never in Git.

The bucket cannot be created by the same configuration whose state it will store: the bucket must exist before the backend can be initialized. So this small configuration runs first, with its own local state, and creates only the bucket and its protections.

## What it creates

| Resource | Purpose |
|---|---|
| S3 bucket | Stores state objects, one key per environment. Protected by `prevent_destroy`. |
| Bucket versioning | Every state write keeps the previous version, so a corrupted state can be rolled back. |
| Default encryption (AES256) | State is encrypted at rest. |
| Public access block | All four settings on. This bucket can never be made public, even by mistake. |

## One-time setup

Run this once, in the AWS account and region where the platform lives. First confirm the CLI points at the correct account:

```bash
aws sts get-caller-identity
```

Then create the bucket. The name must be globally unique across all of AWS, which is why it is a required variable with no default:

```bash
cd architecture/bootstrap
terraform init
terraform plan -var="bucket_name=<globally-unique-bucket-name>"
terraform apply -var="bucket_name=<globally-unique-bucket-name>"
```

The plan creates exactly four resources: the bucket, versioning, encryption, and the public access block.

## Connecting an environment

Each environment points at the bucket with a `backend.tf` file. For the dev environment:

```hcl
terraform {
  backend "s3" {
    bucket       = "<globally-unique-bucket-name>"
    key          = "environments/dev/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
```

- **`key`** is the state object's path inside the bucket. Each environment gets its own key, so environments never share or overwrite each other's state.
- **`use_lockfile`** enables S3-native state locking: while Terraform runs, a lock object prevents a second run from writing state at the same time. Older setups needed a DynamoDB table for this; current Terraform does it in S3 directly.
- Backend blocks cannot use variables, so these values are written directly. The file contains a bucket name and a path — no secrets — and is safe to commit.

After adding `backend.tf`, migrate any existing local state:

```bash
cd architecture/environments/dev
terraform init -migrate-state
terraform plan
```

The plan must report **"No changes"**, proving the migrated state matches the real infrastructure exactly.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `aws_region` | `string` | `eu-north-1` | AWS region for the state bucket. |
| `bucket_name` | `string` | — | Globally unique name for the Terraform state bucket. |

## Outputs

| Name | Description |
|---|---|
| `state_bucket_name` | Name of the created state bucket. |

## Operational notes

- **This folder's own state is local.** That is unavoidable — it creates the remote store — and it is small: it tracks one bucket. Keep the local state file safe, and never commit it; the project `.gitignore` excludes all state files.
- **`prevent_destroy` is deliberate.** Terraform will refuse any plan that deletes this bucket. Removing it would require editing the code first, which forces a conscious decision.
- **Versioning is the undo button.** If a bad apply corrupts an environment's state, restore the previous object version from the bucket instead of rebuilding state by hand.
- **No lifecycle expiration.** Old state versions are kept. They are tiny, and automatically deleting state history is a risk with no meaningful saving.
