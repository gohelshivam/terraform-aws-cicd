#!/usr/bin/env bash
# Check settings and ECR publication without using any real account or registry.
set -Eeuo pipefail
lab=$(mktemp -d)
trap 'rm -rf -- "$lab"' EXIT
export PATH="$lab:$PATH" GITHUB_OUTPUT="$lab/output" CALLS="$lab/calls"
export AWS_ROLE_ARN=arn:aws:iam::123456789012:role/example EC2_INSTANCE_ID=i-1234567890abcdef0
export AWS_REGION=ap-south-1 ECR_REPOSITORY=shipcheck-test DEPLOY_DOCUMENT=shipcheck-example
export GITHUB_SHA GITHUB_RUN_ID=101 GITHUB_RUN_ATTEMPT=2 EXPECTED
GITHUB_SHA=$(printf 'a%.0s' {1..40})
EXPECTED="sha256:$(printf 'b%.0s' {1..64})"
bash ops/check-settings.sh
if EC2_INSTANCE_ID='' AWS_REGION='' bash ops/check-settings.sh 2>"$lab/errors"; then exit 1; fi
grep -q EC2_INSTANCE_ID "$lab/errors"
grep -q AWS_REGION "$lab/errors"
if ECR_REPOSITORY=123456789012.dkr.ecr.ap-south-1.amazonaws.com/example bash ops/check-settings.sh 2>"$lab/errors"; then exit 1; fi
grep -q ECR_REPOSITORY "$lab/errors"
if AWS_ROLE_ARN=private-value bash ops/check-settings.sh 2>"$lab/errors"; then exit 1; fi
if grep -q private-value "$lab/errors"; then exit 1; fi
cat > "$lab/aws" <<'MOCK'
#!/bin/bash
case "$1 $2" in
  'sts get-caller-identity') echo 123456789012 ;;
  'ecr get-login-password') echo dummy ;;
  'ecr describe-images')
    [[ "$*" == *"imageTag=$GITHUB_SHA-101-2"* ]] || exit 1
    echo "${MOCK_DIGEST:-$EXPECTED}" ;;
  *) exit 2 ;;
esac
MOCK
cat > "$lab/docker" <<'MOCK'
#!/bin/bash
echo "$*" >> "$CALLS"
case "$1" in
  login) grep -qx dummy ;;
  tag) exit 0 ;;
  push) [[ "${FAIL_PUSH:-}" != yes ]] ;;
  *) exit 2 ;;
esac
MOCK
chmod +x "$lab/aws" "$lab/docker"
if FAIL_PUSH=yes bash ops/publish.sh; then exit 1; fi
if MOCK_DIGEST=invalid bash ops/publish.sh; then exit 1; fi
[[ ! -s "$GITHUB_OUTPUT" ]]
bash ops/publish.sh
grep -Fxq "digest=$EXPECTED" "$GITHUB_OUTPUT"
registry=123456789012.dkr.ecr.ap-south-1.amazonaws.com
remote="$registry/$ECR_REPOSITORY:$GITHUB_SHA-101-2"
grep -Fxq "tag shipcheck:$GITHUB_SHA $remote" "$CALLS"
grep -Fxq "push $remote" "$CALLS"
echo 'PASS settings checks, ECR tagging, push failure and digest validation'
