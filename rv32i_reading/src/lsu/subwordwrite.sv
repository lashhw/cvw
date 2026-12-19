// ============================================================================
// Minimal RV32I reading copy of src/lsu/subwordwrite.sv
// Fixed to LLEN=32 (sb/sh/sw only)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// subwordwrite.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson
//
// Purpose: Subword store data replication (RV32I minimal reading copy).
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

module subwordwrite (
  input  logic [2:0]  LSUFunct3M,
  // Original Wally port names kept for easy cross-reference with src/lsu/subwordwrite.sv;
  // in RV32I this carries integer store data only (little-endian).
  input  logic [31:0] IMAFWriteDataM,
  output logic [31:0] LittleEndianWriteDataM
);

  // Replicate subword data across the 32-bit word; swbytemask enables the target byte lanes.
  always_comb
    case (LSUFunct3M[1:0])
      2'b00:   LittleEndianWriteDataM = {4{IMAFWriteDataM[7:0]}};  // sb
      2'b01:   LittleEndianWriteDataM = {2{IMAFWriteDataM[15:0]}}; // sh
      2'b10:   LittleEndianWriteDataM = IMAFWriteDataM;            // sw
      default: LittleEndianWriteDataM = IMAFWriteDataM;            // shouldn't happen
    endcase

endmodule
