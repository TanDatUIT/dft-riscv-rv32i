`timescale 1ns/1ps
`default_nettype none

module mbist_top #(
    parameter integer PR_ADDR_W = 8,
    parameter integer PR_DATA_W = 16
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_bist_en,
    input  wire                  i_bist_start,
    input  wire [3:0]            i_fault_mode,

    // Functional SRAM interface
    input  wire                  i_func_ce,
    input  wire                  i_func_we,
    input  wire [PR_ADDR_W-1:0]  i_func_addr,
    input  wire [PR_DATA_W-1:0]  i_func_wdata,
    output wire [PR_DATA_W-1:0]  o_func_rdata,

    // MBIST status & diagnostic outputs
    output wire                  o_bist_done,
    output wire                  o_bist_pass,
    output wire [PR_ADDR_W-1:0]  o_fail_addr,
    output wire [2:0]            o_fail_step,
    output wire [PR_DATA_W-1:0]  o_fail_rdata,
    output wire [PR_DATA_W-1:0]  o_fail_expected,
    output wire [31:0]           o_op_count
);
    wire                 w_bist_ce, w_bist_we;
    wire [PR_ADDR_W-1:0] w_bist_addr;
    wire [PR_DATA_W-1:0] w_bist_wdata;
    wire [PR_DATA_W-1:0] w_sram_rdata;

    // BIST MUX separating Functional bus from MBIST Controller
    wire                 w_mux_ce    = i_bist_en ? w_bist_ce    : i_func_ce;
    wire                 w_mux_we    = i_bist_en ? w_bist_we    : i_func_we;
    wire [PR_ADDR_W-1:0] w_mux_addr  = i_bist_en ? w_bist_addr  : i_func_addr;
    wire [PR_DATA_W-1:0] w_mux_wdata = i_bist_en ? w_bist_wdata : i_func_wdata;

    mbist_marchc_ctrl #(
        .PR_ADDR_W (PR_ADDR_W),
        .PR_DATA_W (PR_DATA_W)
    ) u_ctrl (
        .i_clk           (i_clk),
        .i_rst_n         (i_rst_n),
        .i_bist_start    (i_bist_start),
        .o_sram_ce       (w_bist_ce),
        .o_sram_we       (w_bist_we),
        .o_sram_addr     (w_bist_addr),
        .o_sram_wdata    (w_bist_wdata),
        .i_sram_rdata    (w_sram_rdata),
        .o_bist_done     (o_bist_done),
        .o_bist_pass     (o_bist_pass),
        .o_fail_addr     (o_fail_addr),
        .o_fail_step     (o_fail_step),
        .o_fail_rdata    (o_fail_rdata),
        .o_fail_expected (o_fail_expected),
        .o_op_count      (o_op_count)
    );

    sram_fault_model #(
        .PR_ADDR_W (PR_ADDR_W),
        .PR_DATA_W (PR_DATA_W)
    ) u_sram (
        .i_clk        (i_clk),
        .i_ce         (w_mux_ce),
        .i_we         (w_mux_we),
        .i_addr       (w_mux_addr),
        .i_wdata      (w_mux_wdata),
        .i_fault_mode (i_fault_mode),
        .o_rdata      (w_sram_rdata)
    );

    assign o_func_rdata = w_sram_rdata;
endmodule

`default_nettype wire
