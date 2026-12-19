#!/usr/bin/env python3
"""Build and run the standalone Verilator simulator for rv32i_reading/src/."""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from itertools import zip_longest
from pathlib import Path

SIM_DIR = Path(__file__).resolve().parent
REPO_ROOT = SIM_DIR.parent.parent
BUILD_DIR = SIM_DIR / "build"
BINARY = BUILD_DIR / "obj_dir/Vtb_rv32i"
DEFAULT_PROG = SIM_DIR / "demo.S"

# cvw.sv defines package cvw; mux.sv holds mux2/mux3. Other primitives resolve via -y.
GENERIC_EXPLICIT = [REPO_ROOT / "src/cvw.sv", REPO_ROOT / "src/generic/mux.sv"]
GENERIC_LIB_DIRS = ["src/generic", "src/generic/flop", "src/generic/mem"]

D_PC_RE = re.compile(r"D:([0-9a-fA-F]{8})")
OBJDUMP_RE = re.compile(r"^\s*([0-9a-fA-F]+):\s+[0-9a-fA-F]+\s+(.+)$")


def compile_sim(force: bool) -> None:
    rtl = sorted((SIM_DIR.parent / "src").rglob("*.sv"))
    deps = rtl + [SIM_DIR / "tb_rv32i.sv", SIM_DIR / "wrapper_sim.c"]
    if not force and BINARY.is_file() and all(f.stat().st_mtime <= BINARY.stat().st_mtime for f in deps):
        return

    BINARY.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        "verilator", "--binary", "--assert", "--no-trace-top",
        "--trace", "--trace-max-array", "32",
        "-j", str(os.cpu_count() or 1),
        "--prefix", "Vtb_rv32i", "--top-module", "tb_rv32i",
        "-Wno-UNUSEDSIGNAL", "-Wno-VARHIDDEN", "-Wno-GENUNNAMED", "-Wno-PINCONNECTEMPTY",
        "--Mdir", str(BINARY.parent), "-o", "Vtb_rv32i",
        *[arg for d in GENERIC_LIB_DIRS for arg in ("-y", str(REPO_ROOT / d))],
        *[str(p) for p in GENERIC_EXPLICIT],
        str(SIM_DIR / "tb_rv32i.sv"), str(SIM_DIR / "wrapper_sim.c"),
        *[str(p) for p in rtl],
    ]
    print("Compiling standalone RV32I simulator...")
    subprocess.run(cmd, cwd=REPO_ROOT, check=True)


def elf_to_memfile(elf: Path, out: Path) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        raw = Path(tmp) / "img.bin"
        subprocess.run(["riscv64-unknown-elf-objcopy", str(elf), "-O", "binary", str(raw)], check=True)
        data = raw.read_bytes()
    words = ["".join(f"{b:02x}" for b in reversed(row)) for row in zip_longest(*([iter(data)] * 4), fillvalue=0)]
    out.write_text("\n".join(words) + "\n", encoding="utf-8")


def read_elf_info(elf: Path | None, need_disasm: bool) -> tuple[str, dict[str, str]]:
    tohost, disasm = "0", {}
    if not (elf and elf.is_file()):
        return tohost, disasm

    nm = subprocess.run(["riscv64-unknown-elf-nm", str(elf)], capture_output=True, text=True)
    for line in nm.stdout.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[2] == "tohost":
            tohost = parts[0]
    if need_disasm:
        od = subprocess.run(["riscv64-unknown-elf-objdump", "-d", str(elf)], capture_output=True, text=True)
        for line in od.stdout.splitlines():
            m = OBJDUMP_RE.match(line)
            if m:
                disasm[f"{int(m.group(1), 16):08x}"] = " ".join(m.group(2).split())
    return tohost, disasm


def prepare_program(path: Path, need_disasm: bool) -> tuple[Path, str, dict[str, str]]:
    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    elf: Path | None
    if path.suffix in (".S", ".s"):
        elf = BUILD_DIR / f"{path.stem}.elf"
        memfile = BUILD_DIR / f"{path.stem}.memfile"
        subprocess.run([
            "riscv64-unknown-elf-gcc", "-march=rv32i", "-mabi=ilp32",
            "-nostdlib", "-nostartfiles", "-static", "-T", str(SIM_DIR / "link.ld"),
            str(path), "-o", str(elf),
        ], check=True)
        elf_to_memfile(elf, memfile)
    elif path.name.endswith(".memfile"):
        memfile = path
        elf = Path(str(path).removesuffix(".memfile"))
    else:
        elf = path
        sibling_mem = Path(f"{path}.memfile")
        if sibling_mem.is_file() and sibling_mem.stat().st_mtime >= path.stat().st_mtime:
            memfile = sibling_mem
        else:
            memfile = BUILD_DIR / f"{path.stem}.memfile"
            elf_to_memfile(elf, memfile)
    tohost, disasm = read_elf_info(elf, need_disasm)
    return memfile, tohost, disasm


def main() -> None:
    parser = argparse.ArgumentParser(description="Standalone Verilator simulator for rv32i_reading")
    parser.add_argument("program", nargs="?", default=str(DEFAULT_PROG), help=".S, .elf, or .memfile (default: demo.S)")
    parser.add_argument("--trace", action="store_true", help="Print event-driven pipeline trace")
    parser.add_argument("--vcd", nargs="?", const="AUTO", help="Dump VCD waveform (default: sim/build/<name>.vcd)")
    parser.add_argument("--max-cycles", type=int, default=100000, help="Cycle limit (default: 100000)")
    parser.add_argument("--rebuild", action="store_true", help="Force Verilator recompilation")
    args = parser.parse_args()

    if shutil.which("verilator") is None:
        sys.exit("Error: verilator not found. Run `source setup.sh` inside your Wally distrobox first.")
    prog = Path(args.program)
    if not prog.is_file():
        sys.exit(f"Error: program not found: {prog}")

    compile_sim(args.rebuild)
    memfile, tohost, disasm = prepare_program(prog, args.trace)

    vcd_path: Path | None = None
    if args.vcd == "AUTO":
        vcd_path = BUILD_DIR / f"{prog.name.split('.')[0]}.vcd"
    elif args.vcd:
        vcd_path = Path(args.vcd).resolve()

    cmd = [str(BINARY), f"+MEMFILE={memfile}", f"+TOHOST={tohost}", f"+MAXCYCLES={args.max_cycles}"]
    if args.trace:
        cmd.append("+TRACE=1")
        print("# fwd=A,B (0:reg 1:W 2:M) | D:[disasm] | M:LD/ST | W:WB")
    if vcd_path:
        vcd_path.parent.mkdir(parents=True, exist_ok=True)
        cmd.append(f"+VCD={vcd_path}")

    res = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, errors="replace")
    passed = False
    for line in (res.stdout + res.stderr).splitlines():
        if "Too few data entries" in line:
            continue
        if args.trace and line.startswith("cyc="):
            m = D_PC_RE.search(line)
            if m:
                pcd = m.group(1).lower()
                asm = "nop (bubble)" if pcd == "00000000" else disasm.get(pcd, "")
                if asm:
                    line = f"{line[:m.end()]} [{asm:<20}]{line[m.end():]}"
        if line.startswith("SIM PASS"):
            passed = True
        print(line)

    if vcd_path and vcd_path.is_file():
        print(f"VCD: {vcd_path} ({vcd_path.stat().st_size / 1024:.1f} KiB)  ->  gtkwave {vcd_path}")
    sys.exit(0 if res.returncode == 0 and passed else 1)


if __name__ == "__main__":
    main()
