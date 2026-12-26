`timescale 1ns/1ps
`default_nettype none

module tb_drc_scan;
    reg        reg_clk;
    wire       w_clk_skewed;
    reg        reg_rst_n;
    reg        reg_mode_ok;
    reg        reg_cg_en;
    reg  [3:0] reg_data;
    reg        reg_test_mode;
    reg        reg_se;
    reg        reg_si;

    wire       w_so_bad, w_so_nolock, w_so_good;
    wire [3:0] w_q_bad,  w_q_nolock,  w_q_good;

    // 100 MHz clock (period = 10ns)
    initial reg_clk = 1'b0;
    always #5 reg_clk = ~reg_clk;

    // Model +2ns clock skew on FF2 clock branch (causes Hold double-shift without Lockup Latch)
    assign #2 w_clk_skewed = reg_clk;

    // 1. Original BAD DUT (all 4 DRC violations)
    drc_bad_top u_bad (
        .i_clk        (reg_clk),
        .i_clk_skewed (w_clk_skewed),
        .i_rst_n      (reg_rst_n),
        .i_mode_ok    (reg_mode_ok),
        .i_cg_en      (reg_cg_en),
        .i_data       (reg_data),
        .i_se         (reg_se),
        .i_si         (reg_si),
        .o_so         (w_so_bad),
        .o_q          (w_q_bad)
    );

    // 2. Clock/Reset/ICG fixed BUT NO Lockup Latch (isolates pure +2ns Hold shoot-through!)
    drc_good_top #(.PR_USE_LOCKUP(1'b0)) u_no_lockup (
        .i_clk        (reg_clk),
        .i_clk_skewed (w_clk_skewed),
        .i_rst_n      (reg_rst_n),
        .i_mode_ok    (reg_mode_ok),
        .i_cg_en      (reg_cg_en),
        .i_data       (reg_data),
        .i_test_mode  (reg_test_mode),
        .i_se         (reg_se),
        .i_si         (reg_si),
        .o_so         (w_so_nolock),
        .o_q          (w_q_nolock)
    );

    // 3. Full DFT-Clean GOOD DUT (with Active-Low Lockup Latch + ICG.TE = SE)
    drc_good_top #(.PR_USE_LOCKUP(1'b1)) u_good (
        .i_clk        (reg_clk),
        .i_clk_skewed (w_clk_skewed),
        .i_rst_n      (reg_rst_n),
        .i_mode_ok    (reg_mode_ok),
        .i_cg_en      (reg_cg_en),
        .i_data       (reg_data),
        .i_test_mode  (reg_test_mode),
        .i_se         (reg_se),
        .i_si         (reg_si),
        .o_so         (w_so_good),
        .o_q          (w_q_good)
    );

    integer err_cnt;

    task automatic run_scan_flush(
        input  [7:0] pattern,
        output [7:0] obs_bad,
        output [7:0] obs_nolock,
        output [7:0] obs_good
    );
        integer i;
        begin
            reg_test_mode = 1'b1;
            reg_se        = 1'b1;
            reg_mode_ok   = 1'b0;
            reg_cg_en     = 1'b0;

            for (i = 0; i < 8; i = i + 1) begin
                @(negedge reg_clk);
                reg_si = pattern[i];
                @(posedge reg_clk);
                #3;
                obs_bad[i]    = w_so_bad;
                obs_nolock[i] = w_so_nolock;
                obs_good[i]   = w_so_good;
            end
        end
    endtask

    reg [7:0] v_obs_bad, v_obs_nolock, v_obs_good;
    reg [3:0] v_expected_out;
    reg       v_q3_before;

    initial begin
        err_cnt       = 0;
        reg_rst_n     = 1'b0;
        reg_mode_ok   = 1'b1;
        reg_cg_en     = 1'b1;
        reg_data      = 4'b0000;
        reg_test_mode = 1'b0;
        reg_se        = 1'b0;
        reg_si        = 1'b0;

        repeat (2) @(posedge reg_clk);
        @(negedge reg_clk);
        reg_rst_n = 1'b1;

        // ---------------------------------------------------------------------
        // TEST 1A & 1B: Scan Flush comparing BAD vs NO_LOCKUP (Hold double-shift) vs GOOD
        // ---------------------------------------------------------------------
        $display("[LAB01] === TEST 1A: Full DRC violations (BAD) vs Lockup-Fixed (GOOD) ===");
        $display("[LAB01] === TEST 1B: Isolated +2ns Clock Skew Hold Shoot-Through (NO_LOCKUP vs GOOD) ===");
        run_scan_flush(8'b0101_1010, v_obs_bad, v_obs_nolock, v_obs_good);

        // 4-FF chain: pattern[0..3] = 4'b1010 must appear at cycles 3..6 (obs[6:3])
        // Without Lockup Latch, FF2 shoots through in the SAME cycle as FF1 -> chain acts like 3 FFs!
        v_expected_out = 4'b1010;
        $display("  Expected  o_so[6:3] = %b", v_expected_out);
        $display("  BAD       o_so[6:3] = %b (FAIL: divided clk + gated rst + unbypassed ICG)", v_obs_bad[6:3]);
        $display("  NO_LOCKUP o_so[6:3] = %b (FAIL: +2ns skew Hold double-shift -> 1-bit early!)", v_obs_nolock[6:3]);
        $display("  GOOD      o_so[6:3] = %b (PASS: 100%% clean with Active-Low Lockup Latch)", v_obs_good[6:3]);

        if (v_obs_bad[6:3] === v_expected_out) begin
            $display("  [FAIL] BAD DUT unexpectedly passed!");
            err_cnt = err_cnt + 1;
        end
        if (v_obs_nolock[6:3] === v_expected_out) begin
            $display("  [FAIL] NO_LOCKUP DUT did not exhibit expected Hold double-shift!");
            err_cnt = err_cnt + 1;
        end else begin
            $display("  [OK]   NO_LOCKUP confirmed Hold shoot-through (pattern shifted 1 cycle early: obs[5:2]=%b)", v_obs_nolock[5:2]);
        end
        if (v_obs_good[6:3] !== v_expected_out) begin
            $display("  [FAIL] GOOD DUT mismatch!");
            err_cnt = err_cnt + 1;
        end else begin
            $display("  [PASS] GOOD DUT scan shift 100%% clean!");
        end

        // ---------------------------------------------------------------------
        // TEST 2: Verify ICG.TE = SE (NOT test_mode): during Capture (TM=1, SE=0),
        //         turning cg_en=0 MUST keep FF3 clock gated (preserves cg_en testability!)
        // ---------------------------------------------------------------------
        $display("[LAB01] === TEST 2: ICG Capture-Phase Testability Check (TM=1, SE=0, cg_en=0) ===");
        @(negedge reg_clk);
        reg_test_mode = 1'b1;
        reg_se        = 1'b0;
        reg_cg_en     = 1'b0;
        v_q3_before   = w_q_good[3];
        reg_data      = {~v_q3_before, 3'b101}; // Try to flip FF3 while cg_en=0
        @(posedge reg_clk);
        #3;
        if (w_q_good[3] !== v_q3_before) begin
            $display("  [FAIL] FF3 updated despite cg_en=0 during Capture! (TE wrongly tied to test_mode?)");
            err_cnt = err_cnt + 1;
        end else begin
            $display("  [PASS] ICG stayed gated during Capture (cg_en=0) -> functional cg_en logic remains testable!");
        end

        // ---------------------------------------------------------------------
        // TEST 3: Functional Mode Equivalence (BAD vs GOOD with TM=0, SE=0)
        // ---------------------------------------------------------------------
        $display("[LAB01] === TEST 3: Functional Mode Equivalence (BAD vs GOOD) ===");
        @(negedge reg_clk);
        reg_rst_n     = 1'b0;
        reg_test_mode = 1'b0;
        reg_se        = 1'b0;
        reg_mode_ok   = 1'b1;
        reg_cg_en     = 1'b1;
        repeat (2) @(posedge reg_clk);
        @(negedge reg_clk);
        reg_rst_n     = 1'b1;

        repeat (8) begin
            @(negedge reg_clk);
            reg_data = reg_data + 4'd3;
            @(posedge reg_clk);
            #3;
            if (w_q_bad !== w_q_good) begin
                $display("  [FAIL] Functional mismatch! BAD=%b GOOD=%b", w_q_bad, w_q_good);
                err_cnt = err_cnt + 1;
            end
        end

        if (err_cnt == 0)
            $display("\n>>> [LAB01] ALL TESTS PASSED! (0 errors) <<<");
        else
            $display("\n>>> [LAB01] FAILED with %0d error(s)! <<<", err_cnt);

        $finish;
    end
endmodule

`default_nettype wire
