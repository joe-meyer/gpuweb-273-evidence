# Carry chains vs `u64` multiply-add (bigmont-wgpu issue #3), 2026-11-28

Issue #3 asks what the GPU compilers make of the 32-bit scheme's `u64` multiply-add, given that the
CUDA reference (CGBN) uses hardware carry chains. Everything here uses one per-thread schoolbook
multiply (`n` 32-bit limbs per thread, each repetition fed back into the left operand, every kernel
checked against exact arithmetic before it is timed).

**Correction.** A first version of this note claimed CUDA ran the same `u64` code 1.9x faster than
Vulkan and that `u64` beat carry chains by 1.7x. Both were wrong. The benchmark fed only the low half
of each product back, and CUDA's compiler then skipped the products that only reach the high half (36
of 64 for 8 limbs inside the loop). NVIDIA's Vulkan compiler never did, which is why the Vulkan
numbers barely move with the fix. All kernels below feed both halves back (`a[i] ^= t[i] ^ t[i+N]`);
the old outputs are kept in `superseded/`.

## Results (RTX 4070 Laptop, NVIDIA 580.178.04, Linux; G mac/s; `rtx4070-results-driver-580.178.04.txt`)

| kernel | 256-bit | 512-bit | 1024-bit |
|---|---|---|---|
| CUDA `u64` (`(uint64_t)a * b + t + c`, CUDA 13.0, `-O3 -arch=sm_89`) | 1491 | 1694 | 1625 |
| CUDA PTX carry chain (`mad.lo.cc` / `madc.hi.cc`, CGBN-style) | 1586 | 1629 | 1556 |
| Vulkan `u64`, naga (wgpu's normal path) | 1415 | 1516 | 1527 |
| Vulkan `u64`, naga CLI SPIR-V through passthrough | 1419 | 1470 | 1520 |
| Vulkan `u64`, glslang SPIR-V through passthrough | 1419 | 1486 | (225)* |
| Vulkan SPIR-V `OpUMulExtended` + `OpIAddCarry` (hand-written, and glslang's `umulExtended`/`uaddCarry`) | 757–764 | 749–751 | 642 (hand-written) |
| Vulkan `u32` emulation (what WebGPU allows) | 466 | 449 | 204 |

\* The GLSL kernel's indexed arrays are not kept in registers at 1024 bits. That is an artifact of how
the GLSL is written, not of the compiler.

An earlier back-to-back run with `nvidia-smi` sampling showed the same SM clock for CUDA and Vulkan
(median 2445 MHz) and the same power (about 110 W).

## What NVIDIA's compilers emit

CUDA: `cuobjdump -sass` (`cuda-sm89.sass`). Vulkan: NVIDIA's on-disk shader cache. Point it at an
empty folder (`__GL_SHADER_DISK_CACHE_PATH`), run the kernels, and the `.bin` it writes is a `CDVN`
header followed by zstd frames. Decompressed, some frames hold raw SM89 machine code, which
`nvdisasm -b SM89` disassembles (`nvcache_extract.py`, `find_sass.py`; outputs in
`nvidia-vulkan-sass/`). The kernels start with the expected prologue (block index times 64 plus lane,
compared with `params.x`, `EXIT`), so the dumps are ours.

Repeat-loop bodies, 8 limbs, 64 limb products per pass (`loop_ops.py`):

| | instructions | wide multiplies | other multiplies | carry handling |
|---|---|---|---|---|
| CUDA `u64` | 262 | 64 `IMAD.WIDE.U32` | – | 114 `IADD3`, 43 `IMAD.X`, 6 `IADD3.X` |
| Vulkan `u64` | 263 | 64 `IMAD.WIDE.U32` | – | 49 `IADD3`, 33 `IMAD.X`, 16 `IADD3.X`; 80 moves |
| CUDA PTX carry chain | 283 | – | 64 `IMAD` + 64 `IMAD.HI.U32` | 114 `IADD3.X` (carry flag) |
| Vulkan `OpUMulExtended` + `OpIAddCarry` | 528 | 63 `IMAD.WIDE.U32` | 64 `IMAD.HI.U32` | 112 `ISETP` compares, 97 predicated `IMAD.MOV`, 107 `IADD3`, no `IADD3.X` |

(The Vulkan dumps come from a run with the old low-half feedback. NVIDIA's Vulkan compiler computed all
64 products per pass anyway, as the counts show.)

### Driver 615.71.09 (retest, same laptop)

Same kernels after upgrading to Ubuntu's `nvidia-driver-615-open` 615.71.09
(`rtx4070-results-driver-615.71.09.txt`, `nvidia-vulkan-sass/driver-615.71.09/`). G mac/s:

| Vulkan kernel | 256-bit | 512-bit | 1024-bit |
|---|---|---|---|
| `u64` (naga) | 1463 | 1534 | 1535 |
| `OpUMulExtended` + `OpIAddCarry` | 788 | 773 | 697 |

The carry-instruction kernel's loop is still 528 instructions, with 63 `IMAD.WIDE.U32` plus 64
`IMAD.HI.U32`, 112 `ISETP` compares, 76 predicated `IMAD.MOV` and no `IADD3.X`. The `u64` loop is 269
instructions with 64 `IMAD.WIDE.U32`. The lowering is unchanged. CUDA's numbers are unchanged too, as
expected, since CUDA code is compiled ahead of time.

## What this says for NVIDIA (Ada, sm_89)

- **For `u64`, wgpu already gets CUDA-quality code.** naga's SPIR-V and glslang's give the same speed,
  and NVIDIA's Vulkan compiler emits the same 64 fused wide multiplies (`IMAD.WIDE.U32`) as CUDA, in a
  loop of the same length. Vulkan is 5% to 12% slower, plausibly from its extra register moves, which
  run on the same unit as the multiplies.
- **Carry chains are not the missing piece.** In CUDA, CGBN-style carry chains and plain `u64` are
  within 6% of each other. The chain needs two multiplies per product (low and high) where `u64` uses
  one wide multiply.
- **SPIR-V's own carry instructions are the real 2x problem.** NVIDIA's Vulkan compiler turns
  `OpIAddCarry` into a compare and a conditional move instead of the hardware carry flag, and
  `OpUMulExtended` into a wide multiply plus a separate high multiply. That kernel's loop is twice
  as long as the `u64` one, and it runs at about half the speed. This is what a report to NVIDIA would
  cite. It matters for any future WGSL carry or extended-multiply built-in, since those would lower to
  these SPIR-V instructions.
- **For bigmont, the gap to CGBN (issue #1) is not in the carry primitive** on this GPU. It has to be in
  what differs between the engine and CGBN beyond the per-product arithmetic: the cooperative layout,
  the reduction and carry resolution across lanes, and engine overhead (#4). Not measured here.

## AMD (Radeon 780M, RADV, Mesa 26.0.8)

`RADV_DEBUG=shaders` on `wgsl-carry-bench --limbs 8` (`radeon780m-radv-isa-*.txt`, old feedback; all
products are computed, 2 multiplies each). Whole compiled kernel:

| kernel | multiply: instructions | per product | Montgomery: instructions | per product |
|---|---|---|---|---|
| `wgsl u32` emulation | 1474 | 23.0 | 2886 | 22.5 |
| `wgsl u64` | 558 | 8.7 | 1072 | 8.4 |
| SPIR-V `OpUMulExtended` + `OpIAddCarry` | 680 | 10.6 | 1360 | 10.6 |

The `u64` form already uses the carry chain (`v_add_co_u32` then `v_add_co_ci_u32`), but every product
is a separate `v_mul_lo_u32` and `v_mul_hi_u32`; RADV does not use RDNA's 64-bit multiply-add
(`v_mad_u64_u32`) for this pattern. That matches issue #3's observation on another AMD driver.

## Files

- `carry.cu`: the CUDA comparison. `mul.comp`: the same kernel in GLSL (`-DN`, `-DMULEXT`).
- `spirv/`: the SPIR-V variants (glslang, naga CLI) run through wgpu's passthrough.
- `wgsl-carry-bench-changes.diff`: what was added to the published benchmark for these runs (SPIR-V
  files from `BENCH_SPV_DIR`, `--dump-wgsl`, and the both-halves feedback for `multiply`).
- `cuda-sm89.sass`, `nvidia-vulkan-sass/driver-*/`, `radeon780m-radv-isa-*.txt`: machine code.
- `nvcache_extract.py`, `disasm_frames.py`, `find_sass.py`, `loop_ops.py`: the extraction and counting scripts.
- `superseded/`: the CUDA outputs from before the feedback fix.

## Not done

- The engine's real cooperative kernels (`limb32.rs`); everything here is one number per thread.
- Other NVIDIA generations (for example the Quadro P4000, Pascal, on the Proxmox host) and other AMD
  drivers (the Windows RX 6700 XT).
- The published `wgsl-carry-bench` still uses the low-half feedback for `multiply`. On the RTX 4070 its
  Vulkan numbers move by at most 4% with the fix (`wgsl u32` 486 to 466 G mac/s at 256 bits, `u64` 1393
  to 1415), and the dumps show NVIDIA's and AMD's Vulkan compilers computing every product for `u64`.
  The feedback should still be fixed there so no compiler can skip work, and the other GPUs re-run.
- A report to NVIDIA about `OpIAddCarry` / `OpUMulExtended` (still reproduces on 615.71.09).
