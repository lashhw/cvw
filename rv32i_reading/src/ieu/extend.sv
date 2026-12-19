// ============================================================================
// Minimal RV32I reading copy of src/ieu/extend.sv
// Dead case removed (no Atomic/CMO zero-offset immediate)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// extend.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu 9 January 2021
// Modified: Rose Thompson
//
// Purpose: Immediate sign extension (RV32I minimal reading copy).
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

module extend (
  input  logic [31:7] InstrD,   // All instruction bits except opcode (lower 7 bits)
  input  logic [2:0]  ImmSrcD,  // Select what kind of extension to perform
  output logic [31:0] ImmExtD   // Extended immediate
);

  localparam [31:0] undefined = {32{1'bx}};

  always_comb
    case (ImmSrcD)
      3'b000:  ImmExtD = {{20{InstrD[31]}}, InstrD[31:20]};                               // I-type
      3'b001:  ImmExtD = {{20{InstrD[31]}}, InstrD[31:25], InstrD[11:7]};                 // S-type (stores)
      3'b010:  ImmExtD = {{20{InstrD[31]}}, InstrD[7], InstrD[30:25], InstrD[11:8], 1'b0};// B-type (branches)
      3'b011:  ImmExtD = {{12{InstrD[31]}}, InstrD[19:12], InstrD[20], InstrD[30:21], 1'b0}; // J-type (jal)
      3'b100:  ImmExtD = {InstrD[31:12], 12'b0};                                          // U-type (lui, auipc)
      default: ImmExtD = undefined;
    endcase

endmodule
