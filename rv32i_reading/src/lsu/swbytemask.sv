// ============================================================================
// Minimal RV32I reading copy of src/lsu/swbytemask.sv
// Dead ByteMaskExtended port removed (fixed to WORDLEN=32, EXTEND=0)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// swbytemask.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson
//
// Purpose: Store byte mask (RV32I minimal reading copy).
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

module swbytemask (
  input  logic [2:0] Size,
  input  logic [1:0] Adr,
  output logic [3:0] ByteMask
);

  // 2^(2^Size) - 1 has one bit set per byte accessed; shift it to the byte address.
  assign ByteMask = (('d2 ** ('d2 ** Size)) - 'd1) << Adr;

/* Equivalent to the following:
  always_comb
    case (Size[1:0])
      2'b00:   ByteMask = 4'b0001 << Adr;                // sb
      2'b01:   ByteMask = Adr[1] ? 4'b1100 : 4'b0011;    // sh
      2'b10:   ByteMask = 4'b1111;                       // sw
      default: ByteMask = 4'b1111;
    endcase
*/

endmodule
