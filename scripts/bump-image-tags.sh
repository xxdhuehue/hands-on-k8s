#!/usr/bin/env bash
# Bump the container image tags (and pull policy) in one environment's Helm values.
#
# Usage:
#   bump-image-tags.sh <dev|int|prod> <image-tag>
#
# Examples:
#   IMAGE_OWNER=xxdhuehue scripts/bump-image-tags.sh dev  a1b2c3d   # bump dev  (values.yaml)
#   IMAGE_OWNER=xxdhuehue scripts/bump-image-tags.sh int  a1b2c3d   # promote int (values-int.yaml)
#   IMAGE_OWNER=xxdhuehue scripts/bump-image-tags.sh prod a1b2c3d   # promote prod (values-prod.yaml)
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

case "$ENV" in
  dev)  suffix="" ;;
  int)  suffix="-int" ;;
  prod) suffix="-prod" ;;
  *) echo "error: unknown environment '$ENV' (expected dev|int|prod)" >&2; exit 1 ;;
esac

backend="charts/order-service/values${suffix}.yaml"
frontend="charts/order-frontend/values${suffix}.yaml"

for f in "$backend" "$frontend"; do
  [ -f "$f" ] || { echo "error: missing values file: $f" >&2; exit 1; }
done

# backend (order-service)
perl -pi -e "s#repository: .*#repository: ${REGISTRY}/${OWNER}/order-service#" "$backend"
perl -pi -e "s#tag: .*#tag: \"${TAG}\"#" "$backend"
perl -pi -e "s#pullPolicy: .*#pullPolicy: Always#" "$backend"

# frontend (order-frontend)
perl -pi -e "s#repository: .*#repository: ${REGISTRY}/${OWNER}/order-frontend#" "$frontend"
perl -pi -e "s#tag: .*#tag: \"${TAG}\"#" "$frontend"
perl -pi -e "s#pullPolicy: .*#pullPolicy: Always#" "$frontend"

echo "bumped ${ENV} -> ${REGISTRY}/${OWNER}/<image>:${TAG}"
