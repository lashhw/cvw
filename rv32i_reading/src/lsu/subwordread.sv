// ============================================================================
// Minimal RV32I reading copy of src/lsu/subwordread.sv
// Dead signals/ports removed (no FpLoadStoreM, BigEndianM, DblWordM, ld/lwu/fl*)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// subwordread.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson, Kevin Kim, Katherine Parry
//
// Purpose: Subword load extraction and extension (RV32I minimal reading copy).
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

module subwordread (
  input  logic [31:0] ReadDataWordMuxM,
  input  logic [1:0]  PAdrM,
  input  logic [2:0]  Funct3M,
  output logic [31:0] ReadDataM
);

  logic [7:0]  ByteM;
  logic [15:0] HalfwordM;

  // Select halfword and byte based on the two LSBs of the byte address
  mux2 #(16) halfwordmux(ReadDataWordMuxM[15:0], ReadDataWordMuxM[31:16], PAdrM[1], HalfwordM);
  mux2 #(8)  bytemux    (HalfwordM[7:0],         HalfwordM[15:8],         PAdrM[0], ByteM);

  // Sign-extend or zero-extend according to Funct3
  always_comb
    case (Funct3M)
      3'b000:  ReadDataM = {{24{ByteM[7]}}, ByteM};          // lb
      3'b001:  ReadDataM = {{16{HalfwordM[15]}}, HalfwordM}; // lh
      3'b010:  ReadDataM = ReadDataWordMuxM;                 // lw
      3'b100:  ReadDataM = {24'b0, ByteM};                   // lbu
      3'b101:  ReadDataM = {16'b0, HalfwordM};               // lhu
      default: ReadDataM = ReadDataWordMuxM;                 // Shouldn't happen
    endcase

endmodule
