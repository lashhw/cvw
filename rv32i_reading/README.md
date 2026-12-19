# RV32I Minimal Reading Copy

A minimal, human-readable **RV32I reading copy** derived from CORE-V-Wally's RTL. In addition to stripping all disabled `if (P.XXX)` branches, it removes signals, ports, and submodules that are unused (tied to `0` or unconnected) in the RV32I configuration: **CSR / Privileged, Trap/Ret, FPU, MDU, AHB Bus, I$/D$, MMU/TLB/HPTW/PMP, BPred/ICPred, BMU/Zicond, Atomic/LRSC, CMO/Prefetch, RV64 W64, BigEndian, and Compressed (Zca)**.

## Cycle-by-Cycle Golden Verification with Verilator

From the repository root:

```bash
python3 rv32i_reading/cosim/run_cosim.py
```

Additional options:

```bash
# Inject pseudo-random ExternalStall cycles via LFSR to stress StallM/StallW, dtim.ce, and ReadDataMWReg hold paths
python3 rv32i_reading/cosim/run_cosim.py --stress-stall

# Run a single test or force recompilation
python3 rv32i_reading/cosim/run_cosim.py addins/riscv-arch-test/work/cvw-rv32i/elfs/rv32i/I/I-add-00.elf.memfile
python3 rv32i_reading/cosim/run_cosim.py --rebuild --max-cycles 500000
```

How the Dual-DUT co-simulation tool ([cosim/](cosim/)) works:
1. Checks whether any source file (`rv32i_reading/src/`, `src/`, `tb_cosim.sv`, `wrapper_cosim.c`, `config/`, `gen_prefixed_dut.py`) is newer than the compiled binary. Only when needed does it invoke [cosim/gen_prefixed_dut.py](cosim/gen_prefixed_dut.py) (preserving `mtime` for unchanged files) to generate `_min`-suffixed modules under `cosim/build/dut_min/`, then compiles both Golden (`src/`) and Minimal (`rv32i_reading/src/`) into `Vtb_cosim` with `-O2/-O1/-O2`.
2. Runs all **39 RV32I ACT4 tests** (`addins/riscv-arch-test/work/cvw-rv32i/elfs/rv32i/I/*.elf.memfile`) in parallel by default and prints results in deterministic sorted order.
3. Compares Golden vs Minimal **on every clock cycle** in [cosim/tb_cosim.sv](cosim/tb_cosim.sv):
   - Pipeline & control: `reset`, `PCF`, `InstrD`, `PCE`, `PCSrcE`, `IEUAdrE`, `StallF~W`, `FlushD~W`
   - Register writeback: `RegWriteW`, `RdW`, and (when active) `ResultSrcW`, `ResultW`
   - Memory accesses: `dtim.ce`, `dtim.we`, `DTIMAdr`/`ByteMaskM`/`WriteDataM` on active writes (`ce && we`), and `ReadDataW` on load writebacks
   - Completion & final state: follows the HTIF `tohost` protocol (ignoring console putchar stores where `tohost_hi[31:16] == 16'h0101`, gated on `ce && we`), verifies both cores write `tohost == 1` on the same cycle, and compares all **31 architectural registers (`rf[1..31]`)** before reporting `PASS`.

## Recommended Reading Order

1. **Core Wiring Overview**
   - [src/wally/wallypipelinedcore.sv](src/wally/wallypipelinedcore.sv) (optionally [src/wally/wallypipelinedsoc.sv](src/wally/wallypipelinedsoc.sv))
2. **Fetch (F)**
   - [src/ifu/ifu.sv](src/ifu/ifu.sv) → [src/ifu/irom.sv](src/ifu/irom.sv)
3. **Decode / Execute / Writeback (D / E / W)**
   - [src/ieu/ieu.sv](src/ieu/ieu.sv)
   - Control: [src/ieu/controller.sv](src/ieu/controller.sv)
   - Datapath: [src/ieu/datapath.sv](src/ieu/datapath.sv)
   - Building blocks: [src/ieu/alu.sv](src/ieu/alu.sv), [src/ieu/shifter.sv](src/ieu/shifter.sv), [src/ieu/regfile.sv](src/ieu/regfile.sv), [src/ieu/extend.sv](src/ieu/extend.sv), [src/ieu/comparator.sv](src/ieu/comparator.sv)
4. **Memory (M)**
   - [src/lsu/lsu.sv](src/lsu/lsu.sv) → [src/lsu/dtim.sv](src/lsu/dtim.sv)
   - Subword helpers: [src/lsu/subwordread.sv](src/lsu/subwordread.sv), [src/lsu/subwordwrite.sv](src/lsu/subwordwrite.sv), [src/lsu/swbytemask.sv](src/lsu/swbytemask.sv)
5. **Hazard Control (Stall / Flush)**
   - [src/hazard/hazard.sv](src/hazard/hazard.sv)
