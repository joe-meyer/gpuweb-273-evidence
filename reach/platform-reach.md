# Backend support for 8, 16 and 64-bit shader integers (collected 2026-11-28)

dj2's first ask in gpuweb#273 ([comment](https://github.com/gpuweb/gpuweb/issues/273#issuecomment-5870268763)):
"what backend platforms support which widths. If they require extensions, and if so, what the reach is
of those extensions." Everything below was read from the named page on 2026-11-28. Nothing is
estimated. Gaps are listed at the end.

## Vulkan (vulkan.gpuinfo.org, share of reported devices with the feature)

The pages show no date and no device counts, so the sample size behind each figure is unknown.
"all" is the page without a `?platform=` parameter.

| Feature (core version) | all | Windows | Linux | Android | macOS | iOS |
|---|---|---|---|---|---|---|
| `shaderInt64` (1.0) | 68.24% | 96.2% | 94.52% | **51.7%** | 98.67% | 100% |
| `shaderInt16` (1.0) | 96.8% | 89.73% | 95.43% | 99.66% | 100% | 100% |
| `storageBuffer16BitAccess` (1.1) | 96.97% | 97.33% | 96.74% | 96.88% | 100% | 100% |
| `uniformAndStorageBuffer16BitAccess` (1.1) | 76.26% | 95.06% | 93.47% | 59.15% | 100% | 100% |
| `shaderInt8` (1.2) | 98.92% | 98.77% | 96.74% | 99.89% | 100% | 100% |
| `storageBuffer8BitAccess` (1.2) | 96% | 96.91% | 95.8% | 95.65% | 100% | 100% |
| `shaderBufferInt64Atomics` (1.2) | 73.4% | 87.24% | 89.28% | 67.63% | 22.67% | 0% |

Sources: `https://vulkan.gpuinfo.org/listfeaturescore10.php`, `listfeaturescore11.php` and
`listfeaturescore12.php`, each with and without `?platform=windows|linux|android|macos|ios`.
macOS and iOS here means Vulkan through a portability layer (MoltenVK), not Metal itself.

## Direct3D 12 (d3d12infodb.boolka.dev, weighted by the Steam Hardware Survey among DX12 systems)

| Capability | supported | not supported | unknown |
|---|---|---|---|
| `D3D12_OPTIONS1.Int64ShaderOps` | 88.17% | NVIDIA Fermi, Intel Gen7.5, Qualcomm 8cx 3 (about 0.2% together) | 11.62% |
| `D3D12_OPTIONS4.Native16BitShaderOpsSupported` | 79.81% | AMD GCN1 to GCN4, NVIDIA Fermi to Pascal, Intel Gen7.5 and Gen9, Qualcomm 8cx 3 | 11.62% |

Supported architectures for `Int64ShaderOps` include WARP, AMD GCN1 through RDNA4, NVIDIA Kepler through
Blackwell, Intel Gen9 through Xe3-LPG, Qualcomm X1 and X2, and Moore Threads S80.

Sources: `https://d3d12infodb.boolka.dev/CanIUse.html?q=D3D12_FEATURE_DATA_D3D12_OPTIONS1.Int64ShaderOps`
and `...?q=D3D12_FEATURE_DATA_D3D12_OPTIONS4.Native16BitShaderOpsSupported`. The site itself warns that
the Steam-weighted share "may be generally inaccurate" and that some features need a recent Agility SDK.

HLSL needs Shader Model 6.0 and DXC for `int64_t` (wgpu's `SHADER_INT64` is "DX12 (DXC only)"; see
[wgpu-types/src/features.rs](https://github.com/gfx-rs/wgpu/blob/f872ef51a4c01cdb0a2de7e9240d917ee9d5d2cb/wgpu-types/src/features.rs#L813-L879)). FXC (SM 5.1) has none.

## Metal (Apple, "Metal Feature Set Tables", dated October 23, 2026)

- Row "64-bit integer math": Metal 3 & 4, **Apple3** and later. Per the same document's GPU table,
  Apple3 is the A9 and A10. So every Apple GPU from the A9 on supports it, including every M-series chip
  (M1 is Apple7, M6 is Apple11).
- Footnote 7: Apple8 and later support 64-bit atomic min and max on `ulong`.
- This edition lists only Apple-family GPUs. It has no Mac2 (Intel and AMD Mac) column, so the Mac2
  statement in [gpuweb#5152](https://github.com/gpuweb/gpuweb/issues/5152) (May 2025, "64-bit integer
  math is not supported by Mac2 Metal feature sets") cannot be checked against it.
- Not found in the text extraction: rows for 16-bit or 8-bit integer types.

Source: `https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf`, text extracted locally with
pdftotext. Apple's PDF is not copied into this folder.

## Gaps (not collected)

- Mac2 (Intel and AMD Macs) 64-bit integer support from a primary Apple source.
- Metal rows for `short`/`ushort` and `char` types.
- Device counts behind the gpuinfo percentages.
- OpenGL ES / compatibility-mode backends.
- Whether the browsers' own backends can use these: Dawn and Tint on D3D12 (FXC or DXC), and
  Firefox and Safari. This decides reach in practice, and was not looked up.
