// =============================================================================
// fpga_cla4_top: Part I registered 4-bit CLA (Fig. 1(i)) on the RealDigital
// Urbana board (Spartan-7 XC7S50).  Uses verilog/cla_4bit.v + cla_4bit_top.v.
//
//   A      = SW[3:0]          B = SW[7:4]
//   Cin    = SW[8]            (manual), or an automatic square wave when SW[15]=1
//   SW[14] = automatic-Cin rate: 0 = ~0.75 Hz (watch LEDs), 1 = ~781 kHz (scope)
//   BTN[0] = reset (held)     clock = 100 MHz board oscillator
//
//   LED[3:0] = SUM   LED[4] = COUT   LED[8] = Cin   LED[14] = fast   LED[15] = auto
//   Display 1: A, B, -, Cin        Display 0: -, -, COUT, SUM      (hex)
//
//   PMOD A (scope):  position 1 (both columns, JA1_P/JA3_P) = Cin
//                    position 2 (both columns, JA1_N/JA3_N) = COUT
//                    JA4_P = SUM[3]    JA4_N = SUM[0]
//   Same signal on both columns of positions 1 and 2, so header orientation
//   does not matter.  Registered outputs lag Cin by two clocks (20 ns).
// =============================================================================
`timescale 1ns/1ps

module fpga_cla4_top #(
    parameter SLOW_BIT    = 26,   // 100 MHz / 2^27 = 0.75 Hz
    parameter FAST_BIT    = 6,    // 100 MHz / 2^7  = 781 kHz
    parameter REFRESH_BIT = 16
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

    // synchronise the slide switches
    reg [15:0] sw1 = 0, sw = 0;
    always @(posedge clk) begin sw1 <= SW; sw <= sw1; end

    // free-running divider for the automatic Cin square wave
    reg [SLOW_BIT:0] div = 0;
    always @(posedge clk) div <= div + 1'b1;

    wire auto_cin = sw[15];
    wire fast     = sw[14];
    wire cin      = auto_cin ? (fast ? div[FAST_BIT] : div[SLOW_BIT]) : sw[8];

    // Part I design: input DFFs -> 4-bit CLA -> output DFFs
    wire [3:0] sum;
    wire       cout;
    cla_4bit_top u_cla (
        .clk(clk), .rst_n(~BTN[0]),
        .a_in(sw[3:0]), .b_in(sw[7:4]), .cin_in(cin),
        .sum_out(sum), .cout_out(cout)
    );

    assign LED = {auto_cin, fast, 5'b0, cin, 3'b0, cout, sum};

    // display 1 = {A, B, -, Cin}, display 0 = {-, -, COUT, SUM}; digit 3 is the left one
    sevenseg8 #(.REFRESH_BIT(REFRESH_BIT)) u_disp (
        .clk(clk),
        .digits({sw[3:0], sw[7:4], 4'h0, {3'b0, cin}, 4'h0, 4'h0, {3'b0, cout}, sum}),
        .blank (8'b0010_1100),
        .dp    (8'b0),
        .d0_seg(D0_SEG), .d0_an(D0_AN), .d1_seg(D1_SEG), .d1_an(D1_AN)
    );

    assign JA1_P = cin;   assign JA3_P = cin;
    assign JA1_N = cout;  assign JA3_N = cout;
    assign JA4_P = sum[3];
    assign JA4_N = sum[0];
endmodule
