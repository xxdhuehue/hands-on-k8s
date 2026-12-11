#!/usr/bin/env bash
# Bump the container image tags (and pull policy) for one environment's overlays.
#
# Usage:
#   bump-image-tags.sh <dev|int|prod> <image-tag>
#
# Examples:
#   IMAGE_OWNER=xxdhuehue scripts/bump-image-tags.sh dev  a1b2c3d   # bump dev
#   IMAGE_OWNER=xxdhuehue scripts/bump-image-tags.sh prod a1b2c3d   # promote to prod
#
# Used by CI for DEV (auto-bump on every push to main), and by you for INT/PROD
# promotion (merge the branch, then run this for the target environment).
#
# Uses `perl -pi` because it is portable across macOS (BSD) and Linux (GNU), unlike
# `sed -i`, whose in-place flag differs between the two.
set -euo pipefail

ENV="${1:?usage: bump-image-tags.sh <dev|int|prod> <tag>}"
TAG="${2:?usage: bump-image-tags.sh <dev|int|prod> <tag>}"

REGISTRY="${REGISTRY:-ghcr.io}"
OWNER="${IMAGE_OWNER:-xxdhuehue}"   # set IMAGE_OWNER if you fork this repo

backend="deploy/overlays/${ENV}/kustomization.yaml"
frontend="deploy/frontend/overlays/${ENV}/kustomization.yaml"

for f in "$backend" "$frontend"; do
  [ -f "$f" ] || { echo "error: missing overlay file: $f" >&2; exit 1; }
done

# backend (order-service)
perl -pi -e "s#image: order-service:.*#image: ${REGISTRY}/${OWNER}/order-service:${TAG}#" "$backend"
perl -pi -e "s#imagePullPolicy: (Never|IfNotPresent)#imagePullPolicy: Always#" "$backend"

# frontend (order-frontend)
perl -pi -e "s#image: order-frontend:.*#image: ${REGISTRY}/${OWNER}/order-frontend:${TAG}#" "$frontend"
perl -pi -e "s#imagePullPolicy: (Never|IfNotPresent)#imagePullPolicy: Always#" "$frontend"

echo "bumped ${ENV} overlays -> ${REGISTRY}/${OWNER}/<image>:${TAG}"
