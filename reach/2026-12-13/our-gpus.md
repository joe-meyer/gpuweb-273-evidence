# Integer-width Vulkan flags on our own GPUs, read 2026-12-13 with vulkaninfo

| GPU | Driver | shaderInt8 | shaderInt16 | shaderInt64 | storageBuffer8BitAccess | storageBuffer16BitAccess | shaderBufferInt64Atomics | shaderSharedInt64Atomics |
|---|---|---|---|---|---|---|---|---|
| NVIDIA GeForce RTX 4070 Laptop (Ubuntu 26.04) | 615.71.09 | true | true | true | true | true | true | true |
| llvmpipe, Mesa 26.0.8 / LLVM 21.1.8 (Ubuntu 26.04) | Mesa 26.0.8 | true | true | true | true | true | true | true |
| AMD Radeon RX 6700 XT (Windows 11) | 26.10.1 (AMD proprietary) | true | true | true | true | true | true | true |

Not read: the Radeon 780M on the same laptop (RADV could not open the render node from the SSH
login), and the Intel iGPU laptop (SSH unreachable). These only confirm the database rows on real
drivers; five machines say nothing about reach.
