// =============================================================================
// Module: carry_gating_cell
// Description: Gating cell between CLA0 Cout and CLA1 Cin for SIMD operation.
//
// Truth Table:
//   simd_mode = 0 (8-bit mode):      cin_out = cout_in
//   simd_mode = 1 (dual 4-bit mode): cin_out = 1'b0 (breaks inter-block carry)
//
// Logic equation:
//   cin_out = cout_in & (~simd_mode)
// Transistor level: three static CMOS NAND2 gates
// (spice/subcircuits/carry_gating_cell.sp, magic/cells/carry_gating_cell.mag).
// =============================================================================

`timescale 1ns/1ps

module carry_gating_cell (
    input  wire cout_in,
    input  wire simd_mode,
    output wire cin_out
);

    assign cin_out = cout_in & (~simd_mode);

endmodule
