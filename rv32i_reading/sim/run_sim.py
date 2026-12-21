#!/usr/bin/env python3
"""Run Vtb_rv32i on an (ELF, memfile) pair and annotate --trace with objdump."""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

SIM_DIR = Path(__file__).resolve().parent
BUILD_DIR = SIM_DIR / "build"
BINARY = BUILD_DIR / "obj_dir/Vtb_rv32i"

D_PC_RE = re.compile(r"D:([0-9a-fA-F]{8})")
OBJDUMP_RE = re.compile(r"^\s*([0-9a-fA-F]+):\s+[0-9a-fA-F]+\s+(.+)$")


def read_elf_info(elf: Path, need_disasm: bool) -> tuple[str, dict[str, str]]:
    tohost, disasm = "0", {}
    nm = subprocess.run(["riscv64-unknown-elf-nm", str(elf)], capture_output=True, text=True, check=True)
    for line in nm.stdout.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[2] == "tohost":
            tohost = parts[0]
    if need_disasm:
        od = subprocess.run(["riscv64-unknown-elf-objdump", "-d", str(elf)], capture_output=True, text=True, check=True)
        for line in od.stdout.splitlines():
            m = OBJDUMP_RE.match(line)
            if m:
                disasm[f"{int(m.group(1), 16):08x}"] = " ".join(m.group(2).split())
    return tohost, disasm


def main() -> None:
    parser = argparse.ArgumentParser(description="Run Vtb_rv32i on a compiled ELF and memfile")
    parser.add_argument("elf", help="ELF binary (used for tohost symbol and objdump disassembly)")
    parser.add_argument("memfile", help="Hex memory image loaded via $readmemh")
    parser.add_argument("--trace", action="store_true", help="Print event-driven pipeline trace")
    parser.add_argument("--vcd", action="store_true", help="Dump VCD waveform to build/<name>.vcd")
    parser.add_argument("--max-cycles", type=int, default=100000, help="Cycle limit (default: 100000)")
    args = parser.parse_args()

    elf = Path(args.elf).resolve()
    memfile = Path(args.memfile).resolve()
    if not elf.is_file():
        sys.exit(f"Error: ELF not found: {args.elf}")
    if not memfile.is_file():
        sys.exit(f"Error: memfile not found: {args.memfile}")
    if not BINARY.is_file():
        sys.exit(f"Error: simulator binary not found: {BINARY}\nBuild it first with: make -C rv32i_reading/sim")

    tohost, disasm = read_elf_info(elf, args.trace)

    vcd_path = BUILD_DIR / f"{elf.stem}.vcd" if args.vcd else None

    cmd = [str(BINARY), f"+MEMFILE={memfile}", f"+TOHOST={tohost}", f"+MAXCYCLES={args.max_cycles}"]
    if args.trace:
        cmd.append("+TRACE=1")
        print("# fwd=A,B (0:reg 1:W 2:M) | D:[disasm] | M:LD/ST | W:WB")
    if vcd_path:
        vcd_path.parent.mkdir(parents=True, exist_ok=True)
        cmd.append(f"+VCD={vcd_path}")

    res = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
    passed = False
    for line in (res.stdout + res.stderr).splitlines():
        if "Too few data entries" in line:
            continue
        if args.trace and line.startswith("cyc="):
            m = D_PC_RE.search(line)
            if m:
                pcd = m.group(1).lower()
                asm = "nop (bubble)" if pcd == "00000000" else disasm.get(pcd, "(no disasm)")
                line = f"{line[:m.end()]} [{asm:<20}]{line[m.end():]}"
        if line.startswith("SIM PASS"):
            passed = True
        print(line)

    if vcd_path and vcd_path.is_file():
        print(f"VCD: {vcd_path} ({vcd_path.stat().st_size / 1024:.1f} KiB)  ->  gtkwave {vcd_path}")
    sys.exit(0 if res.returncode == 0 and passed else 1)


if __name__ == "__main__":
    main()
