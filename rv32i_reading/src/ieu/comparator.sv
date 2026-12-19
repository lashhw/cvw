// ============================================================================
// Minimal RV32I reading copy of src/ieu/comparator.sv
// Parameter fixed to WIDTH=32
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// comparator.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu 8 December 2021
// Modified: Madeleine Masser-Frye
//
// Purpose: Branch comparator (RV32I minimal reading copy).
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

module comparator (
  input  logic [31:0] a, b,    // Operands
  input  logic        sgnd,    // Signed operands
  output logic [1:0]  flags    // Output flags: {eq, lt}
);

  logic        eq, lt;
  logic [31:0] af, bf;

  // For signed numbers, flip most significant bit
  assign af    = {a[31] ^ sgnd, a[30:0]};
  assign bf    = {b[31] ^ sgnd, b[30:0]};

  assign eq    = (a == b);
  assign lt    = (af < bf);
  assign flags = {eq, lt};

endmodule
