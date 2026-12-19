// ============================================================================
// Minimal RV32I reading copy of src/wally/wallypipelinedsoc.sv
// Dead signals/ports removed (no uncore, AHB bus, CLINT, PLIC, GPIO, UART, SPI, PWM)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// wallypipelinedsoc.sv
//
// Written:  David Harris David_Harris@hmc.edu 6 November 2020
// Modified: Rose Thompson, Jacob Pease, Ben Bracker, Naiche Whyte-Aguayo
//
// Purpose: System on chip: core and uncore (reduced to core only for RV32I).
//
// Documentation: RISC-V System on Chip Design
//
// A component of the CORE-V-WALLY configurable RISC-V project.
// https://github.com/openhwfoundation/cvw
//
// Copyright (C) 2020-26 Harvey Mudd College & Oklahoma State University
//
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
////////////////////////////////////////////////////////////////////////////////////////////////

module wallypipelinedsoc (
  input  logic clk,
  input  logic reset_ext,       // external asynchronous reset pin
  input  logic ExternalStall,   // external debug stall
  output logic reset            // reset synchronized to clk to prevent races on release
);

  // synchronize reset to SOC clock domain
  synchronizer resetsync(.clk, .d(reset_ext), .q(reset));

  // instantiate processor and internal memories (IROM + DTIM)
  wallypipelinedcore core(.clk, .reset, .ExternalStall);

endmodule
