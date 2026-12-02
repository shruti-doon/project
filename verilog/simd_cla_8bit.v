// =============================================================================
// Module: simd_cla_8bit
// Description: SIMD-Reconfigurable 8-bit Carry Lookahead Adder
//              Using two 4-bit CLA instances (CLA0 and CLA1) and a carry gating cell.
//
// Modes of Operation:
//   simd_mode = 0: Single 8-bit Addition
//                  CLA0 adds a[3:0] + b[3:0] + cin.
//                  CLA1 adds a[7:4] + b[7:4] + cout_cla0.
//                  Result: sum[7:0] = a[7:0] + b[7:0] + cin, cout = cout_cla1.
//
//   simd_mode = 1: Dual 4-bit Independent Addition (SIMD)
//                  CLA0 adds a[3:0] + b[3:0] + cin (Channel 0).
//                  CLA1 adds a[7:4] + b[7:4] + 0   (Channel 1).
//                  Carry gating cell forces inter-block carry to 0.
// =============================================================================

`timescale 1ns/1ps

module simd_cla_8bit (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire       cin,
    input  wire       simd_mode,
    output wire [7:0] sum,
    output wire       cout_lo,
    output wire       cout_hi
);

    wire cout_cla0;
    wire cin_cla1;

    // Lower 4-bit CLA (CLA0)
    cla_4bit u_cla0 (
        .a(a[3:0]),
        .b(b[3:0]),
        .cin(cin),
        .sum(sum[3:0]),
        .cout(cout_cla0),
        .p_out(),
        .g_out()
    );

    // Carry-Gating Cell between CLA0 and CLA1
    carry_gating_cell u_gate (
        .cout_in(cout_cla0),
        .simd_mode(simd_mode),
        .cin_out(cin_cla1)
    );

    // Upper 4-bit CLA (CLA1)
    cla_4bit u_cla1 (
        .a(a[7:4]),
        .b(b[7:4]),
        .cin(cin_cla1),
        .sum(sum[7:4]),
        .cout(cout_hi),
        .p_out(),
        .g_out()
    );

    assign cout_lo = cout_cla0;

endmodule
