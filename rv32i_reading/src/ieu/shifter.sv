// ============================================================================
// Minimal RV32I reading copy of src/ieu/shifter.sv
// Dead signals/ports removed (no RV64, W64, Rotate, TruncAmt alias)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// shifter.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu, Kevin Kim kekim@hmc.edu 9 January 2021
// Modified:
//
// Purpose: Funnel shifter (RV32I minimal reading copy).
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

module shifter (
  input  logic [31:0] A,        // Shift source
  input  logic [4:0]  Amt,      // Shift amount
  input  logic        Right,    // 1 = right shift, 0 = left shift
  input  logic        SubArith, // 1 = arithmetic right shift
  output logic [31:0] Y         // Shifted result
);

  logic [62:0] Z, ZShift;
  logic [4:0]  Offset;
  logic        Sign;

  assign Sign = A[31] & SubArith;

  // Funnel mux: sign/zero-extend left for right shift, append 31 zeros right for left shift
  always_comb
    if (Right) Z = {{31{Sign}}, A};
    else       Z = {A, 31'b0};

  // Funnel shifts right by Amt (right shift) or by 31 - Amt = ~Amt (left shift)
  assign Offset = Right ? Amt : ~Amt;
  assign ZShift = Z >> Offset;
  assign Y      = ZShift[31:0];

endmodule
