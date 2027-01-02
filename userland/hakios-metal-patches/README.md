# hakios-metal patches for spes (Adreno 610, iOS 16.7)

Direct Metal -> Adreno 610 (`0x06010001`, 132 KiB GMEM) backend running underneath
`spes`'s iOS 16.7 `NativeBridgeMetalFrontend.mm` as an opt-in alternate bundle
(`NegroniMetal-hakios`), keeping `NegroniMetal.m2v` and `research/spes-b199-home-drawfast2`
intact as instant rollback.

## Contents

- `davinci-metal-spes-a610.patch` — full `git diff` against `research/davinci-metal`:
  - Adreno 610 support (`HAKIOS_METAL_A610`, 132 KiB GMEM, UBWC `1125x2436` / `2436x1125` via Mesa `fdl6_layout` `overUbwcBuffer`)
  - RedwoodGPU msm ABI (`kRedwoodUserptr` `0x49`, `kRedwoodSurface` `0x7e`)
  - Unbound SSBO `nullDescriptor` matching Turnip (`render.cpp`)
  - Named function constants (`FunctionConstant::name`, hashed in compiler cache keys, `HM_COMPILER_VERSION "v13"`)
  - Post-DCE live texture slot scan in `lowerFbRead()` (`compiler.cpp`)
  - Plane-0 luma `{offset, rowBytes}` parameter on `Texture::wrapSurface` / `wrapTwoPlanes` (`texture.hpp`, `texture.cpp`)
- `davinci-mesa-named-fc.notes.txt` — exact `air_constant_value.name` addition in `nir_air.h` and `!air.function_constants` extraction in `air_to_nir.c`.
- Adapter: `userland/hakios-metal-bridge/hakios_nmb_adapter.cpp` (implements the `nmb_*` C ABI, `kRedwoodSurface` hook, GPU UBWC->linear readback blit for `spesShots`, seed-cached BT.601/BT.709 NV12->RGBA8 conversion for `MTLPixelFormatYCBCR8_420_2P` (500), and env-selectable `SPES_HM_*` tuning flags).

## Verified production env (`/private/var/db/negronimetal/env`)

- `SPES_HM_GMEM=0` (sysmem)
- `SPES_HM_FETCH_LEAN=1` (lean sysmem framebuffer-fetch barrier)
- Keeps all frontend wins (`SPES_BG_CACHE=1`, `SPES_BVCM_MODE=1`, `SPES_BAR_CACHE=1`, `SPES_BAR_FUSE=1`), real Home Indicator bar ON, full `1125x2436`, Wi-Fi auto-join ON.

## Verified results on spes

- **Home Screen swipe (`b273-sysmem-lean`, `all84-phase0.img`)**: `249-260 f/5 s` (`52.0 fps`, best `1v/2v/3v/4v = 223/35/1/1`, `85.8%` 1-vsync) vs `m2v` `b199` (`233-244`, `48.8 fps`, `188/56/0/0`). `3.3x` fewer buffers, `-101 MB` pool (`196 MB` vs `297 MB`), `15 ms` pipeline compile, 0 faults.
- **Geometry Dash (`b274-gd`, `all84-phase0.img`, `2436x1125` UBWC shared with `NegroniGL`)**: 8/8 crisp full-color shots; menu locked `60.0 fps` (`298-301 f/5 s`, best `301/0/0/0`, GPU `5.99-6.04 ms`); live gameplay `138-169 f/5 s`, GPU `11.4-13.7 ms`, 0 faults.
- **Instagram (`b278-ycbcr-rgb`, `all84-vs-phase0.img`)**: 16/16 crisp true-color shots (photos, reels, live video, natural skin tones); `172-232 f/5 s` (`46.4 fps`, best `1v/2v/3v/4v = 188/23/13/7`, `81.4%` 1-vsync) vs `m2v` `b198` (`107-122`, `24.4 fps`, `68/21/15/8`). `3.3x` fewer buffers, `8-11 us` cache flush (vs `79-449 us`), 0 crashes, 0 faults.

## Rebuild & rollback

- Rebuild: `./userland/hakios-metal-bridge/build.sh`
- Rollback to `m2v` (`b199`): `tools/spes-root-sync.py rollback research/spes-b199-home-drawfast2 --write`
