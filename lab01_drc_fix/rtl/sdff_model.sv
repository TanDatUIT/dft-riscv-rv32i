`timescale 1ns/1ps
`default_nettype none

// Muxed-D Scan Flip-Flop (behavioral model for Lab DFT-01)
module sdff_model (
    input  wire i_clk,
    input  wire i_rst_n,
    input  wire i_d,
    input  wire i_si,
    input  wire i_se,
    output reg  o_q
);
    wire w_next_d = i_se ? i_si : i_d;

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n)
            o_q <= 1'b0;
        else
            o_q <= w_next_d;
    end
endmodule

// Active-Low Lockup Latch: transparent when i_clk == 0, holds when i_clk == 1
// Prevents Hold violations on posedge-to-posedge scan paths with large clock skew
module lockup_latch_n (
    input  wire i_clk,
    input  wire i_d,
    output reg  o_q
);
    /* verilator lint_off LATCH */
    always @(*) begin
        if (!i_clk)
            o_q = i_d;
    end
    /* verilator lint_on LATCH */
endmodule

// Integrated Clock Gating (ICG) cell with DFT Test Enable (i_te)
module icg_cell (
    input  wire i_clk,
    input  wire i_en,
    input  wire i_te,
    output wire o_gclk
);
    reg reg_en_lat;

    /* verilator lint_off LATCH */
    always @(*) begin
        if (!i_clk)
            reg_en_lat = i_en | i_te;
    end
    /* verilator lint_on LATCH */

    assign o_gclk = i_clk & reg_en_lat;
endmodule

`default_nettype wire
