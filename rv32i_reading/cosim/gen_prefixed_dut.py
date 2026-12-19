#!/usr/bin/env python3
"""Generate `_min`-suffixed copies of rv32i_reading/src/**/*.sv for co-simulation.

Renames only the 18 minimal RV32I module definitions and their instantiations
to `<name>_min` while leaving instance names (`ifu`, `ieu`, `lsu`, `dtim`, ...)
and generic primitives (`synchronizer`, `rom1p1r`, `ram1p1rwbe`, `flopen*`, `mux*`,
`clockgate`) untouched. This allows Golden (`src/`) and Minimal (`rv32i_reading/src/`)
to compile together in the same Verilator binary without name collisions.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

COSIM_DIR = Path(__file__).resolve().parent
READING_ROOT = COSIM_DIR.parent
SRC_ROOT = READING_ROOT / "src"
OUT_DIR = COSIM_DIR / "build" / "dut_min"

MIN_MODULES: list[str] = [
    "wallypipelinedsoc",
    "wallypipelinedcore",
    "ifu",
    "irom",
    "ieu",
    "controller",
    "datapath",
    "alu",
    "shifter",
    "extend",
    "comparator",
    "regfile",
    "lsu",
    "dtim",
    "subwordread",
    "subwordwrite",
    "swbytemask",
    "hazard",
]

MOD_ALT = "|".join(sorted(MIN_MODULES, key=len, reverse=True))
HEADER_RE = re.compile(rf"^(\s*module\s+)({MOD_ALT})\b")
# Matches module instantiations at start of line, preserving instance name & parens.
# Handles optional `#(...)` parameter list just in case, though minimal modules have none.
INST_RE = re.compile(rf"^(\s*)({MOD_ALT})(\s+(?:#\s*\([^)]*\)\s*)?[A-Za-z_][A-Za-z0-9_]*\s*\()")

TOKEN_SPEC = [
    ("BLOCK_COMMENT", r"/\*[\s\S]*?\*/"),
    ("LINE_COMMENT", r"//[^\n]*"),
    ("STRING", r'"(?:\\.|[^"\\])*"'),
    ("OTHER", r"[^/\"']+|."),
]
COMMENT_RE = re.compile("|".join(f"(?P<{n}>{p})" for n, p in TOKEN_SPEC))


def rename_line_code(line: str) -> str:
    """Rename module header or instantiation outside comments/strings."""
    # Split off trailing // comment (most lines don't have block comments inline on header/inst)
    m = HEADER_RE.match(line)
    if m:
        return f"{m.group(1)}{m.group(2)}_min{line[m.end(2):]}"
    m = INST_RE.match(line)
    if m:
        return f"{m.group(1)}{m.group(2)}_min{line[m.end(2):]}"
    return line


def transform_file(src: str) -> str:
    """Apply header/instantiation renaming only outside block comments."""
    out_lines: list[str] = []
    in_block_comment = False
    for line in src.splitlines(keepends=True):
        if in_block_comment:
            out_lines.append(line)
            if "*/" in line:
                in_block_comment = False
            continue
        stripped = line.lstrip()
        if stripped.startswith("/*"):
            out_lines.append(line)
            if "*/" not in stripped[2:]:
                in_block_comment = True
            continue
        if stripped.startswith("//"):
            out_lines.append(line)
            continue
        out_lines.append(rename_line_code(line))
    return "".join(out_lines)


def strip_comments(src: str) -> str:
    def repl(m: re.Match[str]) -> str:
        return " " if m.lastgroup in ("BLOCK_COMMENT", "LINE_COMMENT") else m.group()

    return COMMENT_RE.sub(repl, src)


def validate_output(files: list[Path]) -> list[str]:
    errors: list[str] = []
    if len(files) != len(MIN_MODULES):
        errors.append(f"Expected {len(MIN_MODULES)} generated files, got {len(files)}")
    for f in files:
        text = f.read_text(encoding="utf-8")
        clean = strip_comments(text)
        n_mod = len(re.findall(r"\bmodule\b", clean))
        n_end = len(re.findall(r"\bendmodule\b", clean))
        if n_mod != n_end or n_mod != 1:
            errors.append(f"{f.name}: expected 1 balanced module/endmodule, got {n_mod}/{n_end}")
        for ln in clean.splitlines():
            m = HEADER_RE.match(ln)
            if m:
                errors.append(f"{f.name}: unprefixed module header: {ln.strip()}")
            m = INST_RE.match(ln)
            if m:
                errors.append(f"{f.name}: unprefixed module instantiation: {ln.strip()}")
    return errors


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    src_files = sorted(SRC_ROOT.rglob("*.sv"))
    if len(src_files) != len(MIN_MODULES):
        print(f"Error: expected {len(MIN_MODULES)} source files in {SRC_ROOT}, found {len(src_files)}", file=sys.stderr)
        sys.exit(1)

    expected_names = {f"{p.stem}_min.sv" for p in src_files}
    for old in OUT_DIR.glob("*.sv"):
        if old.name not in expected_names:
            old.unlink()

    gen_files: list[Path] = []
    updated = 0
    for src_path in src_files:
        raw = src_path.read_text(encoding="utf-8")
        transformed = transform_file(raw)
        if raw.count("(") != transformed.count("(") or raw.count(")") != transformed.count(")"):
            print(f"Error: parenthesis count changed while prefixing {src_path.name}", file=sys.stderr)
            sys.exit(1)
        out_path = OUT_DIR / f"{src_path.stem}_min.sv"
        if not out_path.is_file() or out_path.read_text(encoding="utf-8") != transformed:
            out_path.write_text(transformed, encoding="utf-8")
            updated += 1
        gen_files.append(out_path)

    errors = validate_output(gen_files)
    if errors:
        print("FAILED validating generated _min files:", file=sys.stderr)
        for e in errors:
            print("  -", e, file=sys.stderr)
        sys.exit(1)

    print(f"Validated {len(gen_files)} _min SystemVerilog files in {OUT_DIR} ({updated} updated)")


if __name__ == "__main__":
    main()
