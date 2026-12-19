// ============================================================================
// Minimal RV32I reading copy of src/ifu/ifu.sv
// Dead signals/ports removed (no I$, AHB bus, MMU/TLB, PMP, BPred/ICPred, Zca/spill, CSR/Trap)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// ifu.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson, Thomas Fleming, Jarred Allen, Kip Macsai-Goren, Shreya Sanghai, Ben Bracker, Jordan Carlin
//
// Purpose: Instruction fetch unit (RV32I minimal reading copy).
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2021-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module ifu (
  input  logic        clk, reset,
  input  logic        StallF, StallD, StallE,
  input  logic        FlushD,
  input  logic        PCSrcE,     // Execution stage branch/jump is taken
  input  logic [31:0] IEUAdrE,    // Branch/jump target address from ALU
  output logic [31:0] InstrD,     // Instruction in Decode stage
  output logic [31:0] PCE,        // Instruction address in Execute stage
  output logic [31:0] PCLinkE,    // PCE + 4 (return address for jal/jalr)
  output logic        BPWrongE    // Branch/jump redirect requests flush of F & D
);

  localparam [31:0] nop = 32'h00000013; // addi x0, x0, 0

  logic [31:0] PCNextF;      // Next PCF (selected from PC+4, IEUAdrE, or RESET_VECTOR)
  logic [31:0] PC1NextF;     // PC+4 or branch/jump target
  logic [31:2] PCPlus4F;     // PCF[31:2] + 1
  logic [31:0] PCPlus2or4F;  // PCF + 4 (no compressed instructions in RV32I)
  logic [31:0] PCF;          // Fetch stage PC
  logic [31:0] PCD;          // Decode stage PC
  logic        IROMce;       // IROM chip enable
  logic [31:0] IROMInstrF;   // Instruction read from IROM

  // Instruction ROM (synchronous read using PCNextF so Instr arrives in Decode on next posedge)
  assign IROMce = ~StallD | reset;
  irom irom(.clk, .ce(IROMce), .Adr(PCNextF), .IROMInstrF);

  // Flush D inserts a NOP instead of clearing to 0
  flopenl #(32) AlignedInstrRawDFlop(clk, reset | FlushD, ~StallD, IROMInstrF, nop, InstrD);

  // Next PC logic
  assign PCPlus4F    = PCF[31:2] + 30'd1;
  assign PCPlus2or4F = {PCPlus4F, PCF[1:0]};
  mux2 #(32) pcmux1(.d0(PCPlus2or4F), .d1(IEUAdrE), .s(PCSrcE), .y(PC1NextF));
  mux2 #(32) pcresetmux({PC1NextF[31:1], 1'b0}, 32'h80000000, reset, PCNextF);
  flopen #(32) pcreg(clk, ~StallF | reset, PCNextF, PCF);

  // Without a branch predictor (always predict not-taken), every taken branch/jump flushes F & D
  assign BPWrongE = PCSrcE;

  // PC pipeline registers (F -> D -> E)
  flopenrc #(32) PCDReg(clk, reset, FlushD, ~StallD, PCF, PCD);
  flopenr  #(32) PCEReg(clk, reset, ~StallE, PCD, PCE);
  assign PCLinkE = PCE + 32'd4;

endmodule
