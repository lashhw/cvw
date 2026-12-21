# Standalone Verilator simulator build for rv32i_reading/src/.
#
# Common commands (run from rv32i_reading/sim/ or via `make -C rv32i_reading/sim`):
#   make          Build the Verilator simulator binary (build/obj_dir/Vtb_rv32i)
#   make -Bn      Dry-run: print the exact verilator command without running it
#   make rebuild  Remove build/obj_dir and recompile from scratch
#   make demo     Run demo.S
#   make trace    Run demo.S with cycle-by-cycle pipeline trace
#   make vcd      Run demo.S with pipeline trace + VCD waveform
#   make clean    Remove all generated files in build/

REPO_ROOT := ../..
RTL_DIR   := ../src
BUILD_DIR := build
OBJ_DIR   := $(BUILD_DIR)/obj_dir
SIM_BIN   := $(OBJ_DIR)/Vtb_rv32i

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
	--trace --no-trace-top --trace-max-array 32 \
	-j $(JOBS) \
	--prefix Vtb_rv32i \
	--top-module tb_rv32i \
	-Wno-UNUSEDSIGNAL -Wno-VARHIDDEN -Wno-GENUNNAMED -Wno-PINCONNECTEMPTY \
	--Mdir $(OBJ_DIR) \
	-o Vtb_rv32i

# --- 5. Targets --------------------------------------------------------------
.PHONY: build rebuild demo trace vcd clean

build: $(SIM_BIN)

$(SIM_BIN): $(TB_SRCS) $(GENERIC_SRCS) $(RTL_SRCS)
	@mkdir -p $(OBJ_DIR)
	verilator $(VERILATOR_FLAGS) $(GENERIC_INC_FLAGS) $(GENERIC_SRCS) $(TB_SRCS) $(RTL_SRCS)

rebuild:
	rm -rf $(OBJ_DIR)
	$(MAKE) build

demo:
	python3 run_sim.py

trace:
	python3 run_sim.py --trace

vcd:
	python3 run_sim.py --trace --vcd

clean:
	rm -rf $(BUILD_DIR)
