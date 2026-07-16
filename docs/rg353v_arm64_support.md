# RG353V / 64-bit ARM (aarch64) Support

How this project gained a 64-bit ARM build, developed and device-verified on an
**Anbernic RG353V** (Rockchip RK3566) running **ArkOS**. This document explains
why the existing release couldn't run on that hardware, what changed, and how
the result was verified.

## Why the release build can't run on the RG353V

The official release binary is **armhf** (32-bit ARM), targeting the Allwinner
H700 devices' muOS firmware, which ships a 32-bit userland including 32-bit
Mali GLES drivers. The RG353V is different on every relevant axis:

| | H700 devices (RG-34XX SP etc.) | RG353V |
|---|---|---|
| SoC / CPU | Allwinner H700, Cortex-A53 | Rockchip RK3566, Cortex-A55 |
| GPU / driver | Mali-G31, vendor blob | Mali-G52, **Panfrost (Mesa)** by default |
| Firmware | muOS (32-bit userland) | ArkOS / ROCKNIX (**64-bit userland only**) |

The Cortex-A55 can *execute* 32-bit code, but ArkOS and ROCKNIX ship no 32-bit
GLES userland for it to link against — so an armhf build has nothing to run
on. The only viable route is a native **aarch64 (64-bit)** build, and the
decomp's game code assumes 32-bit pointers pervasively (JSystem and emu64 cast
pointers to `u32`; static N64 display lists bake pointer values into 32-bit
initializers), which is why this took more than a recompile.

## What changed

### 1. The upstream 64-bit patch set was restored

[Dia2809's ACGC-PC-Port fork](https://github.com/Dia2809/ACGC-PC-Port)
(this project's ancestor) solved 64-bit portability on its `arm64` branch:
~210 files of small, preprocessor-gated changes (`#if UINTPTR_MAX > 0xFFFFFFFFu`)
across the decomp — GBI display-list macros that widen `Gwords.w1` to
`uintptr_t` on 64-bit, pointer-recovery helpers for values that must stay
32-bit (`pc/include/pc_gbi_ptr.h`, `pc_audio_ptr.h`), and `uintptr_t`
plumbing through jaudio_NES, JSystem, and libforest. When this project was
consolidated onto the armhf branch line, that patch set was silently lost;
this work re-imports it (with full credit to Dia2809) and ports its
platform-layer half onto this project's heavily diverged `pc/` code —
notably rewriting the texture-object facade as a real struct (`PCTexObj`)
that fits inside the decomp's opaque `GXTexObj` on both pointer sizes.

### 2. 64-bit builds are opt-in, 32-bit remains the release target

Two guards (a CMake check and a preprocessor check in `pc_platform.h`)
previously hard-blocked 64-bit configuration. They now accept an explicit
opt-in, so nobody ships a 64-bit build by accident:

```bash
cmake .. -DPC_USE_GLES=ON -DPC_ALLOW_64BIT=ON
```

64-bit builds also enable the decomp's `BUGFIXES` define (fixes for original
game buffer overflows that become fatal with larger structs) and grow the
game arena from 24MB to 48MB (pointer-bearing structs are bigger). The armhf
build sees none of this — every game-code change is compiled out on 32-bit,
verified by rebuilding and smoke-testing the armhf target after the port.

### 3. A device-compatible build pipeline

`pc/build-arm64-docker.sh` mirrors the armhf script for aarch64:

```bash
docker run --rm --platform linux/arm64 \
  -v "$PWD":/work \
  debian:bullseye bash /work/pc/build-arm64-docker.sh
```

Two hard-won lessons are encoded in it:

- **Build against Debian bullseye, not bookworm.** ArkOS is an Ubuntu
  20.04-era userland (glibc 2.31). A bookworm-built binary demands
  `GLIBC_2.34` and dies at load time on the device — the first on-device
  test failed exactly this way. The bullseye-built binary floors at
  `GLIBC_2.17`.
- Tuning is `-mcpu=cortex-a55`; no `-mfpu`/`-mfloat-abi` (armhf-only flags —
  NEON is baseline on aarch64, so the vectorized texture decoders come free).

Output: `pc/build-linux-arm64-gles/bin/AnimalCrossing`, the same directory
the test harness (`./harness/smoke.sh arm64`) uses.

### 4. Packaging and launcher for ArkOS-class firmware

- `portmaster/make-package.sh aarch64` builds
  `AnimalCrossing-ac-gc-aarch64.zip` (with an ELF architecture sanity check
  so the wrong binary can't be packaged).
- The PortMaster launcher now guards `pm_platform_helper` / `pm_finish` /
  `$GPTOKEYB` — ArkOS's older PortMaster runtime doesn't define them — and
  its SDL audio fallback chain includes `pulseaudio`
  (`pipewire,pulseaudio,alsa,dsp`), leaving muOS behavior unchanged.
- The launcher's `libs.${DEVICE_ARCH}` fallback directory resolves to
  `libs.aarch64/` automatically.

**Install on ArkOS**: copy `Animal Crossing.sh` and the `ac-gc/` folder into
the `ports/` directory of the EASYROMS partition, and place your GAFE01 USA
iso at `ports/ac-gc/rom/`. Note the game needs a **full uncompressed disc
image** (1,459,978,240 bytes) — NKit-compressed images will not work; the
port reads the disc at raw offsets.

## Verification status

- **Harness**: aarch64 GLES build passes the headless smoke test twice in a
  row, with the second run confirming the shader binary disk cache
  round-trips (`Preloaded N shader(s) from disk cache`) on a Mesa/GLES stack.
- **Device (RG353V, ArkOS, Panfrost)**: boots to gameplay, panel resolution
  auto-detected (640×480), controls and audio work, and a save made at the
  Gyroid survives a full quit/relaunch cycle — Dolphin-compatible GCI save
  integrity confirmed on 64-bit.
- **Regression**: the armhf release build compiles unchanged and passes its
  QEMU smoke test with all 64-bit changes in the tree.

Still open: extended play sessions (interiors, museum, shops, heavy acre
streaming), on-device performance measurement (the RK3566 outclasses the
H700 on paper — A55 @ ~1.8GHz vs A53 @ ~1.5GHz, G52 vs G31 — so the armhf
device's ~56 fps average should be a floor, not a ceiling), and confirming
whether Panfrost supports the GL program-binary path the shader disk cache
uses on-device (if not, the boot-splash seed warmup plus Mesa's own shader
cache cover most of the benefit).

## Credits

The 64-bit portability patch set originates from
[Dia2809's arm64 branch](https://github.com/Dia2809/ACGC-PC-Port); this
project's contribution is restoring it, porting it onto the current
(performance-optimized) platform layer, the opt-in build guards, the
glibc-2.31-compatible build pipeline, ArkOS launcher/packaging support, and
device verification on the RG353V.
