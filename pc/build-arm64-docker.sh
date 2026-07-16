#!/bin/bash
# arm64 docker build script (run inside linux/arm64 debian:bookworm)
# Output: pc/build-linux-arm64-gles/bin/AnimalCrossing — the aarch64 GLES
# build used by harness/smoke.sh arm64 and the RK3566 (RG353V) test package.
set -x
export DEBIAN_FRONTEND=noninteractive
apt-get update 2>&1 | tail -2
apt-get install -y --no-install-recommends \
  gcc g++ cmake make libsdl2-dev libgles-dev pkg-config \
  xvfb libgl1-mesa-dri libegl1 ca-certificates 2>&1 | tail -3
mkdir -p /work/pc/build-linux-arm64-gles
cd /work/pc/build-linux-arm64-gles || exit 1
# Target tuning: Rockchip RK3566 = Cortex-A55 (aarch64 userland). NEON is
# baseline on aarch64 — no -mfpu/-mfloat-abi needed (they're armhf-only
# flags). -fsigned-char matters: ARM defaults char to unsigned and the
# decomp assumes signed.
TUNE="-fsigned-char -mcpu=cortex-a55"
cmake .. -DPC_USE_GLES=ON -DPC_ALLOW_64BIT=ON \
  -DCMAKE_C_FLAGS="$TUNE" \
  -DCMAKE_CXX_FLAGS="$TUNE" 2>&1 | tail -20 || exit 1
make -j4 2>&1 | tee /work/pc/build-linux-arm64-gles/make.log | grep -E "^\[|Error|error:|warning: .*\[-W(error|fatal)|Built target" | tail -40
MAKE_RC=${PIPESTATUS[0]}
echo "=== MAKE EXIT: $MAKE_RC ==="
if [ "$MAKE_RC" -ne 0 ]; then
  echo "=== ERROR CONTEXT ==="
  grep -B3 -A5 -E "error:|Error " /work/pc/build-linux-arm64-gles/make.log | tail -80
  exit $MAKE_RC
fi
echo "=== FILE OUTPUT ==="
file /work/pc/build-linux-arm64-gles/bin/AnimalCrossing || find /work/pc/build-linux-arm64-gles -name AnimalCrossing -exec file {} \;
echo "=== READELF NEEDED ==="
BIN=$(find /work/pc/build-linux-arm64-gles -name AnimalCrossing -type f | head -1)
readelf -d "$BIN" | grep NEEDED
echo "=== SMOKE TEST ==="
cd "$(dirname "$BIN")" || exit 1
xvfb-run -a timeout 60 ./AnimalCrossing --verbose 2>&1 | tail -40
echo "=== SMOKE EXIT: $? ==="
