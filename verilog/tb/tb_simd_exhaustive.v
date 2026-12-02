`timescale 1ns/1ps

module tb_simd_exhaustive;
    reg [7:0] a, b;
    reg cin, simd_mode;
    wire [7:0] sum;
    wire cout_lo, cout_hi;
    reg [8:0] expected_8;
    reg [4:0] expected_lo, expected_hi;
    integer ai, bi, ci, mode;

    simd_cla_8bit dut (
        .a(a), .b(b), .cin(cin), .simd_mode(simd_mode), .sum(sum),
        .cout_lo(cout_lo), .cout_hi(cout_hi)
    );

    initial begin
        for (mode = 0; mode < 2; mode = mode + 1)
            for (ci = 0; ci < 2; ci = ci + 1)
                for (ai = 0; ai < 256; ai = ai + 1)
                    for (bi = 0; bi < 256; bi = bi + 1) begin
                        a = ai;
                        b = bi;
                        cin = ci;
                        simd_mode = mode;
                        #1;
                        expected_8 = {1'b0, a} + {1'b0, b} + cin;
                        expected_lo = {1'b0, a[3:0]} + {1'b0, b[3:0]} + cin;
                        expected_hi = {1'b0, a[7:4]} + {1'b0, b[7:4]};
                        if (!simd_mode) begin
                            if ({cout_hi, sum} !== expected_8 || cout_lo !== expected_lo[4]) begin
                                $display("FAIL 8-bit mode a=%h b=%h cin=%b", a, b, cin);
                                $fatal(1);
                            end
                        end else if ({cout_lo, sum[3:0]} !== expected_lo ||
                                     {cout_hi, sum[7:4]} !== expected_hi) begin
                            $display("FAIL SIMD mode a=%h b=%h cin=%b", a, b, cin);
                            $fatal(1);
                        end
                    end
        $display("PASS: all 262144 SIMD-adder input/mode combinations");
        $finish;
    end
endmodule
