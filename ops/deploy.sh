#!/usr/bin/env bash
# Deploy a released version of dv-aibol-amantai-8254-app to k3s (run AFTER the GitHub Environment
# "production" approval of the release run; ADR 0007). Runs on the student laptop with the
# short-lived Learner Lab credentials in env vars; nothing is stored, no token is printed.
#   ops/deploy.sh X.Y.Z
#     1. if ECR already has tag X.Y.Z (immutable): deploy it as is (rollback to an older version)
#     2. else: gh release download vX.Y.Z -> sha256sum -c SHA256SUMS -> docker load -> the image ID
#        must equal the one recorded by CI (the scanned bits) -> push X.Y.Z + <git sha 12> to ECR
#     3. on the node (SSM): ONE kubectl patch (image + change-cause together) -> rollout status
#   ops/deploy.sh --rollback      kubectl rollout undo + status (docs/rollback.md, ~13 s)
# Usage: ops/deploy.sh X.Y.Z | --rollback        Exit: 0 ok, 1 failed, 64 usage.
set -euo pipefail
usage() { sed -n '2,10p' "$0" >&2; exit 64; }
[[ $# -eq 1 ]] || usage
here="$(cd "$(dirname "$0")" && pwd)"
export PYTHONUTF8=1
REGION="${AWS_DEFAULT_REGION:-us-east-1}"
REPO=dv-aibol-amantai-8254-app
REGISTRY=633116844163.dkr.ecr.$REGION.amazonaws.com
N=dv-aibol-amantai-8254

if [[ "$1" == "--rollback" ]]; then
  "$here/node_exec.sh" <<'REMOTE'
set -euo pipefail
K="k3s kubectl -n dv-aibol-amantai-8254"; D=deploy/dv-aibol-amantai-8254-app
$K rollout undo $D
$K rollout status $D --timeout=180s
$K rollout history $D | tail -4
$K get $D -o jsonpath='{"image now: "}{.spec.template.spec.containers[0].image}{"\n"}'
REMOTE
  exit 0
fi

version="$1"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "error: version must be X.Y.Z, got '$version'" >&2; exit 64; }

if aws ecr describe-images --region "$REGION" --repository-name "$REPO" --image-ids imageTag="$version" >/dev/null 2>&1; then
  echo "ECR already has $REPO:$version (immutable): deploying it without a new push"
  cause="image $version (existing ECR tag, ops/deploy.sh)"
else
  tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
  gh release download "v$version" -D "$tmp" -p "$REPO-$version.tar.gz" -p SHA256SUMS -p image-metadata.txt
  (cd "$tmp" && sha256sum -c --ignore-missing SHA256SUMS)
  want="$(sed -n 's/^image_id=//p' "$tmp/image-metadata.txt")"
  sha="$(sed -n 's/^git_sha=//p' "$tmp/image-metadata.txt")"
  docker load -i "$tmp/$REPO-$version.tar.gz" >/dev/null
  got="$(docker image inspect "$REPO:$version" --format '{{.Id}}')"
  [[ -n "$want" && "$got" == "$want" ]] || { echo "error: image ID $got != released $want" >&2; exit 1; }
  echo "verified: SHA256SUMS ok, image ID $got = the image scanned and attested by CI (commit $sha)"
  aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
  for t in "$version" "${sha:0:12}"; do
    docker tag "$REPO:$version" "$REGISTRY/$REPO:$t"
    docker push -q "$REGISTRY/$REPO:$t"
  done
  docker logout "$REGISTRY" >/dev/null
  cause="image $version (release v$version, commit ${sha:0:12}, ops/deploy.sh)"
fi
digest="$(aws ecr describe-images --region "$REGION" --repository-name "$REPO" --image-ids imageTag="$version" \
  --query 'imageDetails[0].imageDigest' --output text)"
echo "ECR $REPO:$version digest $digest"

"$here/node_exec.sh" <<REMOTE
set -euo pipefail
K="k3s kubectl -n $N"; D=deploy/$N-app
\$K patch \$D --type=strategic -p '{"metadata":{"annotations":{"kubernetes.io/change-cause":"$cause"}},"spec":{"template":{"spec":{"containers":[{"name":"app","image":"$REGISTRY/$REPO:$version"}]}}}}'
\$K rollout status \$D --timeout=240s
\$K rollout history \$D | tail -4
\$K get pods -l app.kubernetes.io/name=$N-app -o custom-columns='POD:.metadata.name,IMAGE:.spec.containers[0].image,READY:.status.containerStatuses[0].ready'
REMOTE
echo "deployed $version. Rollback: ops/deploy.sh --rollback (or ops/deploy.sh <previous version>)"
