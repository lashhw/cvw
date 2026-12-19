// ============================================================================
// Minimal RV32I reading copy of src/ieu/alu.sv
// Dead signals/ports removed (no BMU, Zicond, Zk*, W64, pass-through aliases)
// For human reading only — not standalone simulation/synthesis
// ============================================================================

///////////////////////////////////////////
// alu.sv
//
// Written:  David Harris David_Harris@hmc.edu, Sarah Harris Sarah.Harris@unlv.edu, Kevin Kim kekim@hmc.edu 9 January 2021
// Modified: James Stine
//
// Purpose: Integer ALU (RV32I minimal reading copy).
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

module alu (
  input  logic [31:0] A, B,        // Operands
  input  logic        SubArith,    // Subtraction, arithmetic shift, or slt/sltu
  input  logic [2:0]  ALUSelect,   // ALU mux select signal
  input  logic [2:0]  Funct3,      // Funct3[2] selects right vs left shift
  output logic [31:0] ALUResult,   // ALU result
  output logic [31:0] Sum          // Sum of operands (address / branch target)
);

  logic [31:0] CondInvB, Shift;
  logic        Carry, Neg;
  logic        LT, LTU;
  logic        Asign, Bsign;

  // Adder / subtractor
  assign CondInvB     = SubArith ? ~B : B;
  assign {Carry, Sum} = A + CondInvB + {31'b0, SubArith};

  // Shifter
  shifter sh(.A, .Amt(B[4:0]), .Right(Funct3[2]), .SubArith, .Y(Shift));

  // Condition flags from subtraction Sum = A - B
  // LT = Neg ^ Overflow, where Overflow = (Asign ^ Bsign) & (Asign ^ Neg)
  assign Neg   = Sum[31];
  assign Asign = A[31];
  assign Bsign = B[31];
  assign LT    = (Asign & ~Bsign) | (Asign & Neg) | (~Bsign & Neg);
  assign LTU   = ~Carry;

  // Select appropriate ALU result
  always_comb
    case (ALUSelect)
      3'b000: ALUResult = Sum;           // add or sub (including address generation)
      3'b001: ALUResult = Shift;         // sll
      3'b010: ALUResult = {31'b0, LT};   // slt
      3'b011: ALUResult = {31'b0, LTU};  // sltu
      3'b100: ALUResult = A ^ B;         // xor
      3'b101: ALUResult = Shift;         // srl or sra
      3'b110: ALUResult = A | B;         // or
      3'b111: ALUResult = A & B;         // and
    endcase

endmodule
