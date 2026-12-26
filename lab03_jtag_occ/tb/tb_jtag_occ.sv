`timescale 1ns/1ps
`default_nettype none

module tb_jtag_occ;
    // =========================================================================
    // Part A: JTAG TAP Controller signals
    // =========================================================================
    reg        reg_tck;
    reg        reg_tms;
    reg        reg_tdi;
    reg        reg_trst_n;
    reg  [7:0] reg_bsr_in;
    reg  [7:0] reg_core_out;
    wire [7:0] w_bsr_out;
    wire       w_tdo;
    wire       w_tdo_oe;
    wire [3:0] w_tap_state;
    wire [3:0] w_ir_code;

    initial reg_tck = 1'b0;
    always #10 reg_tck = ~reg_tck; // 50 MHz TCK

    jtag_tap_ctrl #(.PR_IDCODE(32'h1234_5679)) u_jtag (
        .i_tck          (reg_tck),
        .i_tms          (reg_tms),
        .i_tdi          (reg_tdi),
        .i_trst_n       (reg_trst_n),
        .i_bsr_pin_in   (reg_bsr_in),
        .i_core_pin_out (reg_core_out),
        .o_bsr_pin_out  (w_bsr_out),
        .o_tdo          (w_tdo),
        .o_tdo_oe       (w_tdo_oe),
        .o_tap_state    (w_tap_state),
        .o_ir_code      (w_ir_code)
    );

    // SVA 1: 5 consecutive TMS=1 cycles must reach TEST_LOGIC_RESET (state 0)
    property p_five_tms_resets_tap;
        @(posedge reg_tck) disable iff (!reg_trst_n)
        (reg_tms [*5]) |=> (w_tap_state == 4'd0);
    endproperty
    assert_five_tms_reset: assert property (p_five_tms_resets_tap)
        else $error("[SVA FAIL] 5x TMS=1 did not reach TEST_LOGIC_RESET!");

    // Track all 16 TAP states visited (16/16 FSM state coverage check)
    reg [15:0] reg_states_visited;
    always @(posedge reg_tck or negedge reg_trst_n) begin
        if (!reg_trst_n)
            reg_states_visited <= 16'h0001; // state 0 visited on reset
        else
            reg_states_visited[w_tap_state] <= 1'b1;
    end

    task automatic jtag_tick(input logic tms_v, input logic tdi_v);
        begin
            @(negedge reg_tck);
            reg_tms = tms_v;
            reg_tdi = tdi_v;
            @(posedge reg_tck);
        end
    endtask

    task automatic jtag_reset_via_tms();
        begin
            repeat (5) jtag_tick(1'b1, 1'b0);
            jtag_tick(1'b0, 1'b0); // -> RUN_TEST_IDLE
        end
    endtask

    task automatic jtag_load_ir(input logic [3:0] ir_val, input bit visit_pause);
        integer i;
        begin
            jtag_tick(1'b1, 1'b0); // SELECT_DR_SCAN
            jtag_tick(1'b1, 1'b0); // SELECT_IR_SCAN
            jtag_tick(1'b0, 1'b0); // CAPTURE_IR
            jtag_tick(1'b0, 1'b0); // SHIFT_IR
            for (i = 0; i < 4; i = i + 1)
                jtag_tick((i == 3) ? 1'b1 : 1'b0, ir_val[i]); // exits to EXIT1_IR
            if (visit_pause) begin
                jtag_tick(1'b0, 1'b0); // PAUSE_IR
                jtag_tick(1'b1, 1'b0); // EXIT2_IR
            end
            jtag_tick(1'b1, 1'b0); // UPDATE_IR
            jtag_tick(1'b0, 1'b0); // RUN_TEST_IDLE
            #1;
        end
    endtask

    task automatic jtag_shift_dr(
        input  integer      nbits,
        input  logic [31:0] din,
        input  bit          visit_pause,
        output logic [31:0] dout
    );
        integer i;
        begin
            dout = 32'h0;
            jtag_tick(1'b1, 1'b0); // SELECT_DR_SCAN
            jtag_tick(1'b0, 1'b0); // CAPTURE_DR
            jtag_tick(1'b0, 1'b0); // SHIFT_DR
            for (i = 0; i < nbits; i = i + 1) begin
                @(negedge reg_tck);
                reg_tms = (i == nbits - 1) ? 1'b1 : 1'b0;
                reg_tdi = din[i];
                #1;
                dout[i] = w_tdo;
                @(posedge reg_tck);
            end
            if (visit_pause) begin
                jtag_tick(1'b0, 1'b0); // PAUSE_DR
                jtag_tick(1'b1, 1'b0); // EXIT2_DR
            end
            jtag_tick(1'b1, 1'b0); // UPDATE_DR
            jtag_tick(1'b0, 1'b0); // RUN_TEST_IDLE
            #1;
        end
    endtask

    // =========================================================================
    // Part B: OCC (At-Speed LOC) signals
    // =========================================================================
    reg  reg_pll_clk;
    reg  reg_ate_clk;
    reg  reg_rst_n;
    reg  reg_test_mode;
    reg  reg_se;
    reg  reg_capture_en;
    wire w_scan_clk;

    initial reg_pll_clk = 1'b0;
    always #2.5 reg_pll_clk = ~reg_pll_clk; // 200 MHz (period 5.0ns)

    initial reg_ate_clk = 1'b0;
    always #25 reg_ate_clk = ~reg_ate_clk;  // 20 MHz (period 50.0ns)

    occ_loc_ctrl u_occ (
        .i_pll_clk    (reg_pll_clk),
        .i_ate_clk    (reg_ate_clk),
        .i_rst_n      (reg_rst_n),
        .i_test_mode  (reg_test_mode),
        .i_se         (reg_se),
        .i_capture_en (reg_capture_en),
        .o_scan_clk   (w_scan_clk)
    );

    integer  cap_pulse_cnt;
    integer  glitch_cnt;
    realtime t_rise_prev, t_rise_curr, t_high_start, t_high_width, t_loc_period;
    bit      measure_cap_window;

    always @(posedge w_scan_clk) begin
        t_high_start = $realtime;
        if (measure_cap_window) begin
            // Count only fast PLL-domain pulses (skip the final slow ATE pulse if still finishing)
            t_rise_prev = t_rise_curr;
            t_rise_curr = $realtime;
            if ((t_rise_prev > 0.0) && ((t_rise_curr - t_rise_prev) < 10.0)) begin
                t_loc_period  = t_rise_curr - t_rise_prev;
                cap_pulse_cnt = cap_pulse_cnt + 1; // counts pairs + initial launch
            end
        end
    end

    // Also track total pulses emitted purely after w_ate_gclk goes strictly low
    integer pll_only_pulses;
    always @(posedge u_occ.w_pll_gclk) begin
        if (measure_cap_window)
            pll_only_pulses = pll_only_pulses + 1;
    end

    always @(negedge w_scan_clk) begin
        if (t_high_start > 0.0) begin
            t_high_width = $realtime - t_high_start;
            if (t_high_width < 2.0) begin
                $display("  [GLITCH!] Detected short pulse width = %0.2f ns at %0t", t_high_width, $realtime);
                glitch_cnt = glitch_cnt + 1;
            end
        end
    end

    logic [31:0] v_dr_out;
    integer err_cnt;

    initial begin
        err_cnt            = 0;
        glitch_cnt         = 0;
        cap_pulse_cnt      = 0;
        pll_only_pulses    = 0;
        t_high_start       = 0.0;
        t_rise_curr        = 0.0;
        t_loc_period       = 0.0;
        measure_cap_window = 1'b0;

        reg_trst_n     = 1'b0;
        reg_tms        = 1'b1;
        reg_tdi        = 1'b0;
        reg_bsr_in     = 8'hA5;
        reg_core_out   = 8'h5A;

        reg_rst_n      = 1'b0;
        reg_test_mode  = 1'b1;
        reg_se         = 1'b1;
        reg_capture_en = 1'b0;

        #40;
        reg_trst_n = 1'b1;
        reg_rst_n  = 1'b1;

        // ---------------------------------------------------------------------
        // PART A: IEEE 1149.1 JTAG TAP Controller (16/16 states + Clause 8.3 & 4.5.1)
        // ---------------------------------------------------------------------
        $display("[LAB03] === PART A: IEEE 1149.1 JTAG TAP Controller ===");
        jtag_reset_via_tms();

        // Check TDO_OE == 0 (High-Z) when idle
        if (w_tdo_oe !== 1'b0) begin
            $display("  [FAIL] TDO_OE must be 0 (High-Z) outside SHIFT states!");
            err_cnt++;
        end

        // 1. Read default IDCODE (visit PAUSE_DR/EXIT2_DR for 16/16 state coverage)
        jtag_shift_dr(32, 32'h0, 1'b1, v_dr_out);
        $display("  Read IDCODE = 0x%08h (expected 0x12345679)", v_dr_out);
        if (v_dr_out !== 32'h1234_5679) err_cnt++;

        // 2. SAMPLE/PRELOAD (Clause 8.3): preload 0x3C into BSR, chip pin MUST STAY i_core_pin_out (0x5A)!
        jtag_load_ir(4'h2, 1'b1); // also visits PAUSE_IR/EXIT2_IR
        jtag_shift_dr(8, 32'h0000_003C, 1'b0, v_dr_out);
        $display("  SAMPLE/PRELOAD captured=0x%02h (exp 0xA5), pin_out=0x%02h (exp 0x5A non-intrusive!)",
                 v_dr_out[7:0], w_bsr_out);
        if (v_dr_out[7:0] !== 8'hA5 || w_bsr_out !== 8'h5A) err_cnt++;

        // 3. Switch IR -> EXTEST: now chip pin immediately switches to preloaded 0x3C!
        jtag_load_ir(4'h3, 1'b0);
        $display("  EXTEST active -> pin_out=0x%02h (expected preloaded 0x3C)", w_bsr_out);
        if (w_bsr_out !== 8'h3C) err_cnt++;

        // 4. BYPASS: 1-bit shift chain
        jtag_load_ir(4'hF, 1'b0);
        jtag_shift_dr(4, 32'h0000_000A, 1'b0, v_dr_out);
        $display("  BYPASS shift out = 4'b%04b (expected 4'b0100: 1-cycle delay)", v_dr_out[3:0]);
        if (v_dr_out[3:0] !== 4'b0100) err_cnt++;

        // 5. Verify 16/16 TAP states visited & immediate IDCODE reload on 5x TMS=1
        repeat (5) jtag_tick(1'b1, 1'b0);
        #1;
        $display("  TAP FSM States Visited Mask = 0x%04h (expected 0xFFFF = 16/16 states) | IR after reset = 0x%0h (exp 0x1)",
                 reg_states_visited, w_ir_code);
        if (reg_states_visited !== 16'hFFFF || w_ir_code !== 4'h1) err_cnt++;

        // ---------------------------------------------------------------------
        // PART B: Hostile Back-to-Back Switch Test on Glitch-Free OCC (At-Speed LOC)
        // ---------------------------------------------------------------------
        $display("[LAB03] === PART B: Glitch-Free OCC (At-Speed LOC, Hostile 0-delay Switch!) ===");
        repeat (4) @(posedge reg_ate_clk);

        // HOSTILE TEST: Drop SE=0 AND assert capture_en=1 SIMULTANEOUSLY while ate_clk is HIGH!
        // A broken OCC would get swallowed by w_ate_gclk=1 or glitch.
        // Our negedge-interlocked OCC MUST wait for w_ate_gclk to cleanly finish LOW, then emit 2 fast pulses!
        @(posedge reg_ate_clk);
        #5; // right in the middle of ate_clk HIGH phase!
        measure_cap_window = 1'b1;
        reg_se             = 1'b0;
        reg_capture_en     = 1'b1;
        #300; // plenty of time for ATE safe-off + 2 fast PLL pulses (and NO 3rd pulse!)
        reg_capture_en     = 1'b0;
        measure_cap_window = 1'b0;

        // Return to Shift mode immediately
        reg_se = 1'b1;
        repeat (4) @(posedge reg_ate_clk);

        $display("  OCC Fast PLL Pulses = %0d (expected 2: Launch + Capture)", pll_only_pulses);
        $display("  OCC Launch->Capture Period = %0.2f ns (expected 5.00 ns = 200 MHz)", t_loc_period);
        $display("  Detected Clock Glitches = %0d (expected 0)", glitch_cnt);

        if (pll_only_pulses !== 2) err_cnt++;
        if (t_loc_period < 4.9 || t_loc_period > 5.1) err_cnt++;
        if (glitch_cnt !== 0) err_cnt++;

        if (err_cnt == 0)
            $display("\n>>> [LAB03] ALL JTAG (16/16 FSM, Clause 8.3/4.5.1) + SVA + HOSTILE OCC LOC TESTS PASSED! <<<");
        else
            $display("\n>>> [LAB03] FAILED with %0d error(s)! <<<", err_cnt);

        $finish;
    end
endmodule

`default_nettype wire
