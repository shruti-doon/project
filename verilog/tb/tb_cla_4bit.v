// =============================================================================
// Testbench: tb_cla_4bit
// Exhaustive verification of all 2^9 = 512 input combinations for 4-bit CLA.
// =============================================================================

`timescale 1ns/1ps

module tb_cla_4bit;

    reg [3:0] a;
    reg [3:0] b;
    reg       cin;
    wire [3:0] sum;
    wire      cout;

    cla_4bit dut (
        .a(a),
        .b(b),
        .cin(cin),
        .sum(sum),
        .cout(cout),
        .p_out(),
        .g_out()
    );

    integer i, j, k;
    integer errors;
    wire [4:0] expected;

    assign expected = a + b + cin;

    initial begin
        $dumpfile("tb_cla_4bit.vcd");
        $dumpvars(0, tb_cla_4bit);

        errors = 0;
        $display("-----------------------------------------------------------------");
        $display("Starting Exhaustive Verification of 4-bit CLA (512 Vectors)...");
        $display("-----------------------------------------------------------------");

        for (k = 0; k < 2; k = k + 1) begin
            for (i = 0; i < 16; i = i + 1) begin
                for (j = 0; j < 16; j = j + 1) begin
                    a = i;
                    b = j;
                    cin = k;
                    #1;
                    if ({cout, sum} !== expected) begin
                        $display("[ERROR] a=%b b=%b cin=%b | Exp: %b Got: %b",
                                 a, b, cin, expected, {cout, sum});
                        errors = errors + 1;
                    end
                end
            end
        end

        if (errors == 0) begin
            $display("[SUCCESS] All 512 test vectors passed with ZERO errors!");
        end else begin
            $display("[FAIL] %0d errors encountered during testing.", errors);
        end
        $display("-----------------------------------------------------------------\n");
        $finish;
    end

endmodule
