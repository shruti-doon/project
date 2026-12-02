// =============================================================================
// fpga_simd_top: Part II SIMD-reconfigurable 8-bit adder on the RealDigital
// Urbana board.  Uses verilog/cla_4bit.v, carry_gating_cell.v, simd_cla_8bit.v.
// Inputs and outputs are registered at 100 MHz (same style as Part I).
//
//   A = SW[7:0]      B = SW[15:8]
//   BTN[0] = Cin (held = 1) when automatic Cin is off
//   BTN[1] = toggle SIMD_MODE (0 = one 8-bit add, 1 = two 4-bit adds)
//   BTN[2] = toggle automatic Cin square wave
//   BTN[3] = toggle automatic-Cin rate (slow ~0.75 Hz for LEDs / fast ~781 kHz for scope)
//
//   LED[7:0] = SUM  LED[8] = COUT_LO  LED[9] = COUT_HI
//   LED[12] = Cin   LED[13] = auto Cin   LED[14] = fast   LED[15] = SIMD_MODE
//   Display 1: A (2 hex digits), B (2 hex digits)
//   Display 0: COUT_HI, COUT_LO, SUM (2 hex digits); decimal points lit in SIMD mode
//
//   PMOD A (scope):  position 1 (both columns, JA1_P/JA3_P) = Cin
//                    position 2 (both columns, JA1_N/JA3_N) = SUM[4]
//                    JA4_P = SUM[7]    JA4_N = COUT_LO
//   Demo: A=0F, B=00, automatic fast Cin.  Mode 0: SUM[4] follows Cin (the carry
//   crosses into the upper nibble).  Mode 1: SUM[4] stays 0 (carry isolated)
//   while COUT_LO follows Cin.
// =============================================================================
`timescale 1ns/1ps

module fpga_simd_top #(
    parameter SLOW_BIT    = 26,
    parameter FAST_BIT    = 6,
    parameter REFRESH_BIT = 16,
    parameter SAMPLE_BIT  = 17
)(
    input  wire        CLK_100MHZ,
    input  wire [15:0] SW,
    input  wire [3:0]  BTN,
    output wire [15:0] LED,
    output wire [7:0]  D0_SEG,
    output wire [3:0]  D0_AN,
    output wire [7:0]  D1_SEG,
    output wire [3:0]  D1_AN,
    output wire        JA1_P, JA1_N, JA3_P, JA3_N, JA4_P, JA4_N
);
    wire clk = CLK_100MHZ;

    reg [15:0] sw1 = 0, sw = 0;
    always @(posedge clk) begin sw1 <= SW; sw <= sw1; end

    wire cin_btn, simd_mode, auto_cin, fast, unused1, unused2, unused3;
    btn_toggle #(.SAMPLE_BIT(SAMPLE_BIT)) u_b0 (.clk(clk), .btn(BTN[0]), .level(cin_btn), .toggle(unused1));
    btn_toggle #(.SAMPLE_BIT(SAMPLE_BIT)) u_b1 (.clk(clk), .btn(BTN[1]), .level(unused2),  .toggle(simd_mode));
    btn_toggle #(.SAMPLE_BIT(SAMPLE_BIT)) u_b2 (.clk(clk), .btn(BTN[2]), .level(unused3),  .toggle(auto_cin));
    btn_toggle #(.SAMPLE_BIT(SAMPLE_BIT)) u_b3 (.clk(clk), .btn(BTN[3]), .level(),         .toggle(fast));

    reg [SLOW_BIT:0] div = 0;
    always @(posedge clk) div <= div + 1'b1;
    wire cin = auto_cin ? (fast ? div[FAST_BIT] : div[SLOW_BIT]) : cin_btn;

    // input registers -> SIMD adder -> output registers
    reg  [7:0] a_r = 0, b_r = 0;
    reg        cin_r = 0, mode_r = 0;
    always @(posedge clk) begin a_r <= sw[7:0]; b_r <= sw[15:8]; cin_r <= cin; mode_r <= simd_mode; end

    wire [7:0] sum_c;
    wire       cout_lo_c, cout_hi_c;
    simd_cla_8bit u_simd (
        .a(a_r), .b(b_r), .cin(cin_r), .simd_mode(mode_r),
        .sum(sum_c), .cout_lo(cout_lo_c), .cout_hi(cout_hi_c)
    );

    reg [7:0] sum = 0;
    reg       cout_lo = 0, cout_hi = 0;
    always @(posedge clk) begin sum <= sum_c; cout_lo <= cout_lo_c; cout_hi <= cout_hi_c; end

    assign LED = {simd_mode, fast, auto_cin, cin, 2'b0, cout_hi, cout_lo, sum};

    sevenseg8 #(.REFRESH_BIT(REFRESH_BIT)) u_disp (
        .clk(clk),
        .digits({sw[7:4], sw[3:0], sw[15:12], sw[11:8], {3'b0, cout_hi}, {3'b0, cout_lo}, sum[7:4], sum[3:0]}),
        .blank (8'b0),
        .dp    ({4'b0, {4{simd_mode}}}),
        .d0_seg(D0_SEG), .d0_an(D0_AN), .d1_seg(D1_SEG), .d1_an(D1_AN)
    );

    assign JA1_P = cin;     assign JA3_P = cin;
    assign JA1_N = sum[4];  assign JA3_N = sum[4];
    assign JA4_P = sum[7];
    assign JA4_N = cout_lo;
endmodule
