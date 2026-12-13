"""Look for raw Ada (SM89) machine code in decompressed NVIDIA cache frames.

Learns the 16-byte EXIT encoding from a CUDA cubin's SASS (cuobjdump -sass prints each instruction's
two 64-bit words), then searches every frame for it. Code is 16-byte aligned, so the alignment of the
hits gives the code's start offset modulo 16. For each frame it then disassembles from the first
aligned offset that nvdisasm accepts and reports how many instructions decode.

usage: python3 find_sass.py CUDA.sass FRAMEDIR NVDISASM
"""
import glob
import os
import re
import struct
import subprocess
import sys

sass_txt, frame_dir, nvdisasm = sys.argv[1:4]
lines = open(sass_txt).read().splitlines()
exit_words = None
for k, line in enumerate(lines):
    if re.search(r"\bEXIT\b", line) and "/*" in line:
        w1 = re.findall(r"/\* (0x[0-9a-f]{16}) \*/", line)
        w2 = re.findall(r"/\* (0x[0-9a-f]{16}) \*/", lines[k + 1]) if k + 1 < len(lines) else []
        if w1 and w2:
            exit_words = (int(w1[0], 16), int(w2[0], 16))
            break
if not exit_words:
    sys.exit("no EXIT encoding found in the CUDA SASS")
exit_bytes = struct.pack("<QQ", *exit_words)
print(f"EXIT encoding: {exit_bytes.hex()}")
op_lo = exit_bytes[:2]  # low 12 bits hold the opcode; compare the first two bytes loosely

for path in sorted(glob.glob(os.path.join(frame_dir, "frame*.raw"))):
    d = open(path, "rb").read()
    hits = [m.start() for m in re.finditer(re.escape(exit_bytes), d)]
    loose = [m.start() for m in re.finditer(re.escape(op_lo), d) if m.start() % 16 == (hits[0] % 16 if hits else m.start() % 16)]
    print(f"{os.path.basename(path)}: {len(d)} bytes, exact EXIT at {hits[:6]}, aligned opcode-only matches {len(loose)}")
    if not hits:
        continue
    align = hits[0] % 16
    # find the earliest aligned start from which nvdisasm decodes cleanly up to the first EXIT
    best = None
    for start in range(align, hits[0] + 1, 16):
        blob = d[start : hits[-1] + 16]
        tmp = path + f".{start}.bin"
        open(tmp, "wb").write(blob)
        r = subprocess.run([nvdisasm, "-b", "SM89", tmp], capture_output=True, text=True)
        os.remove(tmp)
        if r.returncode == 0 and r.stdout.count("\n") > 10:
            best = (start, r.stdout)
            break
    if best:
        start, text = best
        out = path.replace(".raw", f".sm89.sass")
        open(out, "w").write(text)
        ops = re.findall(r"^\s+/\*[0-9a-f]+\*/\s+(@!?U?P\w+\s+)?([A-Z0-9_]+(\.[A-Z0-9_.]+)?)", text, re.M)
        print(f"  decodes from offset {start}: {len(ops)} instructions -> {os.path.basename(out)}")
