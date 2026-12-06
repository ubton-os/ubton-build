#!/usr/bin/env bash
# Boot the ISO in QEMU. Default: 1 GB RAM serial self-test.
# With --gui: boot the live desktop and capture a screenshot.
set -Eeuo pipefail

ISO=${1:-}
[[ -n "$ISO" && -f "$ISO" ]] || { echo "usage: $0 <iso> [--gui]" >&2; exit 2; }
MODE=${2:-serial}

require() { command -v "$1" >/dev/null 2>&1 || { echo "missing: $1" >&2; exit 1; }; }
require qemu-system-x86_64
require xorriso

TMP=$(mktemp -d "${TMPDIR:-/tmp}/ubton-test.XXXXXX")
cleanup() {
  if [[ -n "${QPID:-}" ]] && kill -0 "$QPID" 2>/dev/null; then
    kill "$QPID" 2>/dev/null || true
    wait "$QPID" 2>/dev/null || true
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT

echo "[ubton] extracting kernel and initrd"
xorriso -osirrox on -indev "$ISO" -extract /casper/vmlinuz "$TMP/vmlinuz" >/dev/null 2>&1
xorriso -osirrox on -indev "$ISO" -extract /casper/initrd "$TMP/initrd" >/dev/null 2>&1
chmod 0644 "$TMP/vmlinuz" "$TMP/initrd"

ACCEL=()
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
  ACCEL=(-enable-kvm -cpu host)
fi

if [[ "$MODE" == "--gui" ]]; then
  echo "[ubton] booting live desktop with 1 GB RAM"
  QMP="$TMP/qmp.sock"
  qemu-system-x86_64 \
    -m 1024 -smp 2 -machine q35 "${ACCEL[@]}" \
    -cdrom "$ISO" \
    -display none -vnc 127.0.0.1:9 \
    -qmp "unix:$QMP,server,nowait" \
    -monitor none -no-reboot >/dev/null 2>&1 &
  QPID=$!
  for _ in $(seq 1 60); do
    [[ -S "$QMP" ]] && break
    sleep 1
  done
  echo "[ubton] waiting for the desktop (75 s)"
  sleep 75
  python3 - "$QMP" "$TMP/screen.ppm" <<'PY'
import json, socket, sys, time
sock, out = sys.argv[1], sys.argv[2]
s = socket.socket(socket.AF_UNIX)
s.settimeout(15)
for _ in range(30):
    try:
        s.connect(sock)
        break
    except OSError:
        time.sleep(1)
else:
    raise SystemExit("QMP socket did not appear")
f = s.makefile("rwb")
f.write(json.dumps({"execute": "qmp_capabilities"}).encode() + b"\n"); f.flush()
f.readline()
f.write(json.dumps({"execute": "screendump", "arguments": {"filename": out}}).encode() + b"\n"); f.flush()
print(f.readline().decode().strip())
PY
  if [[ -f "$TMP/screen.ppm" ]]; then
    out="$(cd "$(dirname "$ISO")" && pwd)/ubton-desktop.png"
    python3 - "$TMP/screen.ppm" "$out" <<'PY'
from PIL import Image
import sys
Image.open(sys.argv[1]).save(sys.argv[2])
PY
    echo "[ubton] screenshot: $out"
  else
    echo "[ubton] screenshot was not captured" >&2
    exit 1
  fi
  exit 0
fi

echo "[ubton] booting serial self-test with 1 GB RAM"
set +e
timeout 420 qemu-system-x86_64 \
  -m 1024 -smp 2 -machine q35 "${ACCEL[@]}" \
  -cdrom "$ISO" \
  -kernel "$TMP/vmlinuz" -initrd "$TMP/initrd" \
  -append "boot=casper console=ttyS0,115200n8 loglevel=4 systemd.unit=multi-user.target ubton.selftest=1 fsck.mode=skip" \
  -display none -serial "file:$TMP/serial.log" \
  -monitor none -no-reboot >/dev/null 2>&1
rc=$?
set -e

if grep -q 'UBTON_SELFTEST_OK' "$TMP/serial.log"; then
  echo "[ubton] serial self-test passed"
  grep -E 'UBTON_SELFTEST|Mem:|MemAvailable|Firefox|systemd-analyze' "$TMP/serial.log" || true
  tail -20 "$TMP/serial.log"
  exit 0
fi

echo "[ubton] serial self-test failed (qemu rc=$rc)" >&2
tail -80 "$TMP/serial.log" >&2 || true
exit 1
