// ============================================================================
// Minimal RV32I reading copy of src/wally/wallypipelinedcore.sv
// Dead signals/ports removed (no CSR/Priv, Trap/Ret, FPU, MDU, AHB, Cache, MMU, BPred, Atomic)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// wallypipelinedcore.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson, Katherine Parry, Ben Bracker, Thomas Fleming, Kip Macsai-Goren, Lucio
//
// Purpose: Five-stage pipelined RISC-V core (RV32I minimal reading copy).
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

module wallypipelinedcore (
  input  logic clk, reset,
  input  logic ExternalStall
);

  // Pipeline stall and flush controls
  logic        StallF, StallD, StallE, StallM, StallW;
  logic        FlushD, FlushE, FlushM, FlushW;
  logic        StructuralStallD;
  logic        BPWrongE;

  // IFU <-> IEU interface
  logic [31:0] InstrD;
  logic [31:0] PCE, PCLinkE;
  logic        PCSrcE;
  logic [31:0] IEUAdrE;

  // IEU <-> LSU interface
  logic [1:0]  MemRWM;
  logic [2:0]  Funct3M;
  logic [31:0] WriteDataM;
  logic [31:0] ReadDataW;

  // Instruction Fetch Unit: PC, IROM, F/D/E PC & instruction pipeline registers
  ifu ifu(
    .clk, .reset,
    .StallF, .StallD, .StallE, .FlushD,
    .PCSrcE, .IEUAdrE,
    .InstrD, .PCE, .PCLinkE,
    .BPWrongE
  );

  // Integer Execution Unit: integer register file, datapath, controller, forwarding & stall detection
  ieu ieu(
    .clk, .reset,
    // Decode
    .InstrD,
    // Execute
    .PCE, .PCLinkE, .PCSrcE, .IEUAdrE,
    // Memory
    .MemRWM, .WriteDataM, .Funct3M,
    // Writeback
    .ReadDataW,
    // Hazards
    .StallE, .StallM, .StallW, .FlushE, .FlushM, .FlushW,
    .StructuralStallD
  );

  // Load/Store Unit: DTIM, subword load/store alignment & byte masking
  lsu lsu(
    .clk, .reset,
    .StallM, .FlushM, .StallW, .FlushW,
    .MemRWM, .Funct3M,
    .IEUAdrE, .WriteDataM, .ReadDataW
  );

  // Global stall and flush control
  hazard hzu(
    .BPWrongE, .StructuralStallD, .ExternalStall,
    .StallF, .StallD, .StallE, .StallM, .StallW,
    .FlushD, .FlushE, .FlushM, .FlushW
  );

endmodule
