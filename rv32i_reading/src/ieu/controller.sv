// ============================================================================
// Minimal RV32I reading copy of src/ieu/controller.sv
// Dead signals/ports removed (no CSR/Priv, FPU, MDU, BMU, Zicond, Atomic, CMO, Prefetch, W64)
// ControlsD compacted from 24 bits to 14 live RV32I bits
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// controller.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu, Kevin Kim kekim@hmc.edu 9 January 2021
// Modified: Rose Thompson, James Stine, Ben Bracker, Katherine Parry, Shreya Sanghai, Madeleine Masser-Frye, Alec Vercruysse
//
// Purpose: Integer decoder and control pipeline (RV32I minimal reading copy).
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

module controller (
  input  logic        clk, reset,
  // Decode stage
  input  logic [31:0] InstrD,                  // Instruction in Decode stage
  output logic [2:0]  ImmSrcD,                 // Type of immediate extension
  output logic        StructuralStallD,        // Load-use or store-followed-by-load stall
  output logic [4:0]  Rs1D, Rs2D,              // Source register indices in Decode
  // Execute stage
  input  logic        StallE, FlushE,          // Stall, flush Execute stage
  input  logic [1:0]  FlagsE,                  // Comparison flags ({eq, lt})
  output logic        PCSrcE,                  // Select next PC (1 = branch/jump target)
  output logic        ALUSrcAE, ALUSrcBE,      // ALU operand mux selects
  output logic        ALUResultSrcE,           // 0 = ALUResult, 1 = AltResult (Imm or PC+4)
  output logic [2:0]  ALUSelectE,              // ALU operation select
  output logic [2:0]  Funct3E,                 // Instruction funct3 in Execute
  output logic        SubArithE,               // Subtract, arithmetic shift, or slt/sltu
  output logic        JumpE,                   // jal or jalr in Execute
  output logic        BranchSignedE,           // Signed comparison for branch
  output logic [1:0]  ForwardAE, ForwardBE,    // Forwarding mux selects
  // Memory stage
  input  logic        StallM, FlushM,          // Stall, flush Memory stage
  output logic [1:0]  MemRWM,                  // 10 = load, 01 = store
  output logic [2:0]  Funct3M,                 // Load/store width & signedness
  // Writeback stage
  input  logic        StallW, FlushW,          // Stall, flush Writeback stage
  output logic        RegWriteW,               // Register file write enable
  output logic        ResultSrcW,              // 0 = IEUResultW, 1 = ReadDataW (load)
  output logic [4:0]  RdW                      // Destination register in Writeback
);

  // Extracted instruction fields
  logic [6:0]  OpD;
  logic [2:0]  Funct3D;
  logic [6:0]  Funct7D;
  logic [4:0]  RdD;

  // Main decoder output (14 live RV32I bits):
  //   RegWrite(1)_ImmSrc(3)_ALUSrcA(1)_ALUSrcB(1)_MemRW(2)_ResultSrc(1)_Branch(1)_ALUOp(1)_Jump(1)_ALUResultSrc(1)_Illegal(1)
  logic [13:0] ControlsD;
  logic        IllegalBaseInstrD;
  logic        unused;

  // Decode stage control signals
  logic        RegWriteD;
  logic [1:0]  MemRWD;
  logic        ResultSrcD;
  logic        BranchD, JumpD;
  logic        ALUOpD;
  logic        ALUSrcAD, ALUSrcBD;
  logic        ALUResultSrcD;
  logic        subD, sraD, sltD, sltuD;
  logic        SubArithD;
  logic [2:0]  ALUSelectD;

  // Execute stage control signals
  logic        RegWriteE;
  logic [1:0]  MemRWE;
  logic        ResultSrcE;
  logic        BranchE;
  logic        eqE, ltE;
  logic        BranchFlagE, BranchTakenE;
  logic [4:0]  Rs1E, Rs2E, RdE;

  // Memory stage control signals
  logic        RegWriteM;
  logic        ResultSrcM;
  logic [4:0]  RdM;

  // Hazard detection signals
  logic        MatchDE;
  logic        LoadStallD, StoreStallD;

  // Extract fields
  assign OpD     = InstrD[6:0];
  assign Funct3D = InstrD[14:12];
  assign Funct7D = InstrD[31:25];
  assign Rs1D    = InstrD[19:15];
  assign Rs2D    = InstrD[24:20];
  assign RdD     = InstrD[11:7];

  // Main Instruction Decoder
  always_comb begin
    ControlsD = 14'b0_000_00_00_0_0_0_0_0_1; // default: Illegal instruction
    case (OpD)
      //           RegWrite_ImmSrc_ALUSrc(A_B)_MemRW_ResultSrc_Branch_ALUOp_Jump_ALUResultSrc_Illegal
      7'b0000011:     ControlsD = 14'b1_000_01_10_1_0_0_0_0_0; // loads (lb/lh/lw/lbu/lhu)
      7'b0001111:     ControlsD = 14'b0_000_00_00_0_0_0_0_0_0; // fence treated as nop
      7'b0010011:     ControlsD = 14'b1_000_01_00_0_0_1_0_0_0; // I-type ALU
      7'b0010111:     ControlsD = 14'b1_100_11_00_0_0_0_0_0_0; // auipc
      7'b0100011:     ControlsD = 14'b0_001_01_01_0_0_0_0_0_0; // stores (sb/sh/sw)
      7'b0110011: if (~Funct7D[0])
                      ControlsD = 14'b1_000_00_00_0_0_1_0_0_0; // R-type ALU (excludes M-ext Funct7[0]=1)
      7'b0110111:     ControlsD = 14'b1_100_01_00_0_0_0_0_1_0; // lui
      7'b1100011:     ControlsD = 14'b0_010_11_00_0_1_0_0_0_0; // branches
      7'b1100111:     ControlsD = 14'b1_000_01_00_0_0_0_1_1_0; // jalr
      7'b1101111:     ControlsD = 14'b1_011_11_00_0_0_0_1_1_0; // jal
      default:        ControlsD = 14'b0_000_00_00_0_0_0_0_0_1; // illegal
    endcase
  end

  // In RV32I without C or F extensions, IllegalIEUFPUInstrD == IllegalBaseInstrD.
  // Squash control signals if the instruction is illegal.
  assign IllegalBaseInstrD = ControlsD[0];
  assign {RegWriteD, ImmSrcD, ALUSrcAD, ALUSrcBD, MemRWD,
          ResultSrcD, BranchD, ALUOpD, JumpD, ALUResultSrcD, unused} = IllegalBaseInstrD ? '0 : ControlsD;

  // ALU Decoding is lazy, only using Funct7[5] to distinguish add/sub and srl/sra
  assign sltD       = (Funct3D == 3'b010);
  assign sltuD      = (Funct3D == 3'b011);
  assign subD       = (Funct3D == 3'b000 & Funct7D[5] & OpD[5]); // OpD[5] distinguishes sub from addi
  assign sraD       = (Funct3D == 3'b101 & Funct7D[5]);
  assign SubArithD  = ALUOpD & (subD | sraD | sltD | sltuD);
  assign ALUSelectD = ALUOpD ? Funct3D : 3'b000; // add for address generation when ALUOpD = 0

  // Execute stage pipeline control register
  flopenrc #(16) controlregE(
    clk, reset, FlushE, ~StallE,
    {ALUSelectD, RegWriteD, ResultSrcD, MemRWD, JumpD, BranchD, ALUSrcAD, ALUSrcBD, ALUResultSrcD, Funct3D, SubArithD},
    {ALUSelectE, RegWriteE, ResultSrcE, MemRWE, JumpE, BranchE, ALUSrcAE, ALUSrcBE, ALUResultSrcE, Funct3E, SubArithE}
  );
  flopenrc #(5) Rs1EReg(clk, reset, FlushE, ~StallE, Rs1D, Rs1E);
  flopenrc #(5) Rs2EReg(clk, reset, FlushE, ~StallE, Rs2D, Rs2E);
  flopenrc #(5) RdEReg (clk, reset, FlushE, ~StallE, RdD,  RdE);

  // Branch resolution in Execute stage
  // Comparator handles signed/unsigned branches using BranchSignedE, outputting {eq, lt}.
  assign BranchSignedE = (~(Funct3E[2:1] == 2'b11) & BranchE); // bltu/bgeu (Funct3 = 11x) are unsigned
  assign {eqE, ltE}    = FlagsE;
  mux2 #(1) branchflagmux(eqE, ltE, Funct3E[2], BranchFlagE);  // Funct3[2]: 0=beq/bne, 1=blt/bge/bltu/bgeu
  assign BranchTakenE  = BranchFlagE ^ Funct3E[0];             // Funct3[0] inverts flag for bne/bge/bgeu
  assign PCSrcE        = JumpE | (BranchE & BranchTakenE);

  // Memory stage pipeline control register
  flopenrc #(7) controlregM(
    clk, reset, FlushM, ~StallM,
    {RegWriteE, ResultSrcE, MemRWE, Funct3E},
    {RegWriteM, ResultSrcM, MemRWM, Funct3M}
  );
  flopenrc #(5) RdMReg(clk, reset, FlushM, ~StallM, RdE, RdM);

  // Writeback stage pipeline control register
  flopenrc #(2) controlregW(
    clk, reset, FlushW, ~StallW,
    {RegWriteM, ResultSrcM},
    {RegWriteW, ResultSrcW}
  );
  flopenrc #(5) RdWReg(clk, reset, FlushW, ~StallW, RdM, RdW);

  // Forwarding logic: 10 forwards IEUResultM from Memory stage, 01 forwards ResultW from Writeback stage
  always_comb begin
    ForwardAE = 2'b00;
    ForwardBE = 2'b00;
    if (Rs1E != 5'b0)
      if      ((Rs1E == RdM) & RegWriteM) ForwardAE = 2'b10;
      else if ((Rs1E == RdW) & RegWriteW) ForwardAE = 2'b01;

    if (Rs2E != 5'b0)
      if      ((Rs2E == RdM) & RegWriteM) ForwardBE = 2'b10;
      else if ((Rs2E == RdW) & RegWriteW) ForwardBE = 2'b01;
  end

  // Structural/data hazard stalls detected in Decode stage
  assign MatchDE          = ((Rs1D == RdE) | (Rs2D == RdE)) & (RdE != 5'b0);
  assign LoadStallD       = MemRWE[1] & MatchDE;         // Load-use hazard (load result arrives in W)
  assign StoreStallD      = MemRWD[1] & MemRWE[0];       // Store followed by load (single-port DTIM)
  assign StructuralStallD = LoadStallD | StoreStallD;

endmodule
