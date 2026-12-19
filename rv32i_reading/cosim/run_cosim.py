#!/usr/bin/env python3
"""Compile and run Dual-DUT cycle-by-cycle Verilator co-simulation.

Compares unmodified Golden Wally (src/, config/rv32i/config.vh) against
the minimal RV32I reading copy (rv32i_reading/src/, prefixed with `_min`).

Usage (run inside the Wally distrobox environment after `source setup.sh`):
    python3 rv32i_reading/cosim/run_cosim.py
    python3 rv32i_reading/cosim/run_cosim.py addins/riscv-arch-test/work/cvw-rv32i/elfs/rv32i/I/I-add-00.elf.memfile
    python3 rv32i_reading/cosim/run_cosim.py --rebuild --max-cycles 500000
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

COSIM_DIR = Path(__file__).resolve().parent
READING_ROOT = COSIM_DIR.parent
REPO_ROOT = READING_ROOT.parent
BUILD_DIR = COSIM_DIR / "build"
DUT_MIN_DIR = BUILD_DIR / "dut_min"
OBJ_DIR = BUILD_DIR / "obj_dir"
BINARY = OBJ_DIR / "Vtb_cosim"
DEFAULT_TEST_DIR = REPO_ROOT / "addins/riscv-arch-test/work/cvw-rv32i/elfs/rv32i/I"


def find_tohost_addr(memfile: Path) -> str | None:
    """Return hex address (without 0x) of the `tohost` symbol from matching objdump maps."""
    # Memfile is `<elf>.memfile`; label/addr maps are `<elf>.objdump.lab` and `<elf>.objdump.addr`
    base = str(memfile)
    if base.endswith(".memfile"):
        base = base[: -len(".memfile")]
    lab_path = Path(f"{base}.objdump.lab")
    addr_path = Path(f"{base}.objdump.addr")
    if not lab_path.is_file() or not addr_path.is_file():
        return None
    labs = lab_path.read_text(encoding="utf-8", errors="replace").splitlines()
    addrs = addr_path.read_text(encoding="utf-8", errors="replace").splitlines()
    for idx, label in enumerate(labs):
        if label.strip() == "tohost" and idx < len(addrs):
            val = addrs[idx].strip().removeprefix("0x").removeprefix("0X")
            if val:
                return val
    return None


def collect_memfiles(inputs: list[str]) -> list[Path]:
    if not inputs:
        if not DEFAULT_TEST_DIR.is_dir():
            print(f"Error: default test directory not found: {DEFAULT_TEST_DIR}", file=sys.stderr)
            sys.exit(1)
        return sorted(DEFAULT_TEST_DIR.glob("*.elf.memfile"))

    result: list[Path] = []
    for raw in inputs:
        p = Path(raw)
        if not p.is_absolute():
            p = Path.cwd() / p
        if p.is_dir():
            found = sorted(p.rglob("*.elf.memfile"))
            if not found:
                print(f"Error: no *.elf.memfile found in {p}", file=sys.stderr)
                sys.exit(1)
            result.extend(found)
        elif p.is_file():
            if p.name.endswith(".memfile"):
                result.append(p)
            else:
                mf = Path(f"{p}.memfile")
                if not mf.is_file():
                    print(f"Error: matching memfile not found for {p}: expected {mf}", file=sys.stderr)
                    sys.exit(1)
                result.append(mf)
        else:
            print(f"Error: test path not found: {p}", file=sys.stderr)
            sys.exit(1)
    return result


def collect_golden_sources() -> list[Path]:
    sources: list[Path] = [REPO_ROOT / "src/cvw.sv"]
    sources.extend(sorted((REPO_ROOT / "src").glob("*/*.sv")))
    sources.extend(sorted((REPO_ROOT / "src").glob("*/*/*.sv")))
    return sources


def needs_rebuild(source_files: list[Path], force: bool) -> bool:
    if force or not BINARY.is_file():
        return True
    bin_mtime = BINARY.stat().st_mtime
    return any(f.stat().st_mtime > bin_mtime for f in source_files if f.exists())


def compile_cosim(jobs: int, force: bool) -> None:
    gen_script = COSIM_DIR / "gen_prefixed_dut.py"
    golden_sources = collect_golden_sources()
    reading_sources = sorted((READING_ROOT / "src").rglob("*.sv"))
    tb_sv = COSIM_DIR / "tb_cosim.sv"
    wrapper_c = COSIM_DIR / "wrapper_cosim.c"
    config_files = [
        REPO_ROOT / "config/rv32i/config.vh",
        REPO_ROOT / "config/shared/config-shared.vh",
        REPO_ROOT / "config/shared/parameter-defs.vh",
    ]
    all_deps = golden_sources + reading_sources + [gen_script, tb_sv, wrapper_c] + config_files
    min_ready = len(list(DUT_MIN_DIR.glob("*.sv"))) == len(reading_sources)

    if min_ready and not needs_rebuild(all_deps, force):
        print(f"Using up-to-date binary: {BINARY}")
        return

    # Refresh `_min` copies only when rebuilding (and gen_prefixed_dut.py preserves unchanged mtimes)
    subprocess.run([sys.executable, str(gen_script)], check=True)
    min_sources = sorted(DUT_MIN_DIR.glob("*.sv"))

    OBJ_DIR.mkdir(parents=True, exist_ok=True)
    cmd = [
        "verilator",
        "--binary",
        "--assert",
        "--no-trace-top",
        "--MAKEFLAGS", "OPT_FAST=-O2",
        "--MAKEFLAGS", "OPT_SLOW=-O1",
        "--MAKEFLAGS", "OPT_GLOBAL=-O2",
        "-j", str(jobs),
        "--prefix", "Vtb_cosim",
        "--top-module", "tb_cosim",
        "--relative-includes",
        f"-I{REPO_ROOT / 'config/shared'}",
        f"-I{REPO_ROOT / 'config/rv32i'}",
        "-Wno-UNUSEDSIGNAL",
        "-Wno-VARHIDDEN",
        "-Wno-GENUNNAMED",
        "-Wno-PINCONNECTEMPTY",
        "--Mdir", str(OBJ_DIR),
        "-o", "Vtb_cosim",
        str(REPO_ROOT / "src/cvw.sv"),
        str(tb_sv),
        str(wrapper_c),
        *[str(p) for p in golden_sources if p != REPO_ROOT / "src/cvw.sv"],
        *[str(p) for p in min_sources],
    ]
    print(f"Compiling Dual-DUT Verilator co-sim binary ({jobs} jobs)...")
    res = subprocess.run(cmd, cwd=REPO_ROOT)
    if res.returncode != 0:
        print("Error: Verilator compilation failed.", file=sys.stderr)
        sys.exit(res.returncode)


def run_one_test(memfile: Path, max_cycles: int, stress_stall: bool) -> tuple[str, int, str, int, list[str]]:
    found_tohost = find_tohost_addr(memfile)
    tohost_hex = found_tohost or "0"
    cmd = [
        str(BINARY),
        f"+MEMFILE={memfile}",
        f"+TOHOST={tohost_hex}",
        f"+MAXCYCLES={max_cycles}",
    ]
    if stress_stall:
        cmd.append("+STRESS_STALL=1")
    res = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, errors="replace")
    out = res.stdout + res.stderr

    status = "ERROR"
    cycles = -1
    mismatches = -1
    tohost_val = "?"

    m = re.search(r"COSIM (PASS|FAIL|TIMEOUT)\s+cycles=(\d+)\s+mismatches=(\d+)\s+tohost=(\S+)", out)
    if m:
        status, c_s, mm_s, tohost_val = m.group(1), m.group(2), m.group(3), m.group(4)
        cycles = int(c_s)
        mismatches = int(mm_s)
    if res.returncode != 0:
        status = "ERROR"
    diag: list[str] = []
    if status != "PASS":
        if found_tohost is None:
            diag.append("Warning: no `tohost` symbol found in matching .objdump.lab/.objdump.addr; passed +TOHOST=0")
        if res.returncode != 0:
            diag.append(f"Simulator exited with non-zero status: {res.returncode}")
        lines = [ln for ln in out.splitlines() if ln.strip()]
        important = [ln for ln in lines if "Too few data entries" not in ln]
        diag.extend((important if important else lines)[:30])
    return status, cycles, tohost_val, mismatches, diag


def main() -> None:
    parser = argparse.ArgumentParser(description="Run Dual-DUT RV32I cycle-by-cycle Verilator co-simulation")
    parser.add_argument("tests", nargs="*", help="Optional .elf.memfile/.elf files or directories (defaults to rv32i/I)")
    parser.add_argument("--rebuild", action="store_true", help="Force Verilator recompilation")
    parser.add_argument("--stress-stall", action="store_true", help="Inject pseudo-random ExternalStall cycles via LFSR")
    parser.add_argument("--max-cycles", type=int, default=200000, help="Per-test cycle timeout (default: 200000)")
    parser.add_argument("--jobs", type=int, default=(os.cpu_count() or 1), help="Parallel build and test jobs")
    args = parser.parse_args()

    if shutil.which("verilator") is None:
        print(
            "Error: `verilator` not found in PATH.\n"
            "Please run this script inside your Wally distrobox environment after:\n"
            "    source setup.sh\n"
            "    python3 rv32i_reading/cosim/run_cosim.py",
            file=sys.stderr,
        )
        sys.exit(1)

    memfiles = collect_memfiles(args.tests)
    compile_cosim(args.jobs, args.rebuild)

    mode_str = " (stress-stall enabled)" if args.stress_stall else ""
    print(f"\nRunning {len(memfiles)} test(s){mode_str} with {args.jobs} worker(s)...")
    print(f"{'Test':<28} {'Status':<8} {'Cycles':>8} {'tohost':>7} {'Mismatches':>11}")
    print("-" * 68)

    with ThreadPoolExecutor(max_workers=max(1, args.jobs)) as executor:
        results = list(executor.map(lambda mf: run_one_test(mf, args.max_cycles, args.stress_stall), memfiles))

    passed = 0
    total_mismatches = 0
    for mf, (status, cycles, tohost_val, mismatches, diag) in zip(memfiles, results):
        name = mf.name.removesuffix(".elf.memfile").removesuffix(".memfile")
        cyc_s = str(cycles) if cycles >= 0 else "-"
        mm_s = str(mismatches) if mismatches >= 0 else "-"
        print(f"{name:<28} {status:<8} {cyc_s:>8} {tohost_val:>7} {mm_s:>11}")
        for ln in diag:
            print(f"    {ln}")
        if status == "PASS" and mismatches == 0:
            passed += 1
        if mismatches > 0:
            total_mismatches += mismatches

    print("-" * 68)
    print(f"Summary: {passed}/{len(memfiles)} tests PASSED, {total_mismatches} mismatches")
    sys.exit(0 if passed == len(memfiles) and total_mismatches == 0 else 1)


if __name__ == "__main__":
    main()
