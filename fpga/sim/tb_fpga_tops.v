// Functional check of the FPGA wrappers with shrunk counters (iverilog).
`timescale 1ns/1ps
module tb_fpga_tops;
    reg clk = 0; always #5 clk = ~clk;
    reg [15:0] sw_c = 0, sw_s = 0;
    reg [3:0]  btn_c = 0, btn_s = 0;
    wire [15:0] led_c, led_s;
    wire [7:0] s0c, s1c, s0s, s1s; wire [3:0] a0c, a1c, a0s, a1s;
    wire c1p, c1n, c3p, c3n, c4p, c4n, s1p, s1n, s3p, s3n, s4p, s4n;
    integer errors = 0, k, a, b, c;
    reg [4:0] lo, hi;

    fpga_cla4_top #(.SLOW_BIT(8), .FAST_BIT(3), .REFRESH_BIT(2)) dut_c (
        .CLK_100MHZ(clk), .SW(sw_c), .BTN(btn_c), .LED(led_c),
        .D0_SEG(s0c), .D0_AN(a0c), .D1_SEG(s1c), .D1_AN(a1c),
        .JA1_P(c1p), .JA1_N(c1n), .JA3_P(c3p), .JA3_N(c3n), .JA4_P(c4p), .JA4_N(c4n));
    fpga_simd_top #(.SLOW_BIT(8), .FAST_BIT(3), .REFRESH_BIT(2), .SAMPLE_BIT(2)) dut_s (
        .CLK_100MHZ(clk), .SW(sw_s), .BTN(btn_s), .LED(led_s),
        .D0_SEG(s0s), .D0_AN(a0s), .D1_SEG(s1s), .D1_AN(a1s),
        .JA1_P(s1p), .JA1_N(s1n), .JA3_P(s3p), .JA3_N(s3n), .JA4_P(s4p), .JA4_N(s4n));

    task check(input cond, input [8*48-1:0] msg); begin
        if (!cond) begin errors = errors + 1; $display("FAIL: %0s", msg); end
    end endtask
    task press(input integer i); begin
        btn_s[i] = 1; repeat (40) @(posedge clk); btn_s[i] = 0; repeat (40) @(posedge clk);
    end endtask

    // only one digit per display may be enabled (active low) at any time
    reg [3:0] e0, e1;   // active-high digit enables
    always @(posedge clk) if ($time > 200) begin
        e0 = ~a0c; e1 = ~a1s;
        if ((e0 & (e0 - 4'd1)) != 4'd0 || (e1 & (e1 - 4'd1)) != 4'd0) begin
            errors = errors + 1; $display("FAIL: more than one digit enabled");
        end
    end

    initial begin
        // ---------------- Part I wrapper: manual sweep -----------------
        btn_c[0] = 1; repeat (5) @(posedge clk); btn_c[0] = 0;
        for (c = 0; c < 2; c = c + 1) for (a = 0; a < 16; a = a + 3) for (b = 0; b < 16; b = b + 5) begin
            sw_c = {7'b0, c[0], b[3:0], a[3:0]};
            repeat (6) @(posedge clk);
            check({led_c[4], led_c[3:0]} == a + b + c, "cla4 manual sum");
            check(c1n == led_c[4] && c3n == led_c[4], "cla4 PMOD cout");
        end
        // automatic fast Cin, A=F B=0: COUT follows Cin two clocks later, SUM = ~Cin
        sw_c = {1'b1, 1'b1, 6'b0, 4'h0, 4'hF};
        repeat (40) @(posedge clk);
        for (k = 0; k < 64; k = k + 1) begin
            @(posedge clk); #1;
            check(c1p == c3p, "cla4 Cin mirrored");
            check(led_c[4] == ~led_c[0], "cla4 auto: cout = ~s0");
        end
        $display("Part I wrapper checked");

        // ---------------- Part II wrapper ------------------------------
        repeat (20) @(posedge clk);
        for (k = 0; k < 2; k = k + 1) begin            // k = SIMD mode
            for (a = 0; a < 256; a = a + 37) for (b = 0; b < 256; b = b + 53) for (c = 0; c < 2; c = c + 1) begin
                sw_s = {b[7:0], a[7:0]}; btn_s[0] = c[0];
                repeat (40) @(posedge clk);
                if (k == 0)
                    check({led_s[9], led_s[7:0]} == a + b + c && led_s[8] == (((a & 15) + (b & 15) + c) >> 4), "simd mode0");
                else begin
                    lo = (a & 15) + (b & 15) + c;   // low lane, 5 bits
                    hi = (a >> 4) + (b >> 4);       // high lane, carry-in forced to 0
                    check(led_s[7:0] == {hi[3:0], lo[3:0]} && led_s[8] == lo[4] && led_s[9] == hi[4], "simd mode1");
                end
            end
            btn_s[0] = 0;
            check(led_s[15] == k, "simd mode LED");
            press(1);                                   // toggle SIMD_MODE
        end
        // scope demo: A=0F B=00, automatic fast Cin
        // the loop above pressed BTN1 twice, so SIMD_MODE is back to 0
        sw_s = 16'h000F; press(2); press(3);            // auto on, fast on
        check(led_s[13] && led_s[14] && !led_s[15], "simd auto/fast/mode0 LEDs");
        repeat (40) @(posedge clk);
        for (k = 0; k < 64; k = k + 1) begin @(posedge clk); #1; check(s1n == ~led_s[0], "mode0: S4 = ~S0 (follows Cin)"); end
        press(1);                                       // mode 1
        repeat (40) @(posedge clk);
        for (k = 0; k < 64; k = k + 1) begin @(posedge clk); #1; check(s1n == 0 && s4n == ~led_s[0], "mode1: S4=0, cout_lo follows Cin"); end
        $display("Part II wrapper checked");
        if (errors == 0) $display("PASS: FPGA wrappers"); else $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
