// ============================================================================
// Minimal RV32I reading copy of src/ifu/irom.sv
// Dead branches removed (no Zca dual-bank interleaving)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// irom.sv
//
// Written:  Rose Thompson rose@rosethompson.net 30 January 2022
// Modified: David Harris
//
// Purpose: Instruction ROM.
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2022-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module irom (
  input  logic        clk,
  input  logic        ce,         // Chip Enable. 0: Holds IROMInstrF constant
  input  logic [31:0] Adr,        // PCNextF
  output logic [31:0] IROMInstrF  // Instruction read data
);

  // The IROM is 32 bits wide; ADDR_WIDTH is the number of 32-bit word address bits.
  // IROM_RANGE = 0x007FFFFF (8 MiB, mask = size - 1)
  localparam ADDR_WIDTH = $clog2(32'h00800000 >> 2);

  // Without compressed instructions, every instruction is one aligned 32-bit word
  rom1p1r #(ADDR_WIDTH, 32, 1) rom(.clk, .ce, .addr(Adr[ADDR_WIDTH+1:2]), .dout(IROMInstrF));

endmodule
