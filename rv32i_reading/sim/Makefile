# Standalone Verilator simulator build & run for rv32i_reading/src/.
#
# Common commands (run from rv32i_reading/sim/ or via `make -C rv32i_reading/sim`):
#   make                      Build the simulator binary (build/obj_dir/Vtb_rv32i)
#   make run   [ELF=...]      Run an ELF (default: build/demo.elf, built from demo.S)
#   make trace [ELF=...]      Run with cycle-by-cycle pipeline trace
#   make vcd   [ELF=...]      Run and dump VCD waveform
#   make disasm [ELF=...]     Print objdump disassembly of ELF
#   make clean                Remove all generated files in build/

REPO_ROOT := ../..
RTL_DIR   := ../src
BUILD_DIR := build
OBJ_DIR   := $(BUILD_DIR)/obj_dir
SIM_BIN   := $(OBJ_DIR)/Vtb_rv32i

# Program and simulation settings (defaults to demo.S -> build/demo.elf -> build/demo.memfile)
ELF        ?= $(BUILD_DIR)/demo.elf
MEMFILE    := $(BUILD_DIR)/$(basename $(notdir $(ELF))).memfile
DISASM     := $(BUILD_DIR)/$(basename $(notdir $(ELF))).disasm
VCD        := $(BUILD_DIR)/$(basename $(notdir $(ELF))).vcd
MAX_CYCLES ?= 100000

# --- 1. Testbench & DPI stub -------------------------------------------------
# wrapper_sim.c provides the getenvval() DPI-C stub imported by rom1p1r / ram1p1rwbe.
TB_SRCS := \
	tb_rv32i.sv \
	wrapper_sim.c

# --- 2. Shared Wally generic primitives --------------------------------------
# cvw.sv defines package cvw; mux.sv defines mux2/mux3/... in one file, so both
# must be listed explicitly. Single-module primitives (flopenr, rom1p1r,
# ram1p1rwbe, ...) are resolved automatically via Verilator's -y search dirs.
GENERIC_SRCS := \
	$(REPO_ROOT)/src/cvw.sv \
	$(REPO_ROOT)/src/generic/mux.sv

GENERIC_INC_FLAGS := \
	-y $(REPO_ROOT)/src/generic \
	-y $(REPO_ROOT)/src/generic/flop \
	-y $(REPO_ROOT)/src/generic/mem

# --- 3. Simplified RV32I RTL (grouped by pipeline unit) ----------------------
RTL_SRCS := $(sort \
	$(wildcard $(RTL_DIR)/wally/*.sv) \
	$(wildcard $(RTL_DIR)/ifu/*.sv) \
	$(wildcard $(RTL_DIR)/ieu/*.sv) \
	$(wildcard $(RTL_DIR)/lsu/*.sv) \
	$(wildcard $(RTL_DIR)/hazard/*.sv))

# --- 4. Verilator options ----------------------------------------------------
JOBS ?= $(shell nproc 2>/dev/null || echo 1)

VERILATOR_FLAGS := \
	--binary \
	--assert \
	--trace --trace-max-array 32 \
	-j $(JOBS) \
	--prefix Vtb_rv32i \
	--top-module tb_rv32i \
	-Wno-UNUSEDSIGNAL -Wno-VARHIDDEN -Wno-GENUNNAMED -Wno-PINCONNECTEMPTY \
	--Mdir $(OBJ_DIR) \
	-o Vtb_rv32i

# --- 5. Hardware build (RTL -> Verilator simulator) --------------------------
.PHONY: build run trace vcd disasm clean
.DELETE_ON_ERROR:

build: $(SIM_BIN)

$(SIM_BIN): $(TB_SRCS) $(GENERIC_SRCS) $(RTL_SRCS)
	@mkdir -p $(OBJ_DIR)
	verilator $(VERILATOR_FLAGS) $(GENERIC_INC_FLAGS) $(GENERIC_SRCS) $(TB_SRCS) $(RTL_SRCS)

# --- 6. Software build (.S -> .elf -> .memfile / .disasm) --------------------
$(BUILD_DIR)/%.elf: %.S link.ld
	@mkdir -p $(BUILD_DIR)
	riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -static -Wl,--no-warn-rwx-segments -T link.ld $< -o $@

$(MEMFILE): $(ELF)
	@mkdir -p $(BUILD_DIR)
	riscv64-unknown-elf-objcopy $< -O binary $(BUILD_DIR)/tmp.bin
	od -An -tx4 -v -w4 $(BUILD_DIR)/tmp.bin | tr -d ' ' > $@
	@rm -f $(BUILD_DIR)/tmp.bin

$(DISASM): $(ELF)
	@mkdir -p $(BUILD_DIR)
	riscv64-unknown-elf-objdump -d $< > $@

# --- 7. Simulation targets ---------------------------------------------------
# Look up `tohost` address from ELF (defaults to 0 if absent) and invoke Vtb_rv32i.
RUN_SIM = \
	TOHOST=$$(riscv64-unknown-elf-nm $(ELF) | awk '$$3=="tohost"{print $$1}'); \
	$(SIM_BIN) +MEMFILE=$(MEMFILE) +TOHOST=$${TOHOST:-0} +MAXCYCLES=$(MAX_CYCLES)

run: build $(MEMFILE)
	@$(RUN_SIM)

trace: build $(MEMFILE) $(DISASM)
	@$(RUN_SIM) +TRACE=1 | python3 annotate_trace.py $(DISASM)

vcd: build $(MEMFILE)
	@$(RUN_SIM) +VCD=$(VCD)
	@echo "VCD: $(CURDIR)/$(VCD)  ->  gtkwave $(CURDIR)/$(VCD)"

disasm: $(DISASM)
	@cat $(DISASM)

clean:
	rm -rf $(BUILD_DIR)
