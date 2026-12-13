# Evidence for WGSL integer widths other than 32 bits (gpuweb#273)

[gpuweb#273](https://github.com/gpuweb/gpuweb/issues/273) asks for 8-, 16- and 64-bit integers in WGSL. On 2026-09-28, dj2 laid out what has to happen first ([comment](https://github.com/gpuweb/gpuweb/issues/273#issuecomment-5870268763)): an investigation of which backends support which widths, whether that needs extensions, and how far those extensions reach. After that come a proposal, conformance tests, an implementation, and a committee decision.

This repository holds that investigation and the data behind it.

**Start with [`gpuweb-273-investigation.md`](gpuweb-273-investigation.md).** It covers Vulkan, D3D12 and Metal, the three browser engines' WGSL compilers, and one measurement of what 64-bit integers are worth. Every claim links to a public source, with code linked at the commit that was read.

## Status

| Step | Status |
|---|---|
| Which backends support which widths, and through which extensions | Done for Vulkan, D3D12 and Metal (including the Metal Shading Language spec), as of 2026-12-13. |
| Reach of those extensions | Done from public device databases. Open: Android OS versions per device, and a correctness test on an Intel or AMD Mac. |
| What 64-bit integers are worth | Measured on three GPUs (NVIDIA, two AMD) and, for the WebGPU-valid path, in one browser. |
| Proposal, conformance tests, implementation | Not started. Native wgpu already has `enable wgpu_int64;` ([gfx-rs/wgpu#11155](https://github.com/gfx-rs/wgpu/pull/11155)). |

## Contents

- [`gpuweb-273-investigation.md`](gpuweb-273-investigation.md): the write-up.
- [`reach/`](reach/): support and reach data.
  - [`platform-reach.md`](reach/platform-reach.md): the first pass (2026-11-28), with Steam-weighted D3D12 figures and Metal GPU families.
  - [`2026-12-13/`](reach/2026-12-13/): Vulkan coverage for the last year and all time ([`fetch_gpuinfo.py`](reach/2026-12-13/fetch_gpuinfo.py) regenerates it), Android's per-device 64-bit lists, and the flags on our own GPUs.
- [`benchmarks/`](benchmarks/): what 64-bit integers are worth for big-integer arithmetic.
  - [`wgsl-carry-bench/`](benchmarks/wgsl-carry-bench/): a copy of the benchmark, which is maintained at [joe-meyer/wgsl-carry-bench](https://github.com/joe-meyer/wgsl-carry-bench).
  - [`raw/`](benchmarks/raw/): unedited output per device.
  - [`browser/`](benchmarks/browser/): the WebGPU page and its results in Chromium.
  - [`bigmont-carry-emulation.diff`](benchmarks/bigmont-carry-emulation.diff): an earlier version of the benchmark with a conformance test of the `u32` emulation against exact arithmetic.
- [`carry-chains/`](carry-chains/): what NVIDIA's and AMD's compilers make of `u64` multiply-add versus carry and extended-multiply instructions, with the machine code.
- [`nvidia-report/`](nvidia-report/): a standalone Vulkan reproducer for NVIDIA's slow `OpIAddCarry` / `OpUMulExtended`, as [reported on NVIDIA's forum](https://forums.developer.nvidia.com/t/vulkan-compute-opiaddcarry-opumulextended-compile-to-2x-the-instructions-of-equivalent-64-bit-integer-code-rtx-4070-laptop-615-71-09/390456).

## Caveats

- **Reach** figures come from community databases (vulkan.gpuinfo.org, and d3d12infodb.boolka.dev weighted by the Steam Hardware Survey). They count device reports, not users, and the live pages drift. The dated files here record what was read and when.
- **Benchmarks** cover three GPUs from two vendors and one workload, big-integer arithmetic. Nothing here measures the 8- and 16-bit use cases (memory footprint, ML, media).
- **Intel and AMD Macs:** the Metal spec and two implementations point to 64-bit support from MSL 2.3 on, but nobody here has run a correctness test on one.

## License

[CC0 1.0](LICENSE): public domain, to the extent the law allows. Use any of it for anything, without asking or crediting.

Two exceptions. Quotations from other people's work (specifications, issue comments, source code) stay with their authors; every one is linked to its source. The copy of the benchmark in `benchmarks/wgsl-carry-bench/` keeps the MIT licence of [its own repository](https://github.com/joe-meyer/wgsl-carry-bench).
