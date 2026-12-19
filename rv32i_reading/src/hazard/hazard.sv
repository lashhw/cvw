// ============================================================================
// Minimal RV32I reading copy of src/hazard/hazard.sv
// Dead signals/ports removed (no TrapM, RetM, CSRWriteFenceM, BPRedirectD, LSUStallM, IFUStallF, FPU/Div)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// hazard.sv
//
// Written:  David Harris David_Harris@hmc.edu 9 January 2021
// Modified: Rose Thompson, Katherine Parry, Jarred Allen
//
// Purpose: Pipeline stall and flush control (RV32I minimal reading copy).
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

module hazard (
  input  logic BPWrongE,         // Taken branch/jump in Execute stage flushes F and D (via FlushD and FlushE)
  input  logic StructuralStallD, // Load-use or store-followed-by-load stall from Decode stage
  input  logic ExternalStall,    // External stall holds the entire pipeline
  // Stall & flush outputs
  output logic StallF, StallD, StallE, StallM, StallW,
  output logic FlushD, FlushE, FlushM, FlushW
);

  logic FlushDCause, FlushECause;
  logic StallDCause;
  logic LatestUnstalledE;

  // Flush causes:
  //   Taken branches and jumps (BPWrongE) are resolved in Execute and flush the two younger instructions in F and D (via FlushD and FlushE).
  assign FlushDCause = BPWrongE;
  assign FlushECause = BPWrongE;

  // Stall causes:
  //   Flush has priority over stall.
  assign StallDCause = StructuralStallD & ~FlushDCause;

  // A stage must stall if the next stage is stalled
  assign StallW = ExternalStall;
  assign StallM = StallW;
  assign StallE = StallM;
  assign StallD = StallDCause | StallE;
  assign StallF = StallD;

  // When D stalls while E advances, insert a bubble into E
  assign LatestUnstalledE = ~StallE & StallD;

  // Flush outputs (FlushM/FlushW are always 0 in RV32I since there are no traps/exceptions;
  // kept here to preserve the symmetric 5-stage pipeline interface.)
  assign FlushD = FlushDCause;
  assign FlushE = LatestUnstalledE | FlushECause;
  assign FlushM = 1'b0;
  assign FlushW = 1'b0;

endmodule
