#!/usr/bin/env bash
# Clone or update the component repositories for a standalone build.
set -Eeuo pipefail

BUILD_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
COMPONENTS_DIR="${UBTON_COMPONENTS_DIR:-$BUILD_DIR/.components}"
MANIFEST="$BUILD_DIR/components.yaml"

command -v git >/dev/null 2>&1 || { echo "git is required" >&2; exit 1; }

mkdir -p "$COMPONENTS_DIR"

python3 - "$MANIFEST" <<'PY' > /tmp/ubton-components.tsv
import sys, yaml
with open(sys.argv[1], encoding="utf-8") as fh:
    data = yaml.safe_load(fh)
for name, spec in data["components"].items():
    print(f"{name}\t{spec['url']}\t{spec.get('ref', 'main')}")
PY

while IFS=$'\t' read -r name url ref; do
  target="$COMPONENTS_DIR/$name"
  if [[ -d "$target/.git" ]]; then
    echo "[ubton] updating $name"
    git -C "$target" fetch --tags --quiet origin
    git -C "$target" checkout --quiet "$ref"
    git -C "$target" pull --ff-only --quiet origin "$ref" || true
  else
    echo "[ubton] cloning $name ($ref)"
    git clone --quiet --branch "$ref" "$url" "$target"
  fi
done < /tmp/ubton-components.tsv

echo "[ubton] components ready in $COMPONENTS_DIR"
