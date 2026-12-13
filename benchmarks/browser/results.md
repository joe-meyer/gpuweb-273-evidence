# WGSL u32 emulation in a browser (one run, 2026-11-27)

The `webgpu-u32-page.html` page in this folder ran the `u32` kernels that the earlier WGSL-only benchmark
generated. That benchmark is `../bigmont-carry-emulation.diff`, run with `carry_bench --dump-wgsl`.
Those kernels are the same as `wgsl-carry-bench`'s `wgsl u32` arm except for the output buffer's name.
To run the page, serve it next to a `k/` folder that holds the dumped `.wgsl` files.

Browser: Chromium 156.0.8078.100 (a desktop app's built-in browser pane), Windows 11. Adapter reported as
vendor `amd`, architecture `rdna-2` (RX 6700 XT). `adapter.features` has no 64-bit integer feature.

| kernel | result |
|---|---|
| multiply 256 bit | passed BigInt check, 224.62 G mac/s |
| multiply 512 bit | passed, 221.64 G mac/s |
| multiply 1024 bit | passed, 219.12 G mac/s |
| Montgomery 256 bit | passed, 217.83 G mac/s |
| Montgomery 512 bit | passed, 210.53 G mac/s |
| Montgomery 1024 bit | **device lost** on both attempts ("A valid external Instance reference no longer exists", reason unknown). Not investigated. |

On the same card, native Vulkan runs the same `u32` kernels at 230, 220, 212, 226 and 215 G mac/s
(`../raw/rx6700xt-windows-vulkan.txt`), so the browser is within about 4%. The browser pane was hidden
during part of the run. That can affect timing; the figures agree with native, but this is one run.
