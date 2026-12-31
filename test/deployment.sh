#!/usr/bin/env bash
# Exercise the actual shell control flow. Simulate AWS, Docker and the HTTP server.
# No credentials, network, Docker daemon or root access required.
set -Eeuo pipefail
root=$(pwd)
lab=$(mktemp -d)
trap 'rm -rf -- "$lab"' EXIT
cp ops/deploy.sh "$lab/"
cd "$lab"
mkdir mocks
export PATH="$lab/mocks:$PATH"
export GITHUB_SHA DIGEST EC2_INSTANCE_ID=i-test DEPLOY_DOCUMENT=test-doc
GITHUB_SHA=$(printf 'a%.0s' {1..40})
DIGEST="sha256:$(printf 'b%.0s' {1..64})"
echo 'ap-south-1' > region
echo 'test.invalid/repository' > repository
cat > mocks/aws <<'MOCK'
#!/bin/bash
case "$1 $2" in
  'ecr get-login-password') echo dummy ;;
  'ssm send-command') echo cmd-test ;;
  'ssm get-command-invocation')
    case "$*" in
      *'--query Status'*) echo "${SSM_RESULT:-Success}" ;;
      *'--query StandardOutputContent'*) echo "Healthy release $GITHUB_SHA at ${RESULT_DIGEST:-$DIGEST}" ;;
      *) echo 'Simulated failure' ;;
    esac ;;
  *) exit 2 ;;
esac
MOCK
cat > mocks/docker <<'MOCK'
#!/bin/bash
echo "$*" >> calls
case "$1" in
  login) cat >/dev/null ;;
  image) echo "${LABEL_OVERRIDE:-$GITHUB_SHA}" ;;
  compose)
    if [[ "$*" == *'candidate.env up'* && "${FAIL_UP:-}" == yes ]]; then exit 10; fi ;;
  pull) [[ "${FAIL_PULL:-}" != yes ]] ;;
  *) exit 2 ;;
esac
MOCK
cat > mocks/curl <<'MOCK'
#!/bin/bash
if [[ "$*" == */health ]]; then
  if [[ -n "${PROBE_OVERRIDE:-}" && ! -e first_probe ]]; then
    touch first_probe
    export GITHUB_SHA="$PROBE_OVERRIDE"
  fi
  jq -n --arg rev "$GITHUB_SHA" '{revision:$rev,status:"ok"}'
else
  jq -n --arg rev "$GITHUB_SHA" '{revision:$rev,message:"Hello",environment:"ec2"}'
fi
MOCK
chmod +x mocks/*
if bash deploy.sh invalid "$GITHUB_SHA"; then exit 1; fi
[[ ! -f calls ]]
if LABEL_OVERRIDE=wrong bash deploy.sh "$DIGEST" "$GITHUB_SHA"; then exit 1; fi
[[ ! -f .env ]]
if FAIL_UP=yes bash deploy.sh "$DIGEST" "$GITHUB_SHA"; then exit 1; fi
grep -q 'candidate.env down' calls
bash deploy.sh "$DIGEST" "$GITHUB_SHA"
grep -q "repository@$DIGEST" .env
cp .env saved
next="sha256:$(printf 'c%.0s' {1..64})"
cp calls old-calls
if FAIL_PULL=yes bash deploy.sh "$next" "$GITHUB_SHA"; then exit 1; fi
cmp saved .env
[[ $(grep -c '^compose' calls) == "$(grep -c '^compose' old-calls)" ]]
if PROBE_OVERRIDE=stale bash deploy.sh "$next" "$GITHUB_SHA" 2>roll.log; then exit 1; fi
grep -q "Restored verified release" roll.log
cmp saved .env
grep -q -- '--env-file .env up' calls
[[ ! -e candidate.env ]]
bash deploy.sh "$next" "$GITHUB_SHA"
cmp saved previous.env
grep -q "$next" .env
bash "$root/ops/send-command.sh"
if RESULT_DIGEST="$next" bash "$root/ops/send-command.sh"; then exit 1; fi
if SSM_RESULT=Failed bash "$root/ops/send-command.sh"; then exit 1; fi
echo 'PASS simulated release, rollback and command status checks'
