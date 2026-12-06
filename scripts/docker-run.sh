#!/usr/bin/env bash
# Host-side wrapper: build the pinned container and run the real build inside it.
set -Eeuo pipefail

BUILD_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=/dev/null
source "$BUILD_DIR/config/build.conf"

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: docker is required for the default build. Set UBTON_NO_DOCKER=1 to run on the host." >&2
  exit 1
fi

if [[ -n "${UBTON_COMPONENTS_DIR:-}" ]]; then
  COMPONENTS_DIR=$(cd "$UBTON_COMPONENTS_DIR" && pwd)
elif [[ -d "$BUILD_DIR/../ubton-desktop" ]]; then
  COMPONENTS_DIR=$(cd "$BUILD_DIR/.." && pwd)
else
  COMPONENTS_DIR="$BUILD_DIR/.components"
  mkdir -p "$COMPONENTS_DIR"
fi

WORK_DIR="${UBTON_WORK_DIR:-$BUILD_DIR/.work}"
OUT_DIR="${UBTON_OUT_DIR:-$BUILD_DIR/out}"
mkdir -p "$WORK_DIR" "$OUT_DIR"

log() { printf '\033[1;36m[ubton]\033[0m %s\n' "$*" >&2; }
log "building container image $UBTON_DOCKER_IMAGE"
docker build \
  --pull \
  --build-arg "UBUNTU_BASE=${UBTON_CONTAINER_IMAGE:-ubuntu:24.04}" \
  --tag "$UBTON_DOCKER_IMAGE" \
  "$BUILD_DIR/docker" >/dev/null

log "starting build inside $UBTON_DOCKER_IMAGE"
args=(
  --rm
  --privileged
  --network host
  --env UBTON_IN_DOCKER=1
  --env "UBTON_COMPONENTS_DIR=/work/components"
  --env "UBTON_WORK_DIR=/work/work"
  --env "UBTON_OUT_DIR=/work/out"
  --volume "$BUILD_DIR:/work/build"
  --volume "$COMPONENTS_DIR:/work/components"
  --volume "$WORK_DIR:/work/work"
  --volume "$OUT_DIR:/work/out"
  --workdir /work/build
)
if [[ -t 0 && -t 1 ]]; then
  args+=(-it)
fi
exec docker run "${args[@]}" "$UBTON_DOCKER_IMAGE" ./build.sh "$@"
