`timescale 1ns/1ps
`default_nettype none

// Intentionally contains 4 classic Scan DRC violations:
// 1. Divided clock (FF1 clocked by FF0 output)
// 2. Internally gated async reset (FF2 reset = i_rst_n & i_mode_ok)
// 3. Unbypassed clock gating (FF3 clocked by i_clk & i_cg_en)
// 4. Cross-clock skew between FF0 and FF1/FF2 without a Lockup Latch
module drc_bad_top (
    input  wire       i_clk,
    input  wire       i_clk_skewed, // Models late clock branch (skew)
    input  wire       i_rst_n,
    input  wire       i_mode_ok,
    input  wire       i_cg_en,
    input  wire [3:0] i_data,
    input  wire       i_se,
    input  wire       i_si,
    output wire       o_so,
    output wire [3:0] o_q
);
    wire w_q0, w_q1, w_q2, w_q3;

    // Violation 1: Internally generated divided clock
    wire w_clk_div = w_q0;

    // Violation 2: Internally gated asynchronous reset
    wire w_rst_gated_n = i_rst_n & i_mode_ok;

    // Violation 3: Raw combinational clock gating without DFT test bypass
    wire w_gclk_bad = i_clk & i_cg_en;

    // FF0: normal clock
    sdff_model u_ff0 (
        .i_clk   (i_clk),
        .i_rst_n (i_rst_n),
        .i_d     (i_data[0] ^ w_q0),
        .i_si    (i_si),
        .i_se    (i_se),
        .o_q     (w_q0)
    );

    // FF1: clocked by divided clock w_clk_div (DRC fail!)
    sdff_model u_ff1 (
        .i_clk   (w_clk_div),
        .i_rst_n (i_rst_n),
        .i_d     (i_data[1]),
        .i_si    (w_q0),
        .i_se    (i_se),
        .o_q     (w_q1)
    );

    // FF2: skewed clock without lockup latch + gated async reset (DRC fail!)
    sdff_model u_ff2 (
        .i_clk   (i_clk_skewed),
        .i_rst_n (w_rst_gated_n),
        .i_d     (i_data[2]),
        .i_si    (w_q1),
        .i_se    (i_se),
        .o_q     (w_q2)
    );

    // FF3: unbypassed clock gating (DRC fail!)
    sdff_model u_ff3 (
        .i_clk   (w_gclk_bad),
        .i_rst_n (i_rst_n),
        .i_d     (i_data[3]),
        .i_si    (w_q2),
        .i_se    (i_se),
        .o_q     (w_q3)
    );

    assign o_q  = {w_q3, w_q2, w_q1, w_q0};
    assign o_so = w_q3;
endmodule

`default_nettype wire
