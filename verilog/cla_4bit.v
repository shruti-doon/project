// =============================================================================
// Module: cla_4bit
// Description: 4-bit Carry Lookahead Adder (CLA)
//
// Equations:
//   p[i] = a[i] ^ b[i]
//   g[i] = a[i] & b[i]
//
//   c[1] = g[0] | (p[0] & cin)
//   c[2] = g[1] | (p[1] & g[0]) | (p[1] & p[0] & cin)
//   c[3] = g[2] | (p[2] & g[1]) | (p[2] & p[1] & g[0]) | (p[2] & p[1] & p[0] & cin)
//   c[4] = g[3] | (p[3] & g[2]) | (p[3] & p[2] & g[1]) | (p[3] & p[2] & p[1] & g[0])
//               | (p[3] & p[2] & p[1] & p[0] & cin)
//
//   sum[i] = p[i] ^ c[i]
// =============================================================================

`timescale 1ns/1ps

module cla_4bit (
    input  wire [3:0] a,
    input  wire [3:0] b,
    input  wire       cin,
    output wire [3:0] sum,
    output wire       cout,
    output wire [3:0] p_out,
    output wire [3:0] g_out
);

    wire [3:0] p;
    wire [3:0] g;
    wire [4:0] c;

    // Propagate and Generate generation
    assign p = a ^ b;
    assign g = a & b;

    assign p_out = p;
    assign g_out = g;

    // Carry lookahead logic
    assign c[0] = cin;
    assign c[1] = g[0] | (p[0] & c[0]);
    assign c[2] = g[1] | (p[1] & g[0]) | (p[1] & p[0] & c[0]);
    assign c[3] = g[2] | (p[2] & g[1]) | (p[2] & p[1] & g[0]) | (p[2] & p[1] & p[0] & c[0]);
    assign c[4] = g[3] | (p[3] & g[2]) | (p[3] & p[2] & g[1]) | (p[3] & p[2] & p[1] & g[0])
                       | (p[3] & p[2] & p[1] & p[0] & c[0]);

    // Sum calculation
    assign sum = p ^ c[3:0];
    assign cout = c[4];

endmodule
