#!/usr/bin/env bash
# Run in a fresh CI checkout. Use an isolated project so cleanup only touches this run.
set -Eeuo pipefail
: "${GITHUB_SHA:?Missing commit SHA}"
export IMAGE="shipcheck:$GITHUB_SHA" APP_ENV=ci HOST_PORT=18080 BIND_IP=127.0.0.1
compose=(docker compose -f ops/compose.ec2.yaml -p "shipcheck-ci-${GITHUB_RUN_ID:-local}")
cleanup() {
  result=$?
  if (( result != 0 )); then "${compose[@]}" logs --tail=40 api || true; fi
  "${compose[@]}" down || true
}
docker build --pull --build-arg "REVISION=$GITHUB_SHA" --tag "$IMAGE" .
trap cleanup EXIT
"${compose[@]}" up --detach --pull never --wait --wait-timeout 90
"${compose[@]}" ps
node ops/smoke.js "http://127.0.0.1:$HOST_PORT" "$GITHUB_SHA" ci
