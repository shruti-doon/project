// =============================================================================
// sevenseg8: drives both 4-digit seven-segment displays of the Urbana board.
// Segments and anodes are active LOW (Urbana reference manual / XDC).
// Segment bit order (XDC): [0]=CA(a) [1]=CB(b) ... [6]=CG(g) [7]=CDP(dp).
// digits[4k+3:4k]      -> display 0, digit k (D0_AN[k])
// digits[16+4k+3:16+4k] -> display 1, digit k (D1_AN[k])
// blank[k] / blank[4+k] turns that digit off; dp[...] lights its decimal point.
// The two displays are scanned in parallel; each digit is on 1/4 of the time.
// =============================================================================
`timescale 1ns/1ps

module sevenseg8 #(
    parameter REFRESH_BIT = 16          // 100 MHz / 2^16 = 1.5 kHz digit rate
)(
    input  wire        clk,
    input  wire [31:0] digits,
    input  wire [7:0]  blank,
    input  wire [7:0]  dp,
    output reg  [7:0]  d0_seg,
    output reg  [3:0]  d0_an,
    output reg  [7:0]  d1_seg,
    output reg  [3:0]  d1_an
);
    reg [REFRESH_BIT+1:0] cnt = 0;
    always @(posedge clk) cnt <= cnt + 1'b1;
    wire [1:0] sel = cnt[REFRESH_BIT+1:REFRESH_BIT];

    // gfedcba, active high
    function [6:0] hex2seg(input [3:0] h);
        case (h)
            4'h0: hex2seg = 7'h3F; 4'h1: hex2seg = 7'h06; 4'h2: hex2seg = 7'h5B; 4'h3: hex2seg = 7'h4F;
            4'h4: hex2seg = 7'h66; 4'h5: hex2seg = 7'h6D; 4'h6: hex2seg = 7'h7D; 4'h7: hex2seg = 7'h07;
            4'h8: hex2seg = 7'h7F; 4'h9: hex2seg = 7'h6F; 4'hA: hex2seg = 7'h77; 4'hB: hex2seg = 7'h7C;
            4'hC: hex2seg = 7'h39; 4'hD: hex2seg = 7'h5E; 4'hE: hex2seg = 7'h79; default: hex2seg = 7'h71;
        endcase
    endfunction

    wire [3:0] h0 = digits[4*sel +: 4];
    wire [3:0] h1 = digits[16 + 4*sel +: 4];

    always @(posedge clk) begin
        d0_seg <= ~{dp[sel],     hex2seg(h0)};
        d1_seg <= ~{dp[4 + sel], hex2seg(h1)};
        d0_an  <= blank[sel]     ? 4'b1111 : ~(4'b0001 << sel);
        d1_an  <= blank[4 + sel] ? 4'b1111 : ~(4'b0001 << sel);
    end
endmodule
