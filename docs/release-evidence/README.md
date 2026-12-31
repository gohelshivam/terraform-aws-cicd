# Shipcheck | AWS deployment record

**31 December 2026** · [gohelshivam/terraform-aws-cicd](https://github.com/gohelshivam/terraform-aws-cicd) · [Commit `2a8cd31`](https://github.com/gohelshivam/terraform-aws-cicd/commit/2a8cd3131be6c8651b2284398aad91ffaa75ef6f) · Mumbai (`ap-south-1`)

A push to `main` changed the dashboard heading to **Shipcheck - Release 2**. GitHub Actions tested the application, pushed a Docker image to Amazon ECR and verified the release on EC2. The application change did not start the Terraform workflow. A separate infrastructure run required manual approval. After that run, the pipeline deployed the same application commit again.

## Run history

| Stage | Trigger | Result | Evidence |
| --- | --- | --- | --- |
| Application release | Push to `main` | Tests, image push and EC2 verification passed | [CI/CD #3](https://github.com/gohelshivam/terraform-aws-cicd/actions/runs/52974107785) · [Screenshot](shipcheck-release-03.jpg) |
| Infrastructure plan | Manual, operation `plan` | Checks and plan passed. The apply job was skipped. | [Terraform #7](https://github.com/gohelshivam/terraform-aws-cicd/actions/runs/52979311971) · [Screenshot](shipcheck-plan-07.jpg) |
| Reviewed infrastructure apply | Manual, operation `apply` | The reviewer approved the `terraform-apply` environment and the apply job passed. | [Terraform #8](https://github.com/gohelshivam/terraform-aws-cicd/actions/runs/52979875382) · [Screenshot](shipcheck-apply-08.jpg) |
| Application redeployment | Manual release on `main` | Tests, ECR publication and EC2 verification passed again. | [CI/CD #4](https://github.com/gohelshivam/terraform-aws-cicd/actions/runs/52980821456) · [Screenshot](shipcheck-release-04.jpg) |

The screenshots show job outcomes. The signed-in Terraform logs contain the resource counts. A successful apply can also mean that the infrastructure already matched the configuration.

## How the workflows connect

```mermaid
flowchart TD
    A["Application push on main"] --> B["Test Node.js and the Docker image"]
    B --> C["Publish image to private ECR"]
    C --> D["Deploy by digest with Systems Manager"]
    D --> E["Docker Compose on Ubuntu EC2"]
    E --> F{"Health and revision match?"}
    F -->|Yes| G["Save the verified release"]
    F -->|No| H["Restore the prior release if available"]
    I["Manual Terraform plan"] --> J["Save reviewed plan in S3"]
    J --> K["Reviewer approves terraform-apply"]
    K --> L["Check commit and plan digest, then apply"]
    L --> M["Update the SSM target parameter"]
    M --> D
```

- **Infrastructure.** The network module creates the VPC, public subnet, internet gateway, routes and security group. The lab allows HTTP from one reviewer IPv4 address. EC2 uses an encrypted root volume and Systems Manager for deployments.
- **Identity.** GitHub exchanges its OIDC identity for temporary credentials. Plan, apply and deployment use separate IAM roles. The protected environment controls the apply role.
- **State.** The workload and identity configurations use separate keys in a versioned S3 bucket with SSE-S3 encryption and native lock files. The state bucket bootstrap has its own local state. Keep state, credentials, saved plans and actual variable files out of Git.
- **Checks.** Terraform formatting, validation, mock tests and Trivy run before planning. The [scan rules](../../ops/scan.sh) include two explicit exceptions. The [validation notes](../VALIDATION.md) describe the egress rule and S3 encryption choice.
- **Rollback.** A simulated failure test verified restoration of the prior Compose settings. The test used stand-ins for Docker, AWS and HTTP. The live run evidence covers healthy deployments.

## Deployment evidence

### Release 2 from a code push

[Run #3](https://github.com/gohelshivam/terraform-aws-cicd/actions/runs/52974107785) records the push event and commit. The deployment job checked the image and verified the application on EC2.

![Release 2 deployment job with the ECR and EC2 steps completed](shipcheck-release-03.jpg)

### Infrastructure review

The plan and apply ran separately. The apply workflow checks the saved plan against its digest. The skipped job in each screenshot is intentional.

![Terraform run 7 with checks and plan completed](shipcheck-plan-07.jpg)

![Terraform run 8 with checks and apply completed](shipcheck-apply-08.jpg)

### Deployment after the approved apply

[Run #4](https://github.com/gohelshivam/terraform-aws-cicd/actions/runs/52980821456) used the SSM target parameter to discover the EC2 instance and the ECR repository. The final step checked the deployed image digest and commit.

![Release run 4 with Docker, temporary AWS credentials, ECR and EC2 verification completed](shipcheck-release-04.jpg)

## Evidence to retain for the infrastructure demonstration

| Demonstration | What establishes the result |
| --- | --- |
| Destruction and recreation | The completed destroy summary, the subsequent apply resource counts and different EC2 instance IDs before and after. A destroy preview alone shows intent. |
| Repeatability | A fresh plan after redeployment reports no changes. |
| Live application | The dashboard shows Release 2. Both `/health` and `/api/hello` return HTTP 200 and the same revision as run #4. |
| Resource cleanup | Review the lab resources after the demonstration. Track the state bucket, retained versions and IAM bootstrap separately. |

Keep original evidence private. Redact account details, IPs, instance IDs and credentials from public captures. Compare instance IDs locally. Keep only a redacted comparison in the report.

[Deployment runbook](../DEPLOY.md) · [Terraform configuration](../../terraform/README.md) · [Cleanup and recreation](../CLEANUP.md)
