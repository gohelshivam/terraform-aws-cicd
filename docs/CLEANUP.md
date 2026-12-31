# Safe teardown and recreation

## Delete only the test workload

1. Keep the old working stack and its registry. Verify that the new lab is separate. Capture required evidence. Never remove the old system as part of this demo.
2. Set `LAB_DEPLOY_ENABLED` to `false` if GitHub is connected. Wait for all pipeline work to finish. Do not allow concurrent local or CI changes.
3. In the same original folder, confirm the lab account, region and resource addresses. Make sure every address belongs to this disposable workload. Stop if there is any doubt. The default prefix is `shipcheck-tf-lab`.

```powershell
aws sts get-caller-identity --profile shipcheck --query Account --output text
.\lab.ps1 status
```

4. The following command will remove the new EC2 and root disk, **all images in the dedicated lab ECR**, the repository, SSM target and deployment document, lab security group, routes, subnet, gateway and VPC. Back up any wanted release first. It does not delete the state bucket or the IAM bootstrap.

```powershell
.\lab.ps1 destroy
```

Type `DESTROY shipcheck-tf-lab` only if the account and lab match. Inspect Terraform's destroy plan. Enter `yes` only after confirming every deletion. Check that the instance is terminated, the lab disk and ECR are gone and the workload state list is empty. If interrupted, keep state and review any remaining resources before retrying.

## Recreate the dedicated test environment

Retain both bootstrap roots and the original folder. Use either the approved Actions plan/apply flow or the commands below. A new instance ID and public IPv4 are expected. Redeploy because the lab registry was removed. Confirm the SSM parameter points at the new host. Then re-enable releases if needed.

```powershell
.\lab.ps1 plan
.\lab.ps1 apply
.\lab.ps1 status
.\lab.ps1 deploy
.\lab.ps1 verify
.\lab.ps1 plan
```

Record the new ID, health result and no-change plan. Destroy the test workload again when the exercise is complete.

## Retire the lab

After the workload has been destroyed, the following optional command removes the dedicated IAM roles and instance profile. Keep releases disabled. Approve the exact `REMOVE IAM shipcheck-tf-lab` prompt and Terraform's plan only after review.

```powershell
.\lab.ps1 remove-identity
```

If this lab created the shared GitHub provider, the helper targets only lab roles, policies and the host module. The protected OIDC provider stays in identity state. A provider reused from the account is outside state. Do not delete a shared provider. Remove the unused GitHub variables and disable lab automation.

The protected state bucket and its versions **remain billable**. Keep it for repeat labs. For permanent retirement have the account owner verify there are no remaining state consumers, preserve a secure backup of state and retention evidence, and transfer responsibility for any retained OIDC provider. Only when no resource depends on these states and deletion is authorized, empty the dedicated bucket including object versions and delete markers. Review the exact bucket name and account again. The owner may then remove the bucket's `prevent_destroy` guard in the isolated bootstrap root, inspect its destroy plan using the original local state and approve removal. Do not delete a bucket shared by any other project. Never delete state in order to remove resources.

Review AWS Billing and Cost Explorer by service and region after billing data updates. Check for retained EBS volumes, images, IPv4, state storage or stopped instances. Simply stopping the VM does not complete cleanup.
