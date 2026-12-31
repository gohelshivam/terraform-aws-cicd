#!/usr/bin/env bash
set -Eeuo pipefail
: "${DEPLOY_DOCUMENT:?Set DEPLOY_DOCUMENT}" "${EC2_INSTANCE_ID:?Set EC2_INSTANCE_ID}"
: "${DIGEST:?Missing image digest}" "${GITHUB_SHA:?}"
[[ "$DIGEST" =~ ^sha256:[0-9a-f]{64}$ && "$GITHUB_SHA" =~ ^[0-9a-f]{40}$ ]]
id=$(aws ssm send-command --instance-ids "$EC2_INSTANCE_ID" --document-name "$DEPLOY_DOCUMENT" \
  --parameters "Digest=$DIGEST,Revision=$GITHUB_SHA" --timeout-seconds 120 \
  --query 'Command.CommandId' --output text)
args=(--command-id "$id" --instance-id "$EC2_INSTANCE_ID")
# SendCommand only acknowledges receipt. Wait for the actual command result.
for _ in {1..144}; do
  if ! status=$(aws ssm get-command-invocation "${args[@]}" --query Status --output text 2>&1); then
    if [[ "$status" == *InvocationDoesNotExist* ]]; then sleep 5; continue; fi
    echo "$status" >&2
    exit 1
  fi
  case "$status" in
    Pending|InProgress|Delayed|Cancelling) sleep 5 ;;
    Success)
      output=$(aws ssm get-command-invocation "${args[@]}" --query StandardOutputContent --output text)
      if ! grep -Fxq "Healthy release $GITHUB_SHA at $DIGEST" <<< "$output"; then
        echo 'SSM completed without confirming the requested revision and image digest.' >&2
        exit 1
      fi
      echo "Verified release $GITHUB_SHA on EC2"
      exit 0 ;;
    *)
      echo "Deployment ended with status $status. Review Systems Manager Run Command history." >&2
      aws ssm get-command-invocation "${args[@]}" --query StandardErrorContent --output text >&2
      exit 1 ;;
  esac
done
echo 'Timed out waiting for SSM. Check command history before retrying.' >&2
exit 1
