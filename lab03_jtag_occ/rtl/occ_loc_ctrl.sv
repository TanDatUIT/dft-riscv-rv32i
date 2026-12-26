`timescale 1ns/1ps
`default_nettype none

// =============================================================================
// Module      : occ_loc_ctrl
// Description : Industry-grade Glitch-Free On-Chip Clock Controller (OCC) for LOC
//               - Mutual exclusion feedback taken AFTER negedge clock-gating FF
//                 (reg_ate_en_neg / reg_pll_en_neg), guaranteeing the old clock
//                 is strictly LOW before the new clock domain can enable!
//               - 2-stage CDC synchronizers on every cross-domain status bit
//               - Functional mode (i_test_mode=0): passes i_pll_clk
//               - Shift mode (i_test_mode=1, i_se=1): passes slow i_ate_clk
//               - Capture mode (i_test_mode=1, i_se=0, i_capture_en=1):
//                 waits until ATE clock is strictly off, then emits EXACTLY 2
//                 fast i_pll_clk pulses (Launch + Capture) with 0 glitches!
// =============================================================================
module occ_loc_ctrl (
    input  wire i_pll_clk,    // Fast functional clock (e.g., 200 MHz)
    input  wire i_ate_clk,    // Slow ATE shift clock (e.g., 20 MHz)
    input  wire i_rst_n,
    input  wire i_test_mode,
    input  wire i_se,
    input  wire i_capture_en,
    output wire o_scan_clk
);
    // Negative-edge clock-gate enable registers (strictly represent active gated clocks)
    reg reg_ate_en_neg;
    reg reg_pll_en_neg;

    // -------------------------------------------------------------------------
    // Domain A: ATE Clock Domain (controls slow Shift clock)
    // -------------------------------------------------------------------------
    reg reg_ate_tm_s1,   reg_ate_tm_s2;
    reg reg_ate_se_s1,   reg_ate_se_s2;
    reg reg_ate_pllo_s1, reg_ate_pllo_s2; // Synchronized reg_pll_en_neg

    always @(posedge i_ate_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            reg_ate_tm_s1   <= 1'b0; reg_ate_tm_s2   <= 1'b0;
            reg_ate_se_s1   <= 1'b0; reg_ate_se_s2   <= 1'b0;
            reg_ate_pllo_s1 <= 1'b0; reg_ate_pllo_s2 <= 1'b0;
        end else begin
            reg_ate_tm_s1   <= i_test_mode;
            reg_ate_tm_s2   <= reg_ate_tm_s1;
            reg_ate_se_s1   <= i_se;
            reg_ate_se_s2   <= reg_ate_se_s1;
            reg_ate_pllo_s1 <= reg_pll_en_neg;
            reg_ate_pllo_s2 <= reg_ate_pllo_s1;
        end
    end

    wire w_ate_enable = reg_ate_tm_s2 & reg_ate_se_s2 & (~reg_ate_pllo_s2);

    // Update gate enable strictly on negedge i_ate_clk -> glitch-free & safe feedback
    always @(negedge i_ate_clk or negedge i_rst_n) begin
        if (!i_rst_n)
            reg_ate_en_neg <= 1'b0;
        else
            reg_ate_en_neg <= w_ate_enable;
    end

    // -------------------------------------------------------------------------
    // Domain B: PLL Clock Domain (Functional clock & 2-pulse At-Speed LOC)
    // -------------------------------------------------------------------------
    reg       reg_pll_tm_s1,   reg_pll_tm_s2;
    reg       reg_pll_se_s1,   reg_pll_se_s2;
    reg       reg_pll_cap_s1,  reg_pll_cap_s2;
    reg       reg_pll_ateo_s1, reg_pll_ateo_s2; // Synchronized reg_ate_en_neg
    reg [1:0] reg_loc_sr;

    wire w_pll_cap_active = reg_pll_tm_s2 & (~reg_pll_se_s2) & reg_pll_cap_s2 & (~reg_pll_ateo_s2);
    wire w_pll_fun_active = (~reg_pll_tm_s2) & (~reg_pll_ateo_s2);

    always @(posedge i_pll_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            reg_pll_tm_s1   <= 1'b0; reg_pll_tm_s2   <= 1'b0;
            reg_pll_se_s1   <= 1'b0; reg_pll_se_s2   <= 1'b0;
            reg_pll_cap_s1  <= 1'b0; reg_pll_cap_s2  <= 1'b0;
            reg_pll_ateo_s1 <= 1'b0; reg_pll_ateo_s2 <= 1'b0;
            reg_loc_sr      <= 2'b00;
        end else begin
            reg_pll_tm_s1   <= i_test_mode;
            reg_pll_tm_s2   <= reg_pll_tm_s1;
            reg_pll_se_s1   <= i_se;
            reg_pll_se_s2   <= reg_pll_se_s1;
            reg_pll_cap_s1  <= i_capture_en;
            reg_pll_cap_s2  <= reg_pll_cap_s1;
            reg_pll_ateo_s1 <= reg_ate_en_neg;
            reg_pll_ateo_s2 <= reg_pll_ateo_s1;

            if (!w_pll_cap_active) begin
                reg_loc_sr <= 2'b11; // Armed for exactly 2 LOC pulses once ATE is strictly off
            end else begin
                reg_loc_sr <= {1'b0, reg_loc_sr[1]};
            end
        end
    end

    wire w_pll_enable = w_pll_fun_active | (w_pll_cap_active & reg_loc_sr[0]);

    // Update gate enable strictly on negedge i_pll_clk -> glitch-free & safe feedback
    always @(negedge i_pll_clk or negedge i_rst_n) begin
        if (!i_rst_n)
            reg_pll_en_neg <= 1'b0;
        else
            reg_pll_en_neg <= w_pll_enable;
    end

    wire w_ate_gclk = i_ate_clk & reg_ate_en_neg;
    wire w_pll_gclk = i_pll_clk & reg_pll_en_neg;

    assign o_scan_clk = w_pll_gclk | w_ate_gclk;
endmodule

`default_nettype wire
