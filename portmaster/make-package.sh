#!/bin/bash
# make-package.sh - Assemble the PortMaster zip.
#   armhf   -> RG-34XX SP and other H700/muOS devices (the release target)
#   aarch64 -> 64-bit CFWs (e.g. RG353V/RK3566 on ArkOS/ROCKNIX), test builds
#
# Usage: ./make-package.sh [armhf|aarch64] [path/to/AnimalCrossing] [output.zip]
#   arch default:   armhf (existing callers, incl. CI, need no change)
#   binary default: <repo>/pc/build-armhf/bin/AnimalCrossing            (armhf)
#                   <repo>/pc/build-linux-arm64-gles/bin/AnimalCrossing (aarch64)
#   output default: portmaster/AnimalCrossing-ac-gc-<arch>.zip
#
# Zip layout (matches the install guide in README.md):
#   Animal Crossing.sh          -> copy to ROMS/Ports/ on the SD card
#   ports/ac-gc/AnimalCrossing
#   ports/ac-gc/shaders/        (canonical copies from pc/shaders/)
#   ports/ac-gc/rom/README.txt  (user supplies their own GAFE01 iso)
#   ports/ac-gc/libs.<arch>/    (empty; device libs used, fallback .so drop-in)
set -e

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"

ARCH=armhf
case "${1:-}" in armhf|aarch64) ARCH="$1"; shift ;; esac
case "$ARCH" in
  armhf)   DEFAULT_BIN="$REPO/pc/build-armhf/bin/AnimalCrossing"
           ELF_PATTERN='ELF 32-bit.*ARM' ;;
  aarch64) DEFAULT_BIN="$REPO/pc/build-linux-arm64-gles/bin/AnimalCrossing"
           ELF_PATTERN='ELF 64-bit.*aarch64' ;;
esac

BIN="${1:-$DEFAULT_BIN}"
OUT="${2:-$HERE/AnimalCrossing-ac-gc-$ARCH.zip}"
case "$OUT" in /*) ;; *) OUT="$PWD/$OUT" ;; esac

[ -f "$BIN" ] || { echo "$ARCH binary not found: $BIN"; exit 1; }
file "$BIN" | grep -q "$ELF_PATTERN" || {
  echo "wrong architecture: $(file "$BIN")"; echo "expected: $ELF_PATTERN"; exit 1; }

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

PORT="$STAGE/ports/ac-gc"
mkdir -p "$PORT"
cp -R "$HERE/ac-gc/." "$PORT/"
# Ship only the matching arch's fallback-libs dir (launcher resolves
# libs.${DEVICE_ARCH} at runtime).
rm -rf "$PORT/libs.armhf" "$PORT/libs.aarch64"
mkdir -p "$PORT/libs.$ARCH"
# pc/shaders/ is the canonical shader source; overwrite any staged copies.
mkdir -p "$PORT/shaders"
cp "$REPO/pc/shaders/"* "$PORT/shaders/"
cp "$BIN" "$PORT/AnimalCrossing"
chmod +x "$PORT/AnimalCrossing"
cp "$HERE/Animal Crossing.sh" "$STAGE/Animal Crossing.sh"

rm -f "$OUT"
(cd "$STAGE" && zip -qr "$OUT" .)
echo "Package: $OUT"
unzip -l "$OUT"
