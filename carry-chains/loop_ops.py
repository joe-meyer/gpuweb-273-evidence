"""Count opcodes between two addresses of a cleaned SASS listing ("ADDR OPCODE ..." per line).

usage: python3 loop_ops.py LISTING LO_HEX HI_HEX
"""
import sys
from collections import Counter

path, lo, hi = sys.argv[1], int(sys.argv[2], 16), int(sys.argv[3], 16)
ops = []
for line in open(path):
    parts = line.split()
    if len(parts) < 2:
        continue
    try:
        addr = int(parts[0], 16)
    except ValueError:
        continue
    if lo <= addr <= hi:
        op = parts[2] if parts[1].startswith("@") and len(parts) > 2 else parts[1]
        ops.append(op.rstrip(";"))
c = Counter(ops)
keys = ["IMAD.WIDE.U32", "IMAD.HI.U32", "IMAD", "IMAD.X", "IMAD.MOV.U32", "IADD3", "IADD3.X", "MOV"]
print(f"loop 0x{lo:x}..0x{hi:x}: {len(ops)} instructions; " + ", ".join(f"{k} {c[k]}" for k in keys))
