// ============================================================================
// Minimal RV32I reading copy of src/ieu/ieu.sv
// Dead signals/ports removed (no CSR/Priv, FPU, MDU, BMU, Zicond, Atomic, CMO, Prefetch, W64)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// ieu.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson, Katherine Parry, Kevin Kim, James Stine, Ben Bracker
//
// Purpose: Integer execution unit (RV32I minimal reading copy).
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

module ieu (
  input  logic        clk, reset,
  // Decode stage
  input  logic [31:0] InstrD,            // Instruction from IFU
  // Execute stage
  input  logic [31:0] PCE,               // PC in Execute stage
  input  logic [31:0] PCLinkE,           // PC + 4 (for jal/jalr)
  output logic        PCSrcE,            // Select next PC (1 = IEUAdrE, 0 = PC+4)
  output logic [31:0] IEUAdrE,           // Branch/jump target or memory address
  // Memory stage
  output logic [1:0]  MemRWM,            // Memory read/write control to LSU (10=load, 01=store)
  output logic [31:0] WriteDataM,        // Store data to LSU
  output logic [2:0]  Funct3M,           // Load/store width & signedness to LSU
  // Writeback stage
  input  logic [31:0] ReadDataW,         // Load read data from LSU
  // Hazard unit
  input  logic        StallE, StallM, StallW,
  input  logic        FlushE, FlushM, FlushW,
  output logic        StructuralStallD   // Load-use or store-followed-by-load stall
);

  logic [2:0] ImmSrcD;
  logic [1:0] FlagsE;
  logic       ALUSrcAE, ALUSrcBE;
  logic       ResultSrcW;
  logic       ALUResultSrcE;
  logic [2:0] ALUSelectE;
  logic [2:0] Funct3E;
  logic       SubArithE;
  logic       JumpE;
  logic       BranchSignedE;
  logic [4:0] Rs1D, Rs2D;
  logic [4:0] RdW;
  logic [1:0] ForwardAE, ForwardBE;
  logic       RegWriteW;

  controller c(
    .clk, .reset,
    .InstrD, .ImmSrcD, .StructuralStallD, .Rs1D, .Rs2D,
    .StallE, .FlushE, .FlagsE,
    .PCSrcE, .ALUSrcAE, .ALUSrcBE, .ALUResultSrcE, .ALUSelectE,
    .Funct3E, .SubArithE, .JumpE, .BranchSignedE,
    .ForwardAE, .ForwardBE,
    .StallM, .FlushM, .MemRWM, .Funct3M,
    .StallW, .FlushW, .RegWriteW, .ResultSrcW, .RdW
  );

  datapath dp(
    .clk, .reset,
    .ImmSrcD, .InstrD, .Rs1D, .Rs2D,
    .PCE, .PCLinkE, .Funct3E,
    .StallE, .FlushE, .ForwardAE, .ForwardBE,
    .SubArithE, .ALUSrcAE, .ALUSrcBE, .ALUResultSrcE, .ALUSelectE,
    .JumpE, .BranchSignedE,
    .FlagsE, .IEUAdrE,
    .StallM, .FlushM, .WriteDataM,
    .StallW, .FlushW, .RegWriteW, .ResultSrcW, .ReadDataW, .RdW
  );

endmodule
