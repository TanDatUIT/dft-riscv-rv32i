`timescale 1ns/1ps
`default_nettype none

// DFT-Clean version fixing all 4 Scan DRC violations:
// 1. Test Clock MUX bypasses internally generated clock in test_mode
// 2. Test Reset MUX bypasses internally gated reset in test_mode
// 3. Proper ICG cell with TE = i_se ONLY (NOT i_test_mode! Keeps cg_en testable
//    during Capture phase and avoids Capture IR-drop peak power)
// 4. Optional Active-Low Lockup Latch (PR_USE_LOCKUP=1) before skewed FF2
//    Set PR_USE_LOCKUP=0 in TB to observe pure +2ns skew Hold double-shift failure!
module drc_good_top #(
    parameter bit PR_USE_LOCKUP = 1'b1
) (
    input  wire       i_clk,
    input  wire       i_clk_skewed,
    input  wire       i_rst_n,
    input  wire       i_mode_ok,
    input  wire       i_cg_en,
    input  wire [3:0] i_data,
    input  wire       i_test_mode,
    input  wire       i_se,
    input  wire       i_si,
    output wire       o_so,
    output wire [3:0] o_q
);
    wire w_q0, w_q1, w_q1_to_ff2, w_q2, w_q3;

    // Fix 1: Test Clock MUX for divided clock (in ASIC PnR use dedicated CKMX cell)
    wire w_clk_div_mux = i_test_mode ? i_clk : w_q0;

    // Fix 2: Test Reset Bypass for gated async reset
    wire w_rst_mux_n   = i_test_mode ? i_rst_n : (i_rst_n & i_mode_ok);

    // Fix 3: Industry-standard ICG test bypass: TE = i_se ONLY!
    // During Shift (SE=1): clock forced ON. During Capture (SE=0, TM=1): cg_en still tested!
    wire w_gclk_good;
    icg_cell u_icg (
        .i_clk  (i_clk),
        .i_en   (i_cg_en),
        .i_te   (i_se),
        .o_gclk (w_gclk_good)
    );

    // FF0: standard scan FF
    sdff_model u_ff0 (
        .i_clk   (i_clk),
        .i_rst_n (i_rst_n),
        .i_d     (i_data[0] ^ w_q0),
        .i_si    (i_si),
        .i_se    (i_se),
        .o_q     (w_q0)
    );

    // FF1: clocked by Test Clock MUX
    sdff_model u_ff1 (
        .i_clk   (w_clk_div_mux),
        .i_rst_n (i_rst_n),
        .i_d     (i_data[1]),
        .i_si    (w_q0),
        .i_se    (i_se),
        .o_q     (w_q1)
    );

    // Fix 4: Active-Low Lockup Latch between FF1 (early clk) and FF2 (skewed +2ns clk)
    // Alternative in PnR without Lockup Latch: reorder chain late-clk FF2 BEFORE early-clk FF1!
    generate
        if (PR_USE_LOCKUP) begin : g_lockup
            lockup_latch_n u_lockup (
                .i_clk (w_clk_div_mux),
                .i_d   (w_q1),
                .o_q   (w_q1_to_ff2)
            );
        end else begin : g_no_lockup
            assign w_q1_to_ff2 = w_q1;
        end
    endgenerate

    // FF2: receives lockup-protected scan data + bypassed reset
    sdff_model u_ff2 (
        .i_clk   (i_clk_skewed),
        .i_rst_n (w_rst_mux_n),
        .i_d     (i_data[2]),
        .i_si    (w_q1_to_ff2),
        .i_se    (i_se),
        .o_q     (w_q2)
    );

    // FF3: clocked by DFT-safe ICG
    sdff_model u_ff3 (
        .i_clk   (w_gclk_good),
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
