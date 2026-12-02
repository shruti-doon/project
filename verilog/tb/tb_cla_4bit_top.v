`timescale 1ns/1ps

module tb_cla_4bit_top;
    reg clk = 0;
    reg rst_n = 0;
    reg [3:0] a_in = 0;
    reg [3:0] b_in = 0;
    reg cin_in = 0;
    wire [3:0] sum_out;
    wire cout_out;

    reg [4:0] expected [0:511];
    integer n;

    always #5 clk = ~clk;

    cla_4bit_top dut (
        .clk(clk), .rst_n(rst_n), .a_in(a_in), .b_in(b_in), .cin_in(cin_in),
        .sum_out(sum_out), .cout_out(cout_out)
    );

    initial begin
        $dumpfile("tb_cla_4bit_top.vcd");
        $dumpvars(0, tb_cla_4bit_top);
    end

    initial begin
        @(negedge clk);
        rst_n = 1'b1;
        n = 0;
        for (integer c = 0; c < 2; c = c + 1)
            for (integer a = 0; a < 16; a = a + 1)
                for (integer b = 0; b < 16; b = b + 1) begin
                    a_in = a;
                    b_in = b;
                    cin_in = c;
                    expected[n] = a + b + c;
                    @(posedge clk);
                    #1;
                    if (n > 0 && {cout_out, sum_out} !== expected[n-1]) begin
                        $display("FAIL vector %0d: expected prior result %b, got %b",
                                 n-1, expected[n-1], {cout_out, sum_out});
                        $fatal(1);
                    end
                    n = n + 1;
                    @(negedge clk);
                end
        @(posedge clk);
        #1;
        if ({cout_out, sum_out} !== expected[511]) begin
            $display("FAIL final pipeline result: expected %b, got %b",
                     expected[511], {cout_out, sum_out});
            $fatal(1);
        end
        $display("PASS: registered CLA pipeline checked for all 512 vectors");
        $finish;
    end
endmodule
