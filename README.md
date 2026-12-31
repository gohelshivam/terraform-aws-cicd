# Shipcheck · Node.js, Docker and Terraform on AWS

**[Start here in Hindi / Hinglish](START-HERE.md)** for Windows PowerShell, AWS sign-in, region and account checks, a first deployment and troubleshooting. The first run works from the extracted folder. GitHub can be connected later.

Shipcheck is the existing Express dashboard and API. This edition provisions an isolated test environment in Mumbai by default. The existing server, registry and stack stay separate. Do not import them into this state. This is an HTTP teaching lab for public demo data only.

| Task | Start here |
| --- | --- |
| Learn all nine Terraform commands without an AWS account | [Local practice](practice/README.md) |
| Understand state, dependencies and configuration | [Terraform](terraform/README.md) |
| Provision, publish and verify from Windows | [PowerShell guide](START-HERE.md) |
| Set up GitHub approvals, roles, automatic releases and evidence | [CI/CD runbook](docs/DEPLOY.md) |
| Destroy, recreate or retire the test environment | [Cleanup](docs/CLEANUP.md) |
| Check test scope and scan findings | [Validation record](docs/VALIDATION.md) |

## Architecture

```mermaid
flowchart TD
    A["Approved local setup"] --> S["S3 versioned state and locks"]
    A --> I["Instance profile and optional OIDC roles"]
    P["Infrastructure workflow"] --> R["Review plan and approve"]
    R --> T["Terraform workload"]
    L["Local PowerShell"] --> T
    T <--> S
    T --> V["VPC with one public subnet"]
    V --> G["Internet gateway and route"]
    V --> F["Security group"]
    G --> E["Ubuntu EC2 with encrypted disk"]
    F --> E
    I --> E
    T --> D["Private ECR and SSM target"]
    B["Reviewer IPv4 only"] -->|"TCP 80"| F
```

```mermaid
flowchart TD
    A["Push to main or manual run"] --> B["Tests and container smoke test"]
    B --> C["GitHub OIDC deploy role"]
    C --> D["Push immutable ECR image"]
    D --> E["SSM command with digest"]
    E --> F["Compose on EC2"]
    F --> G{"Healthy and correct revision?"}
    G -->|Yes| H["Save verified settings"]
    G -->|No| I["Restore previous release if present"]
    I --> J["Report failed deployment"]
```

The app workflow reads its target from a Systems Manager parameter. The infrastructure workflow has no push trigger. GitHub release deployment is disabled until explicitly enabled. The EC2 security group permits one IPv4 source on port 80. Port 22 is closed. Docker publishes container port 3000 on the host's port 80. The instance gets its credentials from its role. No PEM file is needed.

## Local checks executed for this package

Run from the project directory in Bash. These checks need Node.js 24, Docker Compose, Bash, jq, Terraform, Trivy and actionlint. The script tests use local substitutes for remote calls. The Compose commands check configuration only.

```bash
npm ci --ignore-scripts --no-audit --no-fund
npm test
docker compose config --quiet
docker compose -f ops/compose.ec2.yaml config --quiet
bash test/deployment.sh
bash test/pipeline.sh
bash test/infrastructure.sh
terraform fmt -recursive -check
actionlint .github/workflows/*.yml
bash ops/scan.sh
```

The scanner reports two documented exceptions. See [validation scope](docs/VALIDATION.md). AWS provider validation, a real Docker build, live AWS provisioning, GitHub Actions and deployment screenshots require the operator's environment. Do not mark them verified until they have been run and recorded.

## Repository hygiene

Keep the three `.terraform.lock.hcl` files, `.github/workflows`, examples and ignore files. Exclude local input files, backend files, environment files, plan files, Terraform working directories, state and credentials. Never upload a working directory as a new ZIP after deploying. Review the staged file list and diffs before any commit. Keep unredacted evidence private.

[Deployment results and screenshots](docs/release-evidence/README.md)
