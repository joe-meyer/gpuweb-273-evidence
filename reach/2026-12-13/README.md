# Reach update, 2026-12-13

This adds to `../platform-reach.md` (collected 2026-11-28). It covers three of that file's gaps:
- the time window behind the gpuinfo figures;
- why Android lags on 64-bit integers;
- what the three browser engines' shader compilers have today.

Every figure was read on 2026-12-13 from the source named next to it.

## 1. Vulkan coverage, last year vs all time

The 2026-11-28 figures were gpuinfo's default view. That page has an "Age" filter, and its default
is **Recent (1y)**: devices with a report in the last year. The same pages with `age=historic`
count every device ever reported. Both are below, from `fetch_gpuinfo.py`; the output is in
`vulkan-coverage.json`.

| Feature | Age | all | Windows | Linux | Android | macOS | iOS |
|---|---|---|---|---|---|---|---|
| `shaderInt64` | last year | 68.6 | 95.5 | 94.7 | **52.6** | 98.7 | 100 |
| | all time | 57.9 | 95.4 | 95.6 | **35.1** | 95.6 | 94.7 |
| `shaderInt16` | last year | 96.8 | 89.4 | 95.6 | 99.7 | 100 | 100 |
| | all time | 87.2 | 76.8 | 75.8 | 93.8 | 100 | 100 |
| `shaderInt8` | last year | 99.0 | 98.8 | 96.9 | 99.9 | 100 | 100 |
| | all time | 96.8 | 98.9 | 96.9 | 95.4 | 100 | 100 |
| `storageBuffer16BitAccess` | last year | 97.1 | 97.3 | 96.9 | 97.0 | 100 | 100 |
| | all time | 96.5 | 98.4 | 98.0 | 94.4 | 100 | 100 |
| `storageBuffer8BitAccess` | last year | 96.1 | 96.9 | 96.0 | 95.8 | 100 | 100 |
| | all time | 94.8 | 97.1 | 97.5 | 91.3 | 100 | 100 |
| `uniformAndStorageBuffer16BitAccess` | last year | 76.5 | 95.0 | 93.6 | 59.9 | 100 | 100 |
| `uniformAndStorageBuffer8BitAccess` | last year | 75.7 | 94.4 | 93.6 | 58.8 | 100 | 100 |
| `shaderBufferInt64Atomics` | last year | 73.8 | 87.8 | 89.6 | 68.2 | 22.7 | 0 |

All figures are percentages of devices. They are not weighted by users, and gpuinfo shows no
counts behind them. `shaderInt8` and the 8-bit storage flag come from gpuinfo's Vulkan 1.2 page.
Read them as a share of devices that report 1.2-level features, not of all devices.

## 2. Android: 64-bit integers depend on the driver, not the GPU

gpuinfo's per-device lists for `shaderInt64` on Android, last year only, have:
- **779 devices with it.** That list shows the first driver version known to support it.
- **773 without it.**

The raw rows are in `vk-android-int64-devices.json`. They were read through the site's own listing
page, in the built-in browser.

**Who lacks it.** Of the 773 without it:
- Qualcomm: 385
- ARM: 343
- Huawei Maleoon GPUs: about 41 (none of their devices has it)
- a few emulators and software devices

**Same GPU, split by driver age:**

| GPU | With `shaderInt64` (first supporting driver) | Without |
|---|---|---|
| Mali-G57 MC2 | 43 devices (r48, r49, r54, r56) | 134 devices (r26, r32, r38) |
| Mali-G68 MC4 | 9 (r49) | 13 (r26, r32) |
| Mali-G610 MC6 | 6 (3 on r54; 3 on Mesa-style versions) | 20 (r32, r38) |
| Adreno 730 | 13 (11 on 512.744 or later) | 60 (59 on 512.615, 1 on 512.676) |
| Adreno 740 | 9 (512.762 to 512.849) | 50 (49 on 512.676, 1 on 512.819) |
| Adreno 750, 830, 840 | 52, 64, 46 | 2, 0, 1 |

**By vendor:**
- **ARM.**
  - With it: 307 of the 324 ARM devices first have it on driver r40 or later.
  - Without it: none of the ARM devices runs a driver newer than r38, apart from two oddly numbered
    entries.
  - The same version can appear in both lists. Version numbers only show the trend, not an exact
    cut-off.
  - Taken together, ARM's proprietary driver appears to have added `shaderInt64` around r40. We
    haven't found a release note confirming it.
- **Qualcomm.**
  - Without it: 347 of the 385 run 512.676 or older.
  - With it: 257 of the 305 have it from 512.744 or later.
- **Adreno 6xx is the exception.** None of the Adreno 6xx devices with `shaderInt64` uses Qualcomm's
  driver. All 28 are Mesa's open-source Turnip driver or other non-Qualcomm builds, on Adreno 610 to
  660. Qualcomm's driver reports no `shaderInt64` on those chips, even at 512.762 and later.
  - We haven't checked whether Turnip uses native instructions or splits the work into 32-bit ones.

**Reading.** The Android gap is mostly old drivers, and Android devices rarely get GPU driver
updates. So reach should rise as phones are replaced. The all-time figure (35.1%) against last year's
(52.6%) points the same way. Hardware isn't what's stopping it on Mali or on Adreno 7xx/8xx. On
Adreno 6xx, it's Qualcomm's driver.

## 3. Metal: MoltenVK's rule

KhronosGroup/MoltenVK at `5189f8de86` (2026-10-13), `MoltenVK/MoltenVK/GPUObjects/MVKDevice.mm`:
- `shaderInt64 = true` on `MTLGPUFamilyApple3` and later, and on `MTLGPUFamilyMac1`.
- `shaderInt16` and `shaderInt8` are always true.

MoltenVK generates MSL with 64-bit integers on Mac1 GPUs (Intel and AMD Macs). That's indirect
evidence on the open Mac2 question from gpuweb#5152, not an Apple statement. The 11-28 file's gap,
"Mac2 64-bit integer support from a primary Apple source", is still open.

## 4. The browser engines' shader compilers

| Engine | Commit read | Integer widths in its WGSL compiler |
|---|---|---|
| Chrome: Dawn/Tint | google/dawn `a5cd6a0446` (2026-12-13) | No 64-bit or 8/16-bit integer extension in `src/tint/lang/wgsl/wgsl.def` (all the enables are listed below). Its internal IR does have `u64`, `u16`, `u8` and `i8` types (`src/tint/lang/core/type/`). `u64` is used today to lower `atomic_vec2u_min_max`, with the SPIR-V, MSL and HLSL writers emitting it. `i8`/`u8` are used by `chromium_experimental_subgroup_matrix`. There is no `i64` or `i16` type. |
| Firefox: wgpu/naga | gfx-rs/wgpu `f872ef51a` (2026-12-12) | `i64`/`u64` behind `enable wgpu_int64;` and `i16`/`u16` behind `enable wgpu_int16;`. Both are native-only (`Features::SHADER_INT64`, `SHADER_I16`) and never exposed to the web. No 8-bit types. naga does not implement the standard `atomic_vec2u_min_max` enable (it isn't in its enable list). |
| Safari: WebKit | WebKit/WebKit `735aa55863` (2026-12-13) | `Source/WebGPU/WGSL/Types.h` lists only `AbstractInt`, `i32` and `u32` among integer types. There is no internal 64-bit type. |

Tint's enable list at that commit:
- standard: `f16`, `clip_distances`, `dual_source_blending`, `subgroups`, `primitive_index`,
  `subgroup_size_control`, `atomic_vec2u_min_max`, `view_instancing`;
- Chromium-only: `chromium_*`.

**Dawn on D3D12** (`src/dawn/native/d3d12/PhysicalDeviceD3D12.cpp`):
- DXC is used only when the GPU reports Shader Model 6.0 or later and Chrome's `kWebGPUUseDXC`
  platform feature is on. Otherwise Dawn uses FXC.
- With FXC, Dawn turns off the features that need DXC: `shader-f16`, `subgroups`,
  `subgroup-size-control`.
- 64-bit integers in HLSL need SM 6.0 and DXC, so a 64-bit feature would join that list. There's
  precedent: `shader-f16` already ships this way.

**Dawn's 4x8 packed dot product** (same file): Dawn falls back to emulated code where SM 6.4/6.6 or
DXC is missing (`PolyFillPacked4x8DotProduct`, `D3D12PolyFillPackUnpack4x8`). That's precedent for a
built-in that's always available, native where the hardware has it and emulated elsewhere.

## 5. Our own GPUs

`our-gpus.md`: every integer-width flag is true on the RTX 4070 Laptop (615.71.09), llvmpipe
(Mesa 26.0.8) and the RX 6700 XT (Windows, 26.10.1). The 780M and the Intel laptop weren't
reachable. This confirms the database rows on real drivers. It says nothing about reach.

## Still open

- **Android WebGPU eligibility.** Which Android devices Chrome enables WebGPU on at all. If that is
  already limited to newer drivers, then 64-bit coverage among devices that have WebGPU is above 52.6%.
- **Firefox on D3D12.** Which compiler (FXC or DXC) it uses, and whether that would gate 64-bit
  integers there.
- **Mac2.** 64-bit integer support from an Apple source.
- **The MSL spec itself** (over 10 MB, not read):
  - the MSL version that introduced `long`;
  - its overflow, shift and division rules;
  - `mulhi`.
- **The Intel iGPU and Radeon 780M probes.**
