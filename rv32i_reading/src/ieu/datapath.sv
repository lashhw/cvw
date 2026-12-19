// ============================================================================
// Minimal RV32I reading copy of src/ieu/datapath.sv
// Dead signals/ports removed (no FPU, MDU, CSR, SC, BMU, Zicond, W64)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// datapath.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu 9 January 2021
// Modified: Katherine Parry, Rose Thompson, Kevin Kim, James Stine, Kip Macsai-Goren, Madeleine Masser-Frye, Shreya Sanghai
//
// Purpose: Integer datapath (RV32I minimal reading copy).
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

module datapath (
  input  logic        clk, reset,
  // Decode stage
  input  logic [2:0]  ImmSrcD,             // Selects type of immediate extension
  input  logic [31:0] InstrD,              // Instruction in Decode stage
  input  logic [4:0]  Rs1D, Rs2D,          // Source register indices
  // Execute stage
  input  logic [31:0] PCE,                 // PC in Execute stage
  input  logic [31:0] PCLinkE,             // PC + 4 (for jal/jalr)
  input  logic [2:0]  Funct3E,             // funct3 (selects shift direction)
  input  logic        StallE, FlushE,      // Stall, flush Execute stage
  input  logic [1:0]  ForwardAE, ForwardBE,// Forwarding mux selects
  input  logic        SubArithE,           // Subtract, arithmetic shift, or slt/sltu
  input  logic        ALUSrcAE, ALUSrcBE,  // ALU operand mux selects
  input  logic        ALUResultSrcE,       // 0 = ALUResultE, 1 = AltResultE
  input  logic [2:0]  ALUSelectE,          // ALU operation select
  input  logic        JumpE,               // Jump (jal or jalr) instruction
  input  logic        BranchSignedE,       // Branch comparison is signed
  output logic [1:0]  FlagsE,              // Comparison flags ({eq, lt})
  output logic [31:0] IEUAdrE,             // Address computed by ALU (branch/jump/mem)
  // Memory stage
  input  logic        StallM, FlushM,      // Stall, flush Memory stage
  output logic [31:0] WriteDataM,          // Store data to LSU
  // Writeback stage
  input  logic        StallW, FlushW,      // Stall, flush Writeback stage
  input  logic        RegWriteW,           // Register file write enable
  input  logic        ResultSrcW,          // 0 = IEUResultW, 1 = ReadDataW
  input  logic [31:0] ReadDataW,           // Load data from LSU
  input  logic [4:0]  RdW                  // Destination register index
);

  // Decode stage
  logic [31:0] R1D, R2D;
  logic [31:0] ImmExtD;
  // Execute stage
  logic [31:0] R1E, R2E;
  logic [31:0] ImmExtE;
  logic [31:0] ForwardedSrcAE, ForwardedSrcBE;
  logic [31:0] SrcAE, SrcBE;
  logic [31:0] ALUResultE, AltResultE, IEUResultE;
  logic [31:0] IEUAdrRawE;
  // Memory stage
  logic [31:0] IEUResultM;
  // Writeback stage
  logic [31:0] IEUResultW;
  logic [31:0] ResultW;

  // Decode stage
  regfile regf(clk, reset, RegWriteW, Rs1D, Rs2D, RdW, ResultW, R1D, R2D);
  extend  ext (.InstrD(InstrD[31:7]), .ImmSrcD, .ImmExtD);

  // Execute stage pipeline registers and logic
  flopenrc #(32) RD1EReg   (clk, reset, FlushE, ~StallE, R1D,     R1E);
  flopenrc #(32) RD2EReg   (clk, reset, FlushE, ~StallE, R2D,     R2E);
  flopenrc #(32) ImmExtEReg(clk, reset, FlushE, ~StallE, ImmExtD, ImmExtE);

  mux3 #(32) faemux(R1E, ResultW, IEUResultM, ForwardAE, ForwardedSrcAE);
  mux3 #(32) fbemux(R2E, ResultW, IEUResultM, ForwardBE, ForwardedSrcBE);
  comparator comp  (ForwardedSrcAE, ForwardedSrcBE, BranchSignedE, FlagsE);
  mux2 #(32) srcamux(ForwardedSrcAE, PCE,     ALUSrcAE, SrcAE);
  mux2 #(32) srcbmux(ForwardedSrcBE, ImmExtE, ALUSrcBE, SrcBE);
  alu        alu   (SrcAE, SrcBE, SubArithE, ALUSelectE, Funct3E, ALUResultE, IEUAdrRawE);

  // jalr clears bit 0 of the target address; jal and branch targets are always even.
  assign IEUAdrE = {IEUAdrRawE[31:1], IEUAdrRawE[0] & ~JumpE};
  mux2 #(32) altresultmux(ImmExtE,    PCLinkE,    JumpE,         AltResultE);
  mux2 #(32) ieuresultmux(ALUResultE, AltResultE, ALUResultSrcE, IEUResultE);

  // Memory stage pipeline registers
  flopenrc #(32) IEUResultMReg(clk, reset, FlushM, ~StallM, IEUResultE,     IEUResultM);
  flopenrc #(32) WriteDataMReg(clk, reset, FlushM, ~StallM, ForwardedSrcBE, WriteDataM);

  // Writeback stage pipeline register and result mux
  flopenrc #(32) IEUResultWReg(clk, reset, FlushW, ~StallW, IEUResultM, IEUResultW);
  mux2     #(32) resultmuxW   (IEUResultW, ReadDataW, ResultSrcW, ResultW);

endmodule
