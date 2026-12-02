// =============================================================================
// btn_toggle: debounced push-button (active HIGH on Urbana).
// The button is synchronised, then sampled once per 2^SAMPLE_BIT clocks
// (about 1.3 ms at 100 MHz), which removes contact bounce.
//   level  : debounced button level (1 while held)
//   toggle : flips on every press
// =============================================================================
`timescale 1ns/1ps

module btn_toggle #(
    parameter SAMPLE_BIT = 17
)(
    input  wire clk,
    input  wire btn,
    output reg  level  = 1'b0,
    output reg  toggle = 1'b0
);
    reg s1 = 1'b0, s2 = 1'b0;
    reg [SAMPLE_BIT:0] cnt = 0;
    reg cnt_prev = 1'b0;
    always @(posedge clk) begin
        s1       <= btn;
        s2       <= s1;
        cnt      <= cnt + 1'b1;
        cnt_prev <= cnt[SAMPLE_BIT];
        if (cnt[SAMPLE_BIT] ^ cnt_prev) begin   // one sample per period
            if (s2 & ~level) toggle <= ~toggle; // rising edge of debounced level
            level <= s2;
        end
    end
endmodule
