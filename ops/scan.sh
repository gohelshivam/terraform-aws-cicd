#!/usr/bin/env bash
# Run in project root. Keep two reviewed findings visible. All other HIGH and CRITICAL findings fail.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
if ! command -v trivy >/dev/null; then
  curl --retry 3 -fsSL https://github.com/aquasecurity/trivy/releases/download/v0.77.0/trivy_0.77.0_Linux-64bit.tar.gz -o "$tmp/trivy.tar.gz"
  echo "c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6  $tmp/trivy.tar.gz" | sha256sum -c -
  tar -xzf "$tmp/trivy.tar.gz" -C "$tmp" trivy
  export PATH="$tmp:$PATH"
fi
for dir in bootstrap terraform; do
  trivy config --skip-version-check --skip-check-update --skip-dirs '**/.terraform' --severity HIGH,CRITICAL --format json --output "$tmp/report" "$dir"
  jq -er '.Results | length > 0' "$tmp/report" >/dev/null
  jq -r '.Results[] | .Target as $path | .Misconfigurations[]? | [$path,.Severity,.ID,.Title] | @tsv' "$tmp/report"
  # AES256 instead of a billable CMK. Outbound TCP 80/443 for Ubuntu mirrors and AWS APIs.
  jq -e --arg dir "$dir" '[.Results[] | .Target as $p | .Misconfigurations[]? |
     select(
       ((($dir=="bootstrap" and $p=="state/main.tf" and .ID=="AWS-0132" and .CauseMetadata.Resource=="aws_s3_bucket_server_side_encryption_configuration.state") or
         ($dir=="terraform" and $p=="modules/network/main.tf" and .ID=="AWS-0104" and .CauseMetadata.Resource=="module.network")) | not))] | length==0' "$tmp/report" >/dev/null
done
