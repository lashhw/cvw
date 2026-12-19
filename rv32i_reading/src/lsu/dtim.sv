// ============================================================================
// Minimal RV32I reading copy of src/lsu/dtim.sv
// Dead reset port removed (fixed to LLEN=32, PA_BITS=34, USE_SRAM=0, DTIM_RANGE=0x007FFFFF)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// dtim.sv
//
// Written:  Rose Thompson rose@rosethompson.net 30 January 2022
// Modified: David Harris
//
// Purpose: Data memory tightly integrated into the LSU (RV32I minimal reading copy).
//
// Documentation: RISC-V System on Chip Design
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2022-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module dtim (
  input  logic        clk,
  input  logic        FlushW,
  input  logic        ce,             // Chip Enable. 0: Holds ReadDataWordM
  input  logic [1:0]  MemRWM,         // Read/Write control (MemRWM[0] = write)
  input  logic [33:0] DTIMAdr,        // E-stage address for loads, M-stage address for stores
  input  logic [31:0] WriteDataM,     // Replicated store data
  input  logic [3:0]  ByteMaskM,      // Byte write enables
  output logic [31:0] ReadDataWordM   // Word read data before subword extraction
);

  logic we;

  localparam LLENBYTES  = 4;
  localparam DEPTH      = 32'h00800000 / LLENBYTES; // 8 MiB / 4 bytes = 2M words
  localparam ADDR_WIDTH = $clog2(DEPTH);
  localparam OFFSET     = $clog2(LLENBYTES);

  assign we = MemRWM[0] & ~FlushW;

  ram1p1rwbe #(.USE_SRAM(1'b0), .DEPTH(DEPTH), .WIDTH(32))
    ram(.clk, .ce, .we, .bwe(ByteMaskM), .addr(DTIMAdr[ADDR_WIDTH+OFFSET-1:OFFSET]), .dout(ReadDataWordM), .din(WriteDataM));

endmodule
