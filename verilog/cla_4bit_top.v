// =============================================================================
// Module: cla_4bit_top
// Description: Fully Registered 4-bit CLA Adder conforming to Fig. 1(i) of spec
//              Inputs a, b, cin are registered on clock rising edge.
//              Outputs sum and cout are registered on clock rising edge.
// =============================================================================

`timescale 1ns/1ps

module cla_4bit_top (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [3:0] a_in,
    input  wire [3:0] b_in,
    input  wire       cin_in,
    output reg  [3:0] sum_out,
    output reg        cout_out
);

    // Input registers
    reg [3:0] a_reg;
    reg [3:0] b_reg;
    reg       cin_reg;

    // Combinational core signals
    wire [3:0] sum_comb;
    wire       cout_comb;

    // Input DFFs
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            a_reg   <= 4'b0000;
            b_reg   <= 4'b0000;
            cin_reg <= 1'b0;
        end else begin
            a_reg   <= a_in;
            b_reg   <= b_in;
            cin_reg <= cin_in;
        end
    end

    // CLA Adder combinational core
    cla_4bit u_cla4 (
        .a(a_reg),
        .b(b_reg),
        .cin(cin_reg),
        .sum(sum_comb),
        .cout(cout_comb),
        .p_out(),
        .g_out()
    );

    // Output DFFs
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum_out  <= 4'b0000;
            cout_out <= 1'b0;
        end else begin
            sum_out  <= sum_comb;
            cout_out <= cout_comb;
        end
    end

endmodule
