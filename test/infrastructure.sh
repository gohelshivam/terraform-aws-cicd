#!/usr/bin/env bash
# Prove a reviewed plan is bound to one revision and digest. No AWS credentials or network.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
d=$(mktemp -d)
trap 'rm -rf -- "$d"' EXIT
cd "$d"
mkdir terraform tools
export GITHUB_REF=refs/heads/main GITHUB_RUN_ID=101 GITHUB_RUN_ATTEMPT=1 GITHUB_REPOSITORY=example/shipcheck
export GITHUB_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export GITHUB_STEP_SUMMARY="$d/summary"
export STATE_BUCKET=shipcheck-tf-lab-123456789012-ap-south-1-tf AWS_REGION=ap-south-1
export LAB_INPUTS='{"account_id":"123456789012","project":"shipcheck-tf-lab","region":"ap-south-1"}'
export MOCK_ROOT="$d"
cat >tools/gh <<'END'
#!/bin/bash
echo "${MOCK_HEAD:-$GITHUB_SHA}"
END
cat >tools/terraform <<'END'
#!/bin/bash
set -eu
case "$1" in
  init|validate|output) ;;
  plan) echo 'pretend-plan' > review.tfplan ;;
  show) echo '{"resource_changes":[]}' ;;
  apply) test "$4" = review.tfplan; echo applied >> "$MOCK_ROOT/results" ;;
  *) exit 2 ;;
esac
END
cat >tools/aws <<'END'
#!/bin/bash
set -eu
if [[ $1 == sts ]]; then echo 123456789012;exit; fi
[[ $1 == s3 && $2 == cp ]]
key="s3://$STATE_BUCKET/plans/shipcheck-tf-lab/$GITHUB_SHA/101-1.tfplan"
if [[ $3 == review.tfplan && $4 == "$key" ]]; then cp "$3" "$MOCK_ROOT/store"
elif [[ $3 == "$key" && $4 == review.tfplan ]]; then cp "$MOCK_ROOT/store" "$4"
else exit 2;fi
END
chmod +x tools/*
export PATH="$d/tools:$PATH"
script="$root/ops/infra.sh"
bash "$script" plan
APPROVAL=$(awk '{print $NF}' "$GITHUB_STEP_SUMMARY")
export APPROVAL
[[ "$APPROVAL" =~ ^101-1:[a-f0-9]{64}$ ]]
if APPROVAL=invalid bash "$script" apply 2>/dev/null; then exit 1; fi
if MOCK_HEAD=old bash "$script" apply; then exit 1; fi
if GITHUB_REF=refs/heads/other bash "$script" apply; then exit 1; fi
if AWS_REGION=us-east-1 bash "$script" apply; then exit 1; fi
test ! -e results
bash "$script" apply
echo tampered >> store
if bash "$script" apply 2>/dev/null >/dev/null; then exit 1; fi
test "$(wc -l < results)" -eq 1
echo 'PASS simulated infrastructure approval, current branch, region and tamper checks'
