# Terraform implementation

Start in [the parent project](../START-HERE.md). Use one control path at a time. Never apply a GitHub plan while a local infrastructure change is running. All saved plans and states should be treated as sensitive.

## Layout and ownership

| Root | State | Owns |
| --- | --- | --- |
| `bootstrap/state` | Private local state, back up securely | One private versioned S3 bucket with SSE-S3, public access blocked and TLS enforced |
| `bootstrap/identity` | `state/identity.tfstate` | EC2 role and profile, optional GitHub OIDC provider, deployment and Terraform roles |
| `terraform` | `state/workload.tfstate` | VPC, subnet, internet gateway, route table, association, SG, EC2 with root disk, ECR with lifecycle, SSM deployment document and target |
| `practice` | Private local sample | Single built-in exercise, independent of AWS |

The S3 backend enables encryption and native lock files. Only the lock object needs delete permission during normal state updates. Versioning supports recovery. Review plans expire after two days, previous plan versions after two more days and noncurrent state versions after 30 days. IAM and workload states have separate keys. The bucket must exist before either remote root can initialize. The local state for that bucket stays in its original folder and must be backed up on encrypted storage. Do not move the remote roots to an empty bucket if a local copy is lost.

## Inputs and dependencies

Terraform 1.17.3 through 1.x is supported. The AWS provider constraint allows 6.x and the checked-in locks select 6.75.0 for Linux and Windows amd64. Review releases and all three locks before a deliberate version update. A provider performs AWS API operations. Data sources read the available zones, Canonical AMI and existing lab profile. Resource blocks manage objects in AWS. Local modules group network, EC2, ECR and host IAM work.

The helper writes ignored `terraform.tfvars.json` and `local.tfbackend` files. The `terraform.tfvars.example` file contains fictitious values and is only a reference. Do not create a second live tfvars file when using the helper. Account and region are checked against credentials and the configured backend. Keep the same project, profile, account and region for this lab. The default VPC is 10.74.0.0/16. One /24 subnet uses the first standard AZ unless overridden. Select a supported AZ with `az` in the generated workload JSON before planning if necessary. A changed AZ can replace resources.

The setup script pins an Ubuntu AMI ID once. Terraform validates the Canonical owner, architecture, release and virtualization. This avoids unplanned VM replacement when a new AMI is published. For a patch upgrade, select a verified Canonical AMI in the same region, update the ignored inputs and the GitHub variable, review the replacement, then redeploy. An image no longer discoverable in AWS must be replaced before recreation.

The EC2 module takes its subnet from a network output that depends on route association. User data includes the repository URL, Compose file, installation script and release script. Changes to them can require replacement. The target parameter depends on the new instance ID, deployment document and repository name. This gives automation a fresh target after recreation. Deploy the app again after every instance replacement.

## State and drift

The generated backend file contains bucket, region, allowed account and key, never credentials. Keep the default workspace. The command map and tested local exercise are in [practice](../practice/README.md). For AWS use the [PowerShell runbook](../START-HERE.md) to select the correct credentials and backend.

| Helper action | Terraform work |
| --- | --- |
| check | Format check, initialize without remote backend, validate, test with mock AWS |
| setup | Initialize, validate and interactively apply state and identity roots, initialize workload |
| plan | Read current resources, compare desired state, save workload plan locally |
| apply | Show approved plan, check manual confirmation, apply the saved plan, print outputs |
| status | List state addresses and show outputs, including public URL, instance ID and image ID |
| destroy | List resources, require confirmation, then propose and confirm removal of workload only |

A manual change in AWS is drift. Generate a new plan before acting. Compare the affected address, current and desired values. Correct the code if the change was intentional, otherwise review a repair plan. Do not edit state JSON or disable locking. If a lock remains, identify the owner and verify whether the run is still active before considering recovery. If a plan is stale, discard it and plan again.

[HashiCorp S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3) · [Dependency lock files](https://developer.hashicorp.com/terraform/language/files/dependency-lock) · [Canonical images](https://ubuntu.com/aws/docs/aws-how-to/instances/find-ubuntu-images/) · [Docker on Ubuntu](https://docs.docker.com/engine/install/ubuntu/)
