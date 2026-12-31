# Connect GitHub after the first local deployment

The local steps in [START-HERE.md](../START-HERE.md) work independently. This guide covers the team's GitHub assignment and a live demonstration. Use your authorized Shipcheck repository. Keep an existing working deployment available throughout testing. Do not push these workflows into a production branch without reviewing the existing automation.

## 1 · Set the permission boundary

Use a dedicated AWS lab account and one authorized non-root setup identity. The following is a permissions checklist for the AWS account owner. The PowerShell helper signs in with temporary credentials. It does not grant itself new permissions. The GitHub roles are defined in [bootstrap/identity](../bootstrap/identity/main.tf) and the EC2 profile in [the IAM module](../terraform/modules/iam/main.tf).

| Principal | Intended access |
| --- | --- |
| Local setup operator | Read the public Canonical SSM parameter and image metadata. Manage this lab's S3 bucket, policy, versioning, encryption, lifecycle, ownership and public access block. Manage only the lab roles and instance profile, attach SSM core, pass only the host role to EC2. Optional GitHub trust setup requires permission to manage the lab roles and, only if missing, create the account's GitHub provider. |
| Local operator using the full guide | Also needs the union of lab planning, apply and deployment permissions. A local operator needs read/write/lock for the identity and workload state keys. Keep any ability to create or change IAM roles with a trusted administrator. |
| Plan role | Read infrastructure, host profile and workload state, use its lock, write the candidate plan to the review prefix. |
| Apply role | Read the approved plan, manage workload state, provision lab infrastructure, pass only the host role. No permission to edit IAM. Creation and discovery APIs require broader access than tagged updates. Review IAM controls and account guardrails before enabling. |
| Deploy role | Read the lab target parameter, authenticate and push to the lab ECR repo, send the project-specific document to matching tagged instances, read command and connection status. |
| EC2 host | SSM managed instance core plus ECR login and pull for only the lab repository. |

Do not store AWS keys, temporary credentials or SSH keys in repository secrets. AWS OIDC trust checks both the audience and the exact GitHub subject. Main-branch workflows can request the plan/deploy roles. Protect main and review every change to workflows, scripts and Docker build inputs. Apply requires a separate environment. Do not permit untrusted workflows to use it.

## 2 · Add project files to the existing repository

1. Use a feature branch. Compare your latest changes before copying. The contents of `shipcheck/` belong at repository root. Include dotfiles, `.github/workflows` and the three Terraform provider locks. Preserve the repository's own `.git`. Keep generated files out. Do not include a copy of the original CloudFormation deployment workflow.
2. Before merging, make sure the repository variable `LAB_DEPLOY_ENABLED` is absent or `false`. Check the changed files and PR checks. Confirm the project is for your isolated lab and that unrelated working infrastructure remains intact.
3. In **Settings → Environments**, create `terraform-apply`. Restrict deployment branches to `main` only. Configure a required reviewer and prevent self-review where available. If the repository lacks these controls, the workflow still requires a separate manual approval code. That alone does not enforce a second person. Use local review or an organization-approved environment when independent approval is mandatory.
4. Run **Actions → Shipcheck CI and CD → Run workflow** on main with deployment disabled. Open the summary and copy only the displayed `repo:…:ref:refs/heads/main` subject. It may contain numeric IDs following `@`. Use it exactly. Never copy an OIDC token. This lab supports GitHub's standard name or ID-bound subjects. Custom organization subjects need a reviewed trust-policy change.

## 3 · Configure OIDC once

In AWS IAM → Identity providers, look for `token.actions.githubusercontent.com` with audience `sts.amazonaws.com`. If present, reuse it. If it is absent, the account owner can authorize creating it once. Run exactly one of the following options in the original local folder after setup.

```powershell
$subject = Read-Host "Paste the main branch subject from the workflow summary"
```

**Provider already exists**

```powershell
.\lab.ps1 github -Subject $subject
```

**Provider absent and creation approved**

```powershell
.\lab.ps1 github -Subject $subject -CreateOidc
```

Review the identity plan, then approve only the intended lab roles and optional provider. The script prints the repository variable names and values. Under **Settings → Secrets and variables → Actions → Variables**, add one variable per row. Paste only the value to the right of the equals sign. Keep these values private to your team.

| Variable | Value |
| --- | --- |
| `LAB_REGION` | The setup region, normally `ap-south-1` |
| `LAB_STATE_BUCKET` | The dedicated versioned bucket name |
| `LAB_INPUTS_JSON` | One-line JSON with project, account, region, AMI, OS and reviewer IPv4 CIDR. Contains no credentials. Refresh after an input change. |
| `LAB_TARGET_PARAMETER` | `/shipcheck-tf-lab/target` by default |
| `LAB_PLAN_ROLE_ARN` | The plan role ARN |
| `LAB_APPLY_ROLE_ARN` | The environment-bound apply role ARN |
| `LAB_DEPLOY_ROLE_ARN` | The deploy role ARN |
| `LAB_DEPLOY_ENABLED` | Start with `false`. Change to `true` only after target verification. |

An account ID, IP or ARN may be visible in Terraform plan logs. Use a private repository for sensitive lab metadata. If the role subject is wrong, fix the exact subject. Never change it to a wildcard.

## 4 · Provision or update via Actions

1. In **Shipcheck Terraform**, choose main, operation `plan` and leave approval empty. The checks run formatting, validation, mocked module tests, Trivy and a simulated approval test. Normal application pushes do not invoke this workflow.
2. Review the full Terraform plan. In a lab already applied locally expect no drift. For a real automated provisioning demonstration, use this flow to recreate the isolated lab after a supervised cleanup. Avoid duplicate environments.
3. If changes are necessary, copy the plan summary's `run-attempt:digest` approval code. On the **same main commit**, start another manual run with operation `apply` and that exact code. Complete the environment review. The apply job retrieves the saved plan by commit and run, checks its SHA-256 digest and applies that exact plan. It never silently generates a new plan. Review codes identify plans and are not credentials.
4. A changed commit, input, expired plan or altered state calls for a fresh plan and review. Run a second plan and record whether it reports zero changes. Do not change the local inputs and the GitHub inputs independently.
5. After any VM replacement, review the Terraform outputs, EC2 tags and SSM target before releasing. Keep local generated settings consistent with CI.

## 5 · Deploy a real change

1. Set `LAB_DEPLOY_ENABLED` to `true` after verifying the lab target. Run **Shipcheck CI and CD** manually on main. Inspect CI tests, Docker smoke checks, digest publication, SSM success and expected revision.
2. Open the Terraform URL from the approved IPv4. Check `/health` and `/api/hello`. The environment should be `ec2` and the revision should equal the main commit SHA. A local ZIP build uses a content-based revision instead.
3. Change the visible heading in `public/index.html` from **Shipcheck** to **Shipcheck · Release 2**. Keep the word Shipcheck for the dashboard test. Review, commit and merge the change into main using the normal repository process.
4. Confirm the application workflow starts, no infrastructure apply starts, the image is pushed to ECR and the new title is visible. Compare the health revision with the new commit. A direct EC2 URL is reachable only by the approved IPv4. GitHub verifies the app through Systems Manager from inside the instance.
5. Rollback first checks the pinned image label. On a failed container start or bad local probe, the host restores the last successful Compose settings and rechecks them. The failed job stays red. On an unsuccessful first deployment there is no earlier image to restore. A registry, network or external laptop failure alone does not imply a bad running app. Inspect Run Command history before retrying. The simulated rollback test is safe to repeat. The single-host design can have a short interruption during updates.

## Evidence for the mentor

Record real timestamps, commit, sanitized results and screenshots after performing the work. Keep raw screenshots private. Redact tokens, account details, private paths and IPs as appropriate. Attach only reviewed redacted evidence to your submission.

- [ ] AWS provider validation, mocked tests and scan report with decisions
- [ ] Plan, reviewer approval and successful apply, EC2 instance and tags
- [ ] S3 encryption, versioning and locking configuration
- [ ] CI tests, image digest, SSM command success, dashboard and health response
- [ ] New commit, automatic release and updated dashboard revision
- [ ] Unchanged second plan and rollback test result
- [ ] Test-only destruction, recreation, different instance ID and verified redeployment
- [ ] Final resource and billing review

[GitHub OIDC for AWS](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws) · [GitHub environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) · [AWS Systems Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/run-command.html)
