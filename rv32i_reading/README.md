# RV32I Minimal Reading Copy

A minimal, human-readable **RV32I reading copy** derived from CORE-V-Wally's RTL. In addition to stripping all disabled `if (P.XXX)` branches, it removes signals, ports, and submodules that are unused (tied to `0` or unconnected) in the RV32I configuration: **CSR / Privileged, Trap/Ret, FPU, MDU, AHB Bus, I$/D$, MMU/TLB/HPTW/PMP, BPred/ICPred, BMU/Zicond, Atomic/LRSC, CMO/Prefetch, RV64 W64, BigEndian, and Compressed (Zca)**.

## Standalone Verilator Simulator

A minimal simulator for reading and running `rv32i_reading/src/` by itself:
- [sim/tb_rv32i.sv](sim/tb_rv32i.sv): Testbench (clock, reset, IROM/DTIM loading, pipeline trace, HTIF `tohost`/console, non-zero register dump)
- [sim/wrapper_sim.c](sim/wrapper_sim.c): Minimal DPI-C `getenvval` stub required by `rom1p1r.sv` / `ram1p1rwbe.sv`
- [sim/Makefile](sim/Makefile): Builds `Vtb_rv32i` with Verilator (`build`, `make -Bn`, `rebuild`, `clean`, plus `demo`/`trace`/`vcd` shortcuts)
- [sim/run_sim.py](sim/run_sim.py): Invokes `make` to keep `Vtb_rv32i` up to date, prepares `.S`/`.elf`/`.memfile` inputs, and annotates `--trace` with `objdump -d`
- [sim/link.ld](sim/link.ld): Linker script anchored at `0x80000000`
- [sim/demo.S](sim/demo.S): Short self-checking RV32I demo covering forwarding, `StoreStallD`, `LoadStallD`, subword `sb`/`lb`/`lbu`, branch flush, and `jal`/`jalr`

```bash
source setup.sh

# Inspect the exact Verilator command or build/clean the simulator
make -C rv32i_reading/sim -Bn
make -C rv32i_reading/sim build
make -C rv32i_reading/sim vcd        # shortcut for run_sim.py --trace --vcd

# Run default demo.S with cycle-by-cycle pipeline trace + VCD waveform
python3 rv32i_reading/sim/run_sim.py --trace --vcd

# Run any RV32I .S program or ACT4 .elf / .elf.memfile
python3 rv32i_reading/sim/run_sim.py addins/riscv-arch-test/work/cvw-rv32i/elfs/rv32i/I/I-add-00.elf
python3 rv32i_reading/sim/run_sim.py addins/riscv-arch-test/work/cvw-rv32i/elfs/rv32i/I/I-lw-00.elf.memfile
```

Options for [sim/run_sim.py](sim/run_sim.py): `--trace`, `--vcd [PATH]`, `--max-cycles N`, `--rebuild`.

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
