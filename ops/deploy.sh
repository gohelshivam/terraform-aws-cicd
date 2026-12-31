#!/usr/bin/env bash
# SSM calls this root-owned script with two strictly validated arguments.
set -Eeuo pipefail
umask 077
export PATH="/snap/bin:$PATH"
cd "$(dirname -- "$0")"
exec 9>deploy.lock
flock -n 9 || { echo 'Deployment already running' >&2; exit 1; }
digest=${1:?Missing digest}
revision=${2:?Missing revision}
[[ "$digest" =~ ^sha256:[0-9a-f]{64}$ && "$revision" =~ ^[0-9a-f]{40}$ ]] || exit 2
region=$(cat region)
repository=$(cat repository)
registry=${repository%%/*}
image="$repository@$digest"
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -rf -- "$DOCKER_CONFIG"; rm -f -- candidate.env' EXIT
aws ecr get-login-password --region "$region" | docker login --username AWS --password-stdin "$registry"
docker pull "$image"
# Refuse to replace a working service if the image label disagrees with the requested release.
label=$(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$image")
[[ "$label" == "$revision" ]] || { echo 'Unexpected image revision' >&2; exit 1; }
printf 'IMAGE=%s\nBIND_IP=0.0.0.0\nHOST_PORT=80\nAPP_ENV=ec2\n' "$image" > candidate.env
start_release() {
  docker compose --env-file "$1" up -d --pull never --wait --wait-timeout 90
}
probe() {
  curl --max-time 5 -fsS http://127.0.0.1/health |
    jq -e --arg rev "$revision" '.status == "ok" and .revision == $rev' >/dev/null &&
  curl --max-time 5 -fsS http://127.0.0.1/api/hello |
    jq -e --arg rev "$revision" '.revision == $rev and .environment == "ec2" and (.message | length) > 0' >/dev/null
}
if start_release candidate.env && probe; then
  if [[ -f .env ]]; then cp .env previous.env; fi
  mv candidate.env .env
  echo "Healthy release $revision at $digest"
else
  echo 'Release failed verification.' >&2
  if [[ -s .env ]]; then
    echo 'Restoring last verified Compose settings.' >&2
    start_release .env
    prior=$(sed -n 's/^IMAGE=//p' .env)
    revision=$(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$prior")
    probe || { echo 'Rollback verification failed' >&2; exit 1; }
    echo "Restored verified release $revision" >&2
  else
    docker compose --env-file candidate.env down
  fi
  exit 1
fi
