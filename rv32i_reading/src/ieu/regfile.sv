// ============================================================================
// Minimal RV32I reading copy of src/ieu/regfile.sv
// Fixed to XLEN=32, 32 registers (no E_SUPPORTED), LATCH_BASED=1
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// regfile.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu 9 January 2021
// Modified: Noah Boorstin
//
// Purpose: Integer register file (RV32I minimal reading copy).
//
// Documentation: RISC-V System on Chip Design
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2021-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module regfile (
  input  logic        clk, reset,
  input  logic        we3,         // Write enable
  input  logic [4:0]  a1, a2, a3,  // Read ports (a1, a2), write port (a3)
  input  logic [31:0] wd3,         // Write data
  output logic [31:0] rd1, rd2     // Read data
);

  localparam NUMREGS = 32;

  logic [31:0]        rf[NUMREGS-1:1];
  logic [NUMREGS-1:1] WriteEn, WriteClk;
  logic [31:0]        WriteData;
  integer i;

  // Three-ported register file:
  // Read two ports combinationally (a1/rd1, a2/rd2).
  // Write third port in the second half of the cycle (while clk is low),
  // so a read in the same cycle sees the new value. Register x0 is hardwired to 0.
  for (genvar r = 1; r < NUMREGS; r++) begin : rows
    assign WriteEn[r] = reset | (we3 & (a3 == r));
    clockgate cg(.clk(~clk), .en(WriteEn[r]), .gclk(WriteClk[r]));
  end
  assign WriteData = reset ? '0 : wd3;
  always_latch
    for (i = 1; i < NUMREGS; i++) if (WriteClk[i]) rf[i] = WriteData;

  assign rd1 = (a1 != 0) ? rf[a1] : 0;
  assign rd2 = (a2 != 0) ? rf[a2] : 0;

endmodule
