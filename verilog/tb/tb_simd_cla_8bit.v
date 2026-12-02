// =============================================================================
// Testbench: tb_simd_cla_8bit
// Verifies both modes:
//   Mode 0: 8-bit unified adder
//   Mode 1: Dual 4-bit independent SIMD adder
// =============================================================================

`timescale 1ns/1ps

module tb_simd_cla_8bit;

    reg  [7:0] a;
    reg  [7:0] b;
    reg        cin;
    reg        simd_mode;
    wire [7:0] sum;
    wire       cout_lo;
    wire       cout_hi;

    simd_cla_8bit dut (
        .a(a),
        .b(b),
        .cin(cin),
        .simd_mode(simd_mode),
        .sum(sum),
        .cout_lo(cout_lo),
        .cout_hi(cout_hi)
    );

    integer errors;
    wire [8:0] exp_8bit;
    wire [4:0] exp_ch0, exp_ch1;

    assign exp_8bit = a + b + cin;
    assign exp_ch0  = a[3:0] + b[3:0] + cin;
    assign exp_ch1  = a[7:4] + b[7:4]; // cin is gated to 0 in SIMD dual 4-bit mode

    initial begin
        $dumpfile("tb_simd_cla_8bit.vcd");
        $dumpvars(0, tb_simd_cla_8bit);

        errors = 0;
        $display("=================================================================");
        $display("   TESTBENCH: SIMD-RECONFIGURABLE 8-BIT ADDER");
        $display("=================================================================");

        // -------------------------------------------------------------
        // Mode 0: 8-bit Unified Addition Tests
        // -------------------------------------------------------------
        simd_mode = 0;
        $display("\n--- Testing SIMD_MODE = 0 (Unified 8-bit Addition) ---");

        // Test 1: Simple addition
        a = 8'h12; b = 8'h34; cin = 0; #10;
        if ({cout_hi, sum} !== exp_8bit) begin
            $display("[FAIL] Mode 0: %h + %h + %b != %h (got %h)", a, b, cin, exp_8bit, {cout_hi, sum});
            errors = errors + 1;
        end else $display("[PASS] %h + %h + %b = %h (cout=%b)", a, b, cin, sum, cout_hi);

        // Test 2: Addition with cin=1
        a = 8'h55; b = 8'hAA; cin = 1; #10;
        if ({cout_hi, sum} !== exp_8bit) begin
            $display("[FAIL] Mode 0: %h + %h + %b != %h (got %h)", a, b, cin, exp_8bit, {cout_hi, sum});
            errors = errors + 1;
        end else $display("[PASS] %h + %h + %b = %h (cout=%b)", a, b, cin, sum, cout_hi);

        // Test 3: Carry propagation across nibbles (0x0F + 0x01 = 0x10)
        a = 8'h0F; b = 8'h01; cin = 0; #10;
        if ({cout_hi, sum} !== exp_8bit) begin
            $display("[FAIL] Mode 0: %h + %h + %b != %h (got %h)", a, b, cin, exp_8bit, {cout_hi, sum});
            errors = errors + 1;
        end else $display("[PASS] %h + %h + %b = %h (Inter-block carry propagated!)", a, b, cin, sum);

        // Test 4: Full carry chain (0xFF + 0x00 + cin=1 => 0x100)
        a = 8'hFF; b = 8'h00; cin = 1; #10;
        if ({cout_hi, sum} !== exp_8bit) begin
            $display("[FAIL] Mode 0: %h + %h + %b != %h (got %h)", a, b, cin, exp_8bit, {cout_hi, sum});
            errors = errors + 1;
        end else $display("[PASS] %h + %h + %b = %h (cout=%b, full chain)", a, b, cin, sum, cout_hi);

        // Test 5: Max overflow (0xFF + 0xFF + 1 = 0x1FF)
        a = 8'hFF; b = 8'hFF; cin = 1; #10;
        if ({cout_hi, sum} !== exp_8bit) begin
            $display("[FAIL] Mode 0: %h + %h + %b != %h (got %h)", a, b, cin, exp_8bit, {cout_hi, sum});
            errors = errors + 1;
        end else $display("[PASS] %h + %h + %b = %h (cout=%b)", a, b, cin, sum, cout_hi);

        // -------------------------------------------------------------
        // Mode 1: Dual 4-bit SIMD Tests (Carry Gating Activated)
        // -------------------------------------------------------------
        simd_mode = 1;
        $display("\n--- Testing SIMD_MODE = 1 (Dual 4-bit Independent SIMD) ---");

        // Test 6: Check carry isolation across nibbles (0x0F + 0x01)
        // In 8-bit mode, this was 0x10.
        // In SIMD mode: Ch0: 0xF + 0x1 = 0x0 (cout_lo=1). Ch1: 0x0 + 0x0 = 0x0. Total sum = 0x00!
        a = 8'h0F; b = 8'h01; cin = 0; #10;
        if ({cout_lo, sum[3:0]} !== exp_ch0 || {cout_hi, sum[7:4]} !== exp_ch1) begin
            $display("[FAIL] Mode 1: Carry not blocked! sum=%h cout_lo=%b", sum, cout_lo);
            errors = errors + 1;
        end else $display("[PASS] Carry Isolation: a=%h b=%h => sum=%h cout_lo=%b cout_hi=%b (Carry isolated!)",
                          a, b, sum, cout_lo, cout_hi);

        // Test 7: Independent channel addition
        // Ch0: 7 + 8 + 0 = 15 (0xF, cout_lo=0)
        // Ch1: 9 + 4 = 13 (0xD, cout_hi=0)
        a = {4'h9, 4'h7}; b = {4'h4, 4'h8}; cin = 0; #10;
        if ({cout_lo, sum[3:0]} !== exp_ch0 || {cout_hi, sum[7:4]} !== exp_ch1) begin
            $display("[FAIL] Mode 1: %h + %h failed", a, b);
            errors = errors + 1;
        end else $display("[PASS] Dual 4-bit: Ch1(9+4)=%h, Ch0(7+8)=%h => sum=%h", sum[7:4], sum[3:0], sum);

        // Test 8: Overflow in both channels independently
        // Ch0: 0xF + 0x2 = 0x1 (cout_lo=1)
        // Ch1: 0xE + 0x3 = 0x1 (cout_hi=1)
        a = {4'hE, 4'hF}; b = {4'h3, 4'h2}; cin = 0; #10;
        if ({cout_lo, sum[3:0]} !== exp_ch0 || {cout_hi, sum[7:4]} !== exp_ch1) begin
            $display("[FAIL] Mode 1 overflow test failed");
            errors = errors + 1;
        end else $display("[PASS] Dual Overflow: Ch1(E+3)=%h (cout1=%b), Ch0(F+2)=%h (cout0=%b)",
                          sum[7:4], cout_hi, sum[3:0], cout_lo);

        $display("\n=================================================================");
        if (errors == 0) begin
            $display("   ALL SIMD-RECONFIGURABLE ADDER TESTS PASSED SUCCESSFULLY!   ");
        end else begin
            $display("   TESTS FAILED WITH %0d ERRORS!   ", errors);
        end
        $display("=================================================================\n");
        $finish;
    end

endmodule
