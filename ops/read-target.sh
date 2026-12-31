#!/usr/bin/env bash
set -Eeuo pipefail
: "${TARGET_PARAMETER:?Missing LAB_TARGET_PARAMETER}" "${GITHUB_ENV:?}"
[[ "$TARGET_PARAMETER" =~ ^/([a-z0-9-]+-lab)/target$ ]]
project=${BASH_REMATCH[1]}
payload=$(aws ssm get-parameter --name "$TARGET_PARAMETER" --query Parameter.Value --output text)
export EC2_INSTANCE_ID ECR_REPOSITORY DEPLOY_DOCUMENT
EC2_INSTANCE_ID=$(jq -er .instance_id <<< "$payload")
ECR_REPOSITORY=$(jq -er .repository <<< "$payload")
DEPLOY_DOCUMENT=$(jq -er .document <<< "$payload")
[[ "$ECR_REPOSITORY" == "$project-app" && "$DEPLOY_DOCUMENT" == "$project-deploy" ]]
bash ops/check-settings.sh
printf 'EC2_INSTANCE_ID=%s\nECR_REPOSITORY=%s\nDEPLOY_DOCUMENT=%s\n' "$EC2_INSTANCE_ID" "$ECR_REPOSITORY" "$DEPLOY_DOCUMENT" >> "$GITHUB_ENV"
for attempt in {1..60}; do
  state=$(aws ssm get-connection-status --target "$EC2_INSTANCE_ID" --query Status --output text) || state=waiting
  if [[ "$state" == connected ]]; then exit 0; fi
  sleep 10
done
echo "EC2 is not connected to SSM. Check instance profile, internet route and startup." >&2
exit 1
