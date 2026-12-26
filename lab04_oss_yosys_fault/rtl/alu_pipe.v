`timescale 1ns/1ps
`default_nettype none

// 8-bit Registered ALU (27 Flip-Flops) for Lab DFT-04 Open-Source DFT Flow
module alu_pipe (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [7:0] i_a,
    input  wire [7:0] i_b,
    input  wire [1:0] i_op, // 00: ADD, 01: SUB, 10: AND, 11: XOR
    output reg  [7:0] o_res,
    output reg        o_zero
);
    reg [7:0] reg_a;
    reg [7:0] reg_b;
    reg [1:0] reg_op;
    reg [7:0] w_alu;

    always @(*) begin
        case (reg_op)
            2'b00: w_alu = reg_a + reg_b;
            2'b01: w_alu = reg_a - reg_b;
            2'b10: w_alu = reg_a & reg_b;
            2'b11: w_alu = reg_a ^ reg_b;
        endcase
    end

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            reg_a  <= 8'h00;
            reg_b  <= 8'h00;
            reg_op <= 2'b00;
            o_res  <= 8'h00;
            o_zero <= 1'b1;
        end else begin
            reg_a  <= i_a;
            reg_b  <= i_b;
            reg_op <= i_op;
            o_res  <= w_alu;
            o_zero <= (w_alu == 8'h00);
        end
    end
endmodule

`default_nettype wire
