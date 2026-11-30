#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 3 ]]; then
  echo "Usage: $0 OWNER/REPO ghcr.io/IMAGE@sha256:SIGNED ghcr.io/IMAGE@sha256:UNSIGNED" >&2
  exit 2
fi
repo=$1 signed=$2 unsigned=$3
if [[ ! $repo =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  echo 'Expected OWNER/REPO.' >&2
  exit 2
fi
image="ghcr.io/$(printf '%s' "$repo" | tr '[:upper:]' '[:lower:]')-lecture09"
for ref in "$signed" "$unsigned"; do
  if [[ ${ref%@*} != "$image" || ! ${ref##*@} =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "Unexpected image digest: $ref" >&2
    exit 2
  fi
done
[[ $signed != "$unsigned" ]] || { echo 'Expected distinct digests.' >&2; exit 2; }
identity="https://github.com/$repo/.github/workflows/devsecops.yml@refs/heads/lecture-09-devsecops"
cd "$(dirname "$0")"
kube=(kubectl --context kind-lecture09)

"${kube[@]}" create namespace lecture09 --dry-run=client -o yaml | "${kube[@]}" apply -f -
sed -e "s|__IMAGE__|$image|g" -e "s|__IDENTITY__|$identity|g" k8s/policy.yaml | "${kube[@]}" apply -f -
"${kube[@]}" wait --for=condition=Ready clusterpolicy/lecture09-verify-image --timeout=120s

probe() {
  "${kube[@]}" -n lecture09 run verify-image --image="$1" --restart=Never --dry-run=server
}

probe "$signed"
for rejected in "$unsigned" "$image:unverified"; do
  if output=$(probe "$rejected" 2>&1); then
    echo "Unexpectedly admitted: $rejected" >&2
    exit 1
  fi
  printf '%s\n' "$output"
  if [[ $rejected == "$unsigned" ]]; then
    [[ $output == *lecture09-verify-image* && $output == *trusted-workflow* ]]
  else
    [[ $output == *lecture09-verify-image* && $output == *allowed-image* ]]
  fi
done

sed "s|__SIGNED__|$signed|g" k8s/deployment.yaml | "${kube[@]}" apply -f -
"${kube[@]}" -n lecture09 rollout status deployment/lecture09 --timeout=180s
