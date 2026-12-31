#!/usr/bin/env bash
# Invoked by infrastructure.yml on main only. Never echo credentials or plan data into outputs.
set -Eeuo pipefail
umask 077
export TF_IN_AUTOMATION=1
: "${LAB_INPUTS:?Missing LAB_INPUTS_JSON}" "${STATE_BUCKET:?Missing LAB_STATE_BUCKET}"
[[ "$GITHUB_REF" == refs/heads/main && "$GITHUB_SHA" =~ ^[a-f0-9]{40}$ ]]
test "$(gh api "repos/$GITHUB_REPOSITORY/commits/main" --jq .sha)" = "$GITHUB_SHA"
account=$(aws sts get-caller-identity --query Account --output text)
project=$(jq -er .project <<<"$LAB_INPUTS")
[[ "$project" =~ ^[a-z][a-z0-9-]{2,20}-lab$ ]]
test "$(jq -er .account_id <<<"$LAB_INPUTS")" = "$account"
test "$(jq -er .region <<<"$LAB_INPUTS")" = "$AWS_REGION"
test "$STATE_BUCKET" = "$project-$account-$AWS_REGION-tf"
cd terraform
terraform init -input=false -lockfile=readonly -backend-config="bucket=$STATE_BUCKET" -backend-config="region=$AWS_REGION" -backend-config="key=state/workload.tfstate" -backend-config="allowed_account_ids=[\"$account\"]"
terraform validate
key="s3://$STATE_BUCKET/plans/$project/$GITHUB_SHA"
case "$1" in
  plan)
    printf '%s\n' "$LAB_INPUTS" > terraform.tfvars.json
    terraform plan -input=false -lock-timeout=3m -out=review.tfplan
    # Print the intended actions. Inspect the full Terraform plan above before approval.
    terraform show -json review.tfplan | jq -r '.resource_changes[]? | select(.change.actions != ["no-op"]) | [.address,.change.actions[]] | @tsv'
    run="$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
    aws s3 cp review.tfplan "$key/$run.tfplan" --sse AES256 --only-show-errors
    digest=$(sha256sum review.tfplan | cut -d' ' -f1)
    echo "Approval code after review: $run:$digest" >> "$GITHUB_STEP_SUMMARY"
    ;;
  apply)
    [[ "$APPROVAL" =~ ^([0-9]+-[0-9]+):([a-f0-9]{64})$ ]] || { echo 'Enter the exact reviewed plan code.' >&2; exit 1; }
    run=${BASH_REMATCH[1]}
    digest=${BASH_REMATCH[2]}
    aws s3 cp "$key/$run.tfplan" review.tfplan --only-show-errors
    echo "$digest  review.tfplan" | sha256sum -c -
    terraform apply -lock-timeout=3m -input=false review.tfplan
    terraform output
    ;;
  *) exit 2 ;;
esac
