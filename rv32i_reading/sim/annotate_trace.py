#!/usr/bin/env python3
"""Annotate tb_rv32i +TRACE=1 output on stdin using an objdump -d file."""

from __future__ import annotations

import re
import sys
from pathlib import Path

D_PC_RE = re.compile(r"D:([0-9a-fA-F]{8})")
OBJDUMP_RE = re.compile(r"^\s*([0-9a-fA-F]+):\s+[0-9a-fA-F]+\s+(.+)$")


def load_disasm(path: Path) -> dict[str, str]:
    disasm: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        m = OBJDUMP_RE.match(line)
        if m:
            disasm[f"{int(m.group(1), 16):08x}"] = " ".join(m.group(2).split())
    return disasm


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("Usage: annotate_trace.py <disasm_file>")
    disasm = load_disasm(Path(sys.argv[1]))

    print("# fwd=A,B (0:reg 1:W 2:M) | D:[disasm] | M:LD/ST | W:WB")
    passed = False
    for line in sys.stdin:
        line = line.rstrip("\n")
        if line.startswith("cyc="):
            m = D_PC_RE.search(line)
            if m:
                pcd = m.group(1).lower()
                asm = "nop (bubble)" if pcd == "00000000" else disasm.get(pcd, "(no disasm)")
                line = f"{line[:m.end()]} [{asm:<20}]{line[m.end():]}"
        if line.startswith("SIM PASS"):
            passed = True
        print(line)
    sys.exit(0 if passed else 1)


if __name__ == "__main__":
    main()
