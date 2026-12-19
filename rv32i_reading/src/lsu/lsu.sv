// ============================================================================
// Minimal RV32I reading copy of src/lsu/lsu.sv
// Dead signals/ports removed (no D$, AHB bus, MMU/TLB/HPTW, PMP, Atomic, FPU, BigEndian, Misalign)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

/////////////////////////////////////////////////////////////////////////////////////////////////////////
// lsu.sv
//
// Written:  David Harris David_Harris@hmc.edu, Rose Thompson rose@rosethompson.net 9 January 2021
// Modified: Katherine Parry, Kip Macsai-Goren, Muhammad Zain
//
// Purpose: Load/store unit (RV32I minimal reading copy).
//
// Documentation: RISC-V System on Chip Design
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2021-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
/////////////////////////////////////////////////////////////////////////////////////////////////////////

module lsu (
  input  logic        clk, reset,
  input  logic        StallM, FlushM,
  input  logic        StallW, FlushW,
  input  logic [1:0]  MemRWM,      // 10 = load, 01 = store
  input  logic [2:0]  Funct3M,     // Load/store width and signedness
  input  logic [31:0] IEUAdrE,     // Execution stage memory address (for load address setup)
  input  logic [31:0] WriteDataM,  // Store data from IEU
  output logic [31:0] ReadDataW    // Load data to IEU (Writeback stage)
);

  logic [31:0] IEUAdrM;
  logic [33:0] DTIMAdr;
  logic [31:0] DTIMReadDataWordM;
  logic [31:0] ReadDataM;
  logic [31:0] LSUWriteDataM;
  logic [3:0]  ByteMaskM;

  // Pipeline IEUAdr from Execute to Memory
  flopenrc #(32) AddressMReg(clk, reset, FlushM, ~StallM, IEUAdrE, IEUAdrM);

  // DTIM address mux: loads issue address in E (for synchronous read); stores use M address
  mux2 #(34) DTIMAdrMux({2'b00, IEUAdrE}, {2'b00, IEUAdrM}, MemRWM[0], DTIMAdr);

  // Tightly integrated data memory
  dtim dtim(
    .clk, .FlushW, .ce(~StallW),
    .MemRWM, .DTIMAdr,
    .WriteDataM(LSUWriteDataM),
    .ByteMaskM,
    .ReadDataWordM(DTIMReadDataWordM)
  );

  // Subword load extraction / sign-extension and store replication / byte masking
  subwordread  subwordread (.ReadDataWordMuxM(DTIMReadDataWordM), .PAdrM(IEUAdrM[1:0]), .Funct3M, .ReadDataM);
  subwordwrite subwordwrite(.LSUFunct3M(Funct3M), .IMAFWriteDataM(WriteDataM), .LittleEndianWriteDataM(LSUWriteDataM));
  swbytemask   swbytemask  (.Size(Funct3M), .Adr(IEUAdrM[1:0]), .ByteMask(ByteMaskM));

  // M -> W pipeline register for loaded data
  flopen #(32) ReadDataMWReg(clk, ~StallW, ReadDataM, ReadDataW);

endmodule
