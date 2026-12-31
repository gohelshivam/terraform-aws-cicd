# Validation record

This record separates checks performed on the assembled project from demonstrations still needed in a real AWS lab. Keep the second group open until you have your own evidence.

## Executed on the project files

| Check | Result |
| --- | --- |
| Node 24.24.0 clean dependency installation and test suite | 7 passed, 0 failed. Verified the dashboard, both API endpoints, 404s, caching, private paths and invalid port handling. |
| Both Compose configurations | Parsed successfully with Docker Compose. |
| Bash syntax and release simulations | Passed. Tests include a failed pull, unexpected revision, failed first release, stale health response, prior release restoration, SSM output mismatch, registry tagging and publish failure. |
| Infrastructure approval simulation | Passed. Rejected wrong branch, stale commit, wrong region, invalid approval and changed plan bytes. |
| PowerShell 7 parser and isolated command simulation | Both scripts parsed. Synthetic CLI responses exercised check, setup, plan, apply, deploy, GitHub settings, IP update, status, destroy and removal of the lab IAM profile. No AWS session was used. |
| Three GitHub workflow files | Passed actionlint. |
| Terraform 1.17.3 | Recursive formatting check passed. All three AWS roots initialized with backend disabled and locks read-only. HashiCorp-signed AWS provider 6.75.0 checksums obtained for Windows amd64 and Linux amd64. |
| Local Terraform exercise | Real built-in resource created, shown in state, second plan unchanged, then destroyed. This exercised all nine commands in the practice guide. |
| EC2 user data | Rendered with a sample region and registry, 4,654 raw bytes, passed Bash syntax check. No installation on a live host was performed. |
| Trivy 0.77.0 configuration scan | Ran with embedded rules. Two findings listed below. No other high or critical finding in that scan. Real account inputs were absent. |

## Scanner findings to review before use

The scan script prints these findings and explicitly allows them only for the specified file, resource and rule. Other high or critical findings fail the job. This is a lab configuration. Review these exceptions with your team and change the design if their standards require it.

- **CRITICAL AWS-0104** on the network module. The lab permits outbound TCP 80 and 443 to any IPv4 destination for Ubuntu package repositories, Docker, SSM and ECR. A compromised instance could use these destinations for outbound traffic. The security group does not allow arbitrary inbound access. For stricter controls, use approved mirrors and an egress proxy or private endpoints and remove this exception.
- **HIGH AWS-0132** on the state bucket. Server-side encryption uses SSE-S3 (AES256) with S3-managed keys. A customer-managed KMS key would give separate key policy and audit controls and can introduce extra cost. If the account requires it, configure the key, bucket, backend, plan uploads and scoped key permissions together before removing the exception.

## Remaining live checks

The packaging environment blocked the local socket used by the Terraform AWS provider. The AWS roots could initialize but their full validation and Terraform mock-provider tests could not complete here. Run the local check in [START-HERE.md](../START-HERE.md) and resolve any errors before approving AWS changes.

The Docker daemon, the user's Windows installation, GitHub repository settings, AWS authorization, service quotas, actual EC2 boot, ECR push, live rollback, cloud no-change result and cloud recreation have not been verified. No AWS resource was created and no live screenshot is included. Follow [the evidence checklist](DEPLOY.md) after successful execution. Do not present simulated runs as cloud results.
