# Integer widths other than 32 bits in WGSL: backend support and reach

A first pass at the investigation step for [gpuweb#273](https://github.com/gpuweb/gpuweb/issues/273), as described there[^dj2]:

> There needs to be an investigation into what backend platforms support which widths. If they require extensions, and if so, what the reach is of those extensions.

It covers 8-, 16- and 64-bit integers on Vulkan, D3D12 and Metal. It also covers what the three browser engines' WGSL compilers have today, and one measurement of what 64-bit integers are worth. It does not propose anything; the last section only lists what a proposal would have to settle.

Everything was read on **2026-12-13**. Each claim links to its source. Code is linked at the commit that was read. The device-database figures are live pages and will drift.

## Summary

| Width | Vulkan | D3D12 | Metal |
|---|---|---|---|
| 64-bit | Optional `shaderInt64` (core 1.0)[^vk10]. Devices reported in the last year: Windows 95.5%, Linux 94.7%, **Android 52.6%**, macOS 98.7%, iOS 100%. | Optional `Int64ShaderOps`[^d3d-opt1], with `int64_t` from Shader Model 6.0[^hlsl-scalar]. 88.2% supported, about 0.2% not, 11.6% unknown (Steam-weighted)[^d3d-int64]. | `long`/`ulong` from MSL 2.2, and in buffers from MSL 2.3, with no GPU-family condition[^msl-spec]. The feature tables list "64-bit integer math" for Apple3 (A9) and later[^mtl-tables]. MoltenVK reports it on Intel/AMD Macs too[^mvk-1217]. |
| 16-bit | Optional `shaderInt16` (core 1.0)[^vk10] plus `storageBuffer16BitAccess` (core 1.1)[^vk11]. Arithmetic: Windows 89.4%, Android 99.7%. Storage: about 97%. | Optional `Native16BitShaderOpsSupported`[^d3d-opt4], with 16-bit types from SM 6.2[^hlsl-scalar]. 79.8% supported[^d3d-int16]. | Core MSL types `short`/`ushort`, with no version or GPU-family note[^msl-spec]. |
| 8-bit | Optional `shaderInt8` plus `storageBuffer8BitAccess` (core 1.2)[^vk12]. About 96–99%. | No 8-bit scalar type in HLSL[^hlsl-scalar]. Only packed 4×8-bit dot products (SM 6.4)[^hlsl-sm64]. | Core MSL types `char`/`uchar`, with no version or GPU-family note[^msl-spec]. |

## 64-bit

### Vulkan

`shaderInt64` is an optional core 1.0 feature. Storage needs no separate flag. From gpuinfo's core 1.0 page, filtered by platform, for devices reported in the last year (`age=recent`, the page's default) and for all devices ever reported (`age=historic`)[^vk10]:

| `shaderInt64` | all | Windows | Linux | Android | macOS | iOS |
|---|---|---|---|---|---|---|
| Last year | 68.6% | 95.5% | 94.7% | 52.6% | 98.7% | 100% |
| All time | 57.9% | 95.4% | 95.6% | 35.1% | 95.6% | 94.7% |

gpuinfo's macOS and iOS rows are Vulkan through MoltenVK on Metal, not Metal itself.

**Android lags because of driver age, more than hardware.** gpuinfo lists the individual Android devices reported in the last year[^vk-android-yes][^vk-android-no]. On 2026-12-13 there were 779 with `shaderInt64` and 773 without. Tallying the two lists by GPU and driver:

- **Who lacks it.** Qualcomm 385, ARM 343, Huawei (Maleoon GPUs) 41, other 4.
- **The same GPU shows up on both sides, split by driver version:**

  | GPU | With `shaderInt64` (first supporting driver) | Without (driver) |
  |---|---|---|
  | Mali-G57 MC2 | 43 devices (r48–r56) | 134 devices (r26–r38) |
  | Mali-G68 MC4 | 9 (r49) | 13 (r26, r32) |
  | Adreno 730 | 13 (11 on 512.744 or later) | 60 (512.615, 512.676) |
  | Adreno 740 | 9 (512.762–512.849) | 50 (49 on 512.676) |
  | Adreno 750 / 830 / 840 | 52 / 64 / 46 | 2 / 0 / 1 |

- **ARM.** 307 of the 324 ARM-GPU devices with it first show it on driver r40 or later. Almost all without it are on r38 or older.
- **Qualcomm.**
  - Without it: 347 of the 385 are on 512.676 or older.
  - With it: 257 of the 305 have it from 512.744 or later.
- **Adreno 6xx is the exception.** All 28 Adreno 6xx devices with `shaderInt64` run Mesa's Turnip or other non-Qualcomm drivers. On these chips Qualcomm's own driver doesn't report it, even on 512.762 and later.
- **Huawei Maleoon:** none of the 41 devices has it.

So on Mali and Adreno 7xx/8xx the limit is the driver shipped with the phone, and coverage rises as phones are replaced. The jump from 35.1% (all time) to 52.6% (last year) fits that. These are counts of device models in gpuinfo's lists, not users, and the lists change as reports arrive.

**Which of these phones get WebGPU at all.** Chrome's WebGPU blocklist decides by GPU vendor and Android version, not by driver version[^chrome-blocklist]:

- **ARM, Qualcomm and Intel:** allowed on Android 12 and later with Vulkan. ARM is also allowed on OpenGL ES.
- **Imagination:** Android 16 and later with Vulkan, or 13 and later with OpenGL ES.
- **Samsung (Xclipse) and Huawei (Maleoon):** blocked.
- **Other vendors:** blocked.

So the 41 Huawei devices without `shaderInt64` don't get WebGPU anyway. But neither do the 30 Samsung devices with it.

Counting only ARM, Qualcomm and Intel devices in the two lists, 637 have `shaderInt64` and 729 don't: 46.6%, lower than the 52.6% overall. The lists don't record each device's Android version, so the Android 12 cut can't be applied here. That cut removes older phones, which are the ones more likely to have old drivers.

### D3D12

- **Capability:** `D3D12_FEATURE_DATA_D3D12_OPTIONS1.Int64ShaderOps`[^d3d-opt1].
- **Types:** HLSL's `int64_t`/`uint64_t` arrived in Shader Model 6.0[^hlsl-scalar].
- **Compiler:** wgpu documents its 64-bit integer support on DX12 as "DXC only"[^wgpu-features].
- **Coverage**, from d3d12infodb weighted by the Steam Hardware Survey among DX12 systems[^d3d-int64]:
  - 88.17% supported, 0.21% not, 11.62% unknown;
  - supported: WARP, AMD GCN1 and later, NVIDIA Kepler and later, Intel Gen9 and later, Qualcomm Snapdragon X1/X2, Moore Threads S80;
  - missing: NVIDIA Fermi, Intel Gen7.5, Snapdragon 8cx Gen 3;
  - the site warns that its Steam weighting "may be generally inaccurate".

### Metal

- **The language:** the Metal Shading Language Specification (version 4.1, dated 2026-06-04) says[^msl-spec]:
  - `long`/`int64_t` and `ulong`/`uint64_t` exist on "All OS: Metal 2.2 and later", with no GPU-family qualifier (Table 2.1, pages 25–26);
  - "In Metal 2.3 and later, Metal supports buffers that contain long or ulong data types" (page 86).

  So arithmetic needs MSL 2.2, and 64-bit values in buffers need MSL 2.3. That matches the MSL 2.3 requirement in both MoltenVK and wgpu.
- **Apple GPUs:** Apple's Metal Feature Set Tables (dated October 23, 2026, page 4) list "64-bit integer math" from family **Apple3** (A9/A10) on[^mtl-tables]. That's every iPhone and iPad GPU from 2015 on, and every Apple-silicon Mac.
- **64-bit atomics** are a separate, narrower row[^mtl-tables]:
  - full support from Apple9;
  - min/max on Apple8, macOS only.

  `atomic_vec2u_min_max` already covers this[^atomic-proposal].
- **Intel/AMD Macs** (the "Mac2" family) are not covered by the current tables.
  - A 2025 comment in gpuweb#5152 says 64-bit integer math "is not supported by Mac2 Metal feature sets"[^5152-mac2].
  - **MoltenVK disagrees in practice.**
    - It has advertised `shaderInt64` on macOS since January 2021, conditioned on the Metal Shading Language version (MSL 2.3, macOS 11) rather than the GPU family[^mvk-1217].
    - Its current code enables it on `MTLGPUFamilyMac1` as well as Apple3+[^mvk-int64].
    - wgpu likewise documents its Metal support as "MSL 2.3+"[^wgpu-features].
  - **gpuinfo lists Mac GPUs with `shaderInt64`.** Across all time, the list includes 19 Intel, 49 AMD and 8 NVIDIA Mac GPU models[^vk-mac-yes]. Among them are Intel HD Graphics 5000 (2013), AMD FirePro D300 (2013 Mac Pro) and NVIDIA Kepler GPUs such as the GT 650M.
  - **The 30 macOS devices listed without it**[^vk-mac-no] are mostly reports from 2020–2021, before that MoltenVK change. The same GPU models appear later in the supported list.
  - **The spec agrees.** The MSL spec puts no GPU-family condition on `long`/`ulong`, only the language version. The feature tables' "Apple3" row is about the Apple GPU family, and the tables don't cover Mac2 at all.
  - So the language spec and two implementations say 64-bit integers work on these Macs from MSL 2.3 on. Nobody here has tested correctness on one.

## 16-bit

- **Vulkan:**
  - `shaderInt16` (core 1.0)[^vk10]: 96.8% of last year's devices, but 89.4% on Windows and 99.7% on Android. All time: 87.2%.
  - `storageBuffer16BitAccess` (core 1.1)[^vk11]: 97.1%.
  - The variant that also covers uniform buffers, `uniformAndStorageBuffer16BitAccess`: 76.5%, and 59.9% on Android.
- **D3D12:**
  - `Native16BitShaderOpsSupported`[^d3d-opt4], with `int16_t`/`uint16_t` from SM 6.2[^hlsl-scalar]: 79.81% supported[^d3d-int16].
  - Missing on AMD GCN1–GCN4, NVIDIA Fermi through Pascal, Intel Gen7.5 and Gen9, and Snapdragon 8cx Gen 3.
- **Metal:** wgpu lists 16-bit integers as "always available"[^wgpu-features], and MoltenVK sets `shaderInt16` unconditionally[^mvk-int16].

## 8-bit

- **Vulkan:** `shaderInt8` and `storageBuffer8BitAccess` (core 1.2)[^vk12]: 99.0% and 96.1% of last year's devices. This page counts devices that report Vulkan 1.2-level features, not all devices. The uniform-buffer variant is 75.7%.
- **D3D12:**
  - HLSL's scalar types have no 8-bit integer[^hlsl-scalar].
  - SM 6.4 adds only packed 4×8-bit dot products[^hlsl-sm64], which WGSL already exposes as `dot4I8Packed`/`dot4U8Packed`.
- **Metal:** MoltenVK sets `shaderInt8` and 8-bit storage unconditionally[^mvk-int8].

The D3D12 gap makes 8-bit the least portable width, even though it has the widest Vulkan coverage.

## The browser engines' WGSL compilers today

- **Chrome (Dawn/Tint):**
  - **No extension.** Tint's WGSL extension list has none for 8-, 16- or 64-bit integers[^tint-ext].
  - **Internal types.** Tint's internal IR does have `u64`, `u16`, `u8` and `i8` types[^tint-types]:
    - `u64` is used to lower `atomic_vec2u_min_max`[^tint-atomic];
    - `i8`/`u8` are used by `chromium_experimental_subgroup_matrix`[^tint-ext].
  - **DXC on D3D12.** Dawn uses DXC only when the GPU supports SM 6.0 or later and Chrome's `kWebGPUUseDXC` switch is on[^dawn-dxc]. Without DXC it turns off `shader-f16`, `subgroups` and `subgroup-size-control`[^dawn-fxc]. A 64-bit feature would presumably sit in the same list, since HLSL 64-bit integers need SM 6.0 and wgpu needs DXC for them.
  - **Precedent for emulation.** Dawn already falls back to emulated code for the packed 4×8 dot product and pack/unpack when SM 6.4/6.6 or DXC is missing[^dawn-polyfill].
- **Firefox (wgpu/naga):**
  - Native wgpu has `i64`/`u64` behind `enable wgpu_int64;` and `i16`/`u16` behind `enable wgpu_int16;`[^naga-ext].
  - Both are native-only features (`SHADER_INT64`, `SHADER_I16`), not exposed to the web[^wgpu-features].
  - The `wgpu_int64` directive was added in gfx-rs/wgpu#11155[^wgpu-11155], which I wrote.
  - naga has no 8-bit types, and doesn't list the standard `atomic_vec2u_min_max` enable[^naga-ext].
  - **On D3D12, Firefox always compiles with DXC.** It loads `dxcompiler.dll`[^ff-dxc], and a Windows build without DXC turns WebGPU off[^ff-nodxc]. So DXC wouldn't gate 64-bit integers in Firefox the way it can in Chrome.
- **Safari (WebKit):** the WGSL compiler's only integer types are `AbstractInt`, `i32` and `u32`[^webkit-types].

## Why 64-bit is worth it: one measurement

The use case measured is big-integer arithmetic: per-thread 256- to 1,024-bit multiplication and Montgomery multiplication. Every kernel was checked against exact arithmetic before timing[^bench].

**`u32` emulation vs `u64`.** The ratios below are computed from the benchmark's table[^bench]. On each GPU, the `u32`-only emulation that WGSL allows today takes this many times longer than the same kernels written with `u64`:

| GPU (Vulkan) | `u32` time ÷ `u64` time |
|---|---|
| RTX 4070 Laptop | 2.9× to 7.6× |
| RX 6700 XT | 2.3× to 2.4× |
| Radeon 780M | 1.8× to 2.2× |

**`u64` vs SPIR-V's carry and extended-multiply instructions.** `u64` was also faster than the same math written with `OpIAddCarry`/`OpUMulExtended`[^bench]:
- 1.8× to 2.4× on the RTX 4070, where those instructions compile poorly[^nvidia];
- 1.1× to 1.2× on the AMD parts.

For this workload, a 64-bit type is worth more than the carry and high-multiply built-ins proposed in gpuweb#1565[^1565].

**In a browser.** The `u32` emulation ran in Chromium within about 4% of native Vulkan[^bench]. That was one run, on an RX 6700 XT.

**Limits.** This is one workload on three GPUs from two vendors, with no Intel, Apple, Qualcomm or Mali GPUs. Other workloads in #273 point the same way: Halide's WebGPU backend[^273-halide] and a BLAKE2b implementation running 20–30% behind OpenCL[^273-blake]. The 8- and 16-bit use cases raised in #5152 (memory footprint, ML, video) aren't measured here.

## What a proposal would need to settle

What this data suggests discussing:

- **Features per width.** One optional feature and `enable` per width, like `shader-f16`, seems to fit better than one combined feature. Support differs by width:
  - 64-bit is near-universal on desktop, but on only about half of Android devices;
  - 16-bit is missing on about a fifth of D3D12 devices;
  - 8-bit has no D3D12 scalar path.
- **Arithmetic vs storage.** For 8- and 16-bit, should the feature cover arithmetic, storage, or both? Vulkan gates them separately, and uniform-buffer support is much lower than storage-buffer support.
- **Semantics:**
  - **Overflow, shifts and division.** Wrapping on overflow, shifts at or beyond the width, division by zero, and the minimum value divided by −1. The backends don't all define these, so translators have to enforce WGSL's rules. MSL, for example[^msl-spec]:
    - signed overflow "is undefined", while unsigned arithmetic wraps (page 115);
    - a shift uses only the low log2(N) bits of the count (page 115);
    - integer division by zero and `TYPE_MIN/-1` give "an unspecified value" (page 112).

    Translators already handle the same rules for `i32`, so this is the same kind of work.
  - conversions to and from `AbstractInt`, which is already 64-bit;
  - literal suffixes;
  - which built-ins accept the new types;
  - host-shareable layout, including whether 64-bit values may live in uniform buffers.
- **Built-ins.** MSL's `mulhi` (high half of a product) accepts every integer type, `ulong` included, but MSL has no add-with-carry function (Table 6.2, pages 202–204)[^msl-spec]. A 64-bit WGSL type would cover the carry case without needing one.
- **Relation to `atomic_vec2u_min_max`.** That extension models 64-bit values as `vec2<u32>`, and its proposal says WGSL has "no near term plans" for a 64-bit integer type[^atomic-proposal].
- **Emulated fallback.** Dawn's emulated packed dot product[^dawn-polyfill] shows the alternative: make a width available everywhere and emulate it where the hardware lacks it, at the cost of a hidden slow path.

## Gaps

- **Android versions.** How many of the devices in gpuinfo's lists run Android 12 or later, the cut-off Chrome uses for WebGPU. The lists don't record it.
- **Intel/AMD Macs.** A correctness test on one of these Macs. Apple's feature tables still have no Mac2 column, though the language spec and two implementations point to support from MSL 2.3.
- **Reach figures.**
  - gpuinfo counts submitted device models, not users, and shows no totals.
  - d3d12infodb is weighted by Steam users, who are not the web's audience.

[^dj2]: dj2, comment on gpuweb#273, 2026-09-28. <https://github.com/gpuweb/gpuweb/issues/273#issuecomment-5870268763>
[^vk10]: Vulkan Hardware Database, core 1.0 feature coverage. Set `platform` to `all`, `windows`, `linux`, `android`, `macos` or `ios`, and `age` to `recent` (last year) or `historic` (all time). <https://vulkan.gpuinfo.org/listfeaturescore10.php?platform=android&age=recent>
[^vk11]: Vulkan Hardware Database, core 1.1 feature coverage (same parameters). <https://vulkan.gpuinfo.org/listfeaturescore11.php?platform=all&age=recent>
[^vk12]: Vulkan Hardware Database, core 1.2 feature coverage (same parameters). <https://vulkan.gpuinfo.org/listfeaturescore12.php?platform=all&age=recent>
[^vk-android-yes]: Vulkan Hardware Database, Android devices with `shaderInt64`, last year, with the first known supporting driver. <https://vulkan.gpuinfo.org/listdevicescoverage.php?feature=shaderInt64&platform=android&age=recent>
[^vk-android-no]: Vulkan Hardware Database, Android devices without `shaderInt64`, last year. <https://vulkan.gpuinfo.org/listdevicescoverage.php?feature=shaderInt64&platform=android&option=not&age=recent>
[^d3d-int64]: D3d12infoDB "Can I Use", `Int64ShaderOps`, by architecture with Steam-survey share. <https://d3d12infodb.boolka.dev/CanIUse.html?q=D3D12_FEATURE_DATA_D3D12_OPTIONS1.Int64ShaderOps>
[^d3d-int16]: D3d12infoDB "Can I Use", `Native16BitShaderOpsSupported`. <https://d3d12infodb.boolka.dev/CanIUse.html?q=D3D12_FEATURE_DATA_D3D12_OPTIONS4.Native16BitShaderOpsSupported>
[^d3d-opt1]: Microsoft, `D3D12_FEATURE_DATA_D3D12_OPTIONS1` (`Int64ShaderOps`). <https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ns-d3d12-d3d12_feature_data_d3d12_options1>
[^d3d-opt4]: Microsoft, `D3D12_FEATURE_DATA_D3D12_OPTIONS4` (`Native16BitShaderOpsSupported`). <https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ns-d3d12-d3d12_feature_data_d3d12_options4>
[^hlsl-scalar]: Microsoft, HLSL scalar types: `int64_t`/`uint64_t` from Shader Model 6.0, 16-bit types from 6.2, no 8-bit integer type. <https://learn.microsoft.com/en-us/windows/win32/direct3dhlsl/dx-graphics-hlsl-scalar>
[^hlsl-sm64]: Microsoft, HLSL Shader Model 6.4 features (packed 8-bit dot products). <https://learn.microsoft.com/en-us/windows/win32/direct3dhlsl/hlsl-shader-model-6-4-features-for-direct3d-12>
[^mtl-tables]: Apple, Metal Feature Set Tables, dated October 23, 2026: "64-bit integer math" (Apple3), "64-bit atomics" (Apple9) and its footnote 7, page 4. <https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf>
[^5152-mac2]: Comment on gpuweb#5152, 2025. <https://github.com/gpuweb/gpuweb/issues/5152#issuecomment-2877464412>
[^mvk-int64]: MoltenVK `MVKDevice.mm` at `5189f8d`: `shaderInt64 = true` for `MTLGPUFamilyApple3` and `MTLGPUFamilyMac1`. <https://github.com/KhronosGroup/MoltenVK/blob/5189f8de86ec365860f63bf1da736815cfaea5cd/MoltenVK/MoltenVK/GPUObjects/MVKDevice.mm#L2838-L2865>
[^mvk-int16]: MoltenVK `MVKDevice.mm` at `5189f8d`: `shaderInt16 = true`. <https://github.com/KhronosGroup/MoltenVK/blob/5189f8de86ec365860f63bf1da736815cfaea5cd/MoltenVK/MoltenVK/GPUObjects/MVKDevice.mm#L2816>
[^mvk-int8]: MoltenVK `MVKDevice.mm` at `5189f8d`: 8- and 16-bit storage access and `shaderInt8` set true. <https://github.com/KhronosGroup/MoltenVK/blob/5189f8de86ec365860f63bf1da736815cfaea5cd/MoltenVK/MoltenVK/GPUObjects/MVKDevice.mm#L158-L184>
[^atomic-proposal]: gpuweb proposal "64 Bit atomics (storage buffers)" at `e868a14`: "The WGSL spec does not have a 64 bit integer type and there are no near term plans to do support it." <https://github.com/gpuweb/gpuweb/blob/e868a14cc11c83fed872cbae9fefbe1b0a13560a/proposals/atomic-64-min-max.md?plain=1#L10>
[^tint-ext]: Tint's `src/tint/lang/wgsl/wgsl.def` at `a5cd6a0`: the extension list <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/tint/lang/wgsl/wgsl.def#L74-L102>; the `i8`/`u8` types and their use as subgroup-matrix elements <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/tint/lang/wgsl/wgsl.def#L143-L144>, <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/tint/lang/wgsl/wgsl.def#L244>
[^tint-types]: Tint's core IR types (`u64.h`, `u16.h`, `u8.h`, `i8.h`; no `i64` or `i16`) at `a5cd6a0`. <https://github.com/google/dawn/tree/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/tint/lang/core/type>
[^tint-atomic]: Tint, `atomic_vec2u_to_from_u64.cc` at `a5cd6a0`. <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/tint/lang/wgsl/ir/atomic_vec2u_to_from_u64.cc>
[^dawn-fxc]: Dawn, `PhysicalDeviceD3D12.cpp` at `a5cd6a0`: features disabled without DXC. <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/dawn/native/d3d12/PhysicalDeviceD3D12.cpp#L479-L486>
[^dawn-dxc]: Dawn, `PhysicalDeviceD3D12.cpp` at `a5cd6a0`: when DXC is used. <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/dawn/native/d3d12/PhysicalDeviceD3D12.cpp#L667-L677>
[^dawn-polyfill]: Dawn, `PhysicalDeviceD3D12.cpp` at `a5cd6a0`: emulated packed 4×8 dot product and pack/unpack. <https://github.com/google/dawn/blob/a5cd6a0446dbe0e43e9a25251ce8ca5b02a771cf/src/dawn/native/d3d12/PhysicalDeviceD3D12.cpp#L787-L799>
[^naga-ext]: naga's WGSL enable extensions at `f872ef5`. <https://github.com/gfx-rs/wgpu/blob/f872ef51a4c01cdb0a2de7e9240d917ee9d5d2cb/naga/src/front/wgsl/parse/directive/enable_extension.rs#L154-L171>
[^wgpu-features]: wgpu `Features::SHADER_I16` and `SHADER_INT64`, with their documented backend support, at `f872ef5`. <https://github.com/gfx-rs/wgpu/blob/f872ef51a4c01cdb0a2de7e9240d917ee9d5d2cb/wgpu-types/src/features.rs#L813-L879>
[^wgpu-11155]: gfx-rs/wgpu#11155, "[naga] Implement wgpu_int64 enable extension", merged 2026-12-08. <https://github.com/gfx-rs/wgpu/pull/11155>
[^webkit-types]: WebKit, `Source/WebGPU/WGSL/Types.h` at `735aa55`. <https://github.com/WebKit/WebKit/blob/735aa5586341f7d2f62827553110bb0b0c6ac3fe/Source/WebGPU/WGSL/Types.h#L66-L72>
[^bench]: wgsl-carry-bench README, Results and "What it does not show", at `d9626cd`. <https://github.com/joe-meyer/wgsl-carry-bench/blob/d9626cd97d5454c90c3d98e38203a4432fbb555d/README.md#results>
[^nvidia]: NVIDIA developer forum report: `OpIAddCarry`/`OpUMulExtended` compile to about 2× the instructions of equivalent 64-bit integer code. <https://forums.developer.nvidia.com/t/vulkan-compute-opiaddcarry-opumulextended-compile-to-2x-the-instructions-of-equivalent-64-bit-integer-code-rtx-4070-laptop-615-71-09/390456>
[^1565]: gpuweb#1565, "wgsl: support extended integer arithmetic for add, subtract, multiply". <https://github.com/gpuweb/gpuweb/issues/1565>
[^273-halide]: Comment on gpuweb#273 (Halide's WebGPU backend), 2025-05-24. <https://github.com/gpuweb/gpuweb/issues/273#issuecomment-2906953692>
[^273-blake]: Comment on gpuweb#273 (BLAKE2b, 20–30% slower than OpenCL), 2025-06-08. <https://github.com/gpuweb/gpuweb/issues/273#issuecomment-2954196183>
[^chrome-blocklist]: Chromium, `gpu/config/webgpu_blocklist_impl.cc` at `c8171a6`: Android rules by GPU vendor and Android version. <https://github.com/chromium/chromium/blob/c8171a61eabcf664c157cb8e5801381f77f5a7ac/gpu/config/webgpu_blocklist_impl.cc#L107-L175>
[^mvk-1217]: KhronosGroup/MoltenVK#1217, "Advertise support for shaderInt64 feature", merged 2021-01-26. Its commit "Support shaderInt64 feature only on minimum MSL 2.3 and higher GPUs" enables it on macOS when the MSL version is at least 2.3, with no GPU-family check. <https://github.com/KhronosGroup/MoltenVK/pull/1217>, <https://github.com/KhronosGroup/MoltenVK/commit/2fc9fcb079>
[^vk-mac-yes]: Vulkan Hardware Database, macOS devices with `shaderInt64`, all time, with the first known supporting driver (MoltenVK version). <https://vulkan.gpuinfo.org/listdevicescoverage.php?feature=shaderInt64&platform=macos&age=historic>
[^vk-mac-no]: Vulkan Hardware Database, macOS devices without `shaderInt64`, all time. <https://vulkan.gpuinfo.org/listdevicescoverage.php?feature=shaderInt64&platform=macos&option=not&age=historic>
[^ff-dxc]: Firefox, `gfx/wgpu_bindings/src/server.rs` at `4a6d5e6`: `Dx12Compiler::DynamicDxc` with `dxcompiler.dll`. <https://github.com/mozilla-firefox/firefox/blob/4a6d5e67e2d8dc7efb009e2213ef8391d84ff784/gfx/wgpu_bindings/src/server.rs#L350-L352>
[^ff-nodxc]: Firefox, `gfx/thebes/gfxPlatform.cpp` at `4a6d5e6`: "DirectX Shader Compiler (DXC) unavailable in this build" disables WebGPU. <https://github.com/mozilla-firefox/firefox/blob/4a6d5e67e2d8dc7efb009e2213ef8391d84ff784/gfx/thebes/gfxPlatform.cpp#L3167-L3171>
[^msl-spec]: Apple, Metal Shading Language Specification, version 4.1, dated 2026-06-04. Page numbers are the document's own: Table 2.1 (pages 25–26), buffer types (page 86), arithmetic operators (page 112), shift operators and integer overflow (page 115), integer functions, Table 6.2 (pages 202–204). <https://developer.apple.com/metal/Metal-Shading-Language-Specification.pdf>
