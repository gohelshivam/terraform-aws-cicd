#!/usr/bin/env bash
# Report setting names only. Never echo credentials or secret identifiers.
set -euo pipefail
missing=0
for key in AWS_ROLE_ARN EC2_INSTANCE_ID AWS_REGION ECR_REPOSITORY DEPLOY_DOCUMENT; do
  if [[ -z "${!key:-}" ]]; then
    echo "::error::Missing $key in Settings > Secrets and variables > Actions." >&2
    missing=1
  fi
done
((missing == 0)) || exit 1
fail() { echo "::error::Invalid $1. Check the Terraform lab outputs. $2" >&2; exit 1; }
[[ "$AWS_ROLE_ARN" =~ ^arn:aws:iam::[0-9]{12}:role/[a-zA-Z0-9/_+=,.@-]+$ ]] || fail AWS_ROLE_ARN 'Use AwsRoleArn.'
[[ "$EC2_INSTANCE_ID" =~ ^i-([0-9a-f]{8}|[0-9a-f]{17})$ ]] || fail EC2_INSTANCE_ID 'Use InstanceId.'
[[ "$AWS_REGION" =~ ^[a-z]{2}-[a-z]+-[0-9]+$ ]] || fail AWS_REGION 'Use Region.'
[[ "$ECR_REPOSITORY" =~ ^[a-z0-9]+([._/-][a-z0-9]+)*$ && "$ECR_REPOSITORY" != *".amazonaws.com/"* ]] || fail ECR_REPOSITORY 'Use the EcrRepository name only.'
[[ "$DEPLOY_DOCUMENT" =~ ^[a-zA-Z0-9_.-]{3,128}$ && "$DEPLOY_DOCUMENT" != AWS-* ]] || fail DEPLOY_DOCUMENT 'Use DeploymentDocument.'
