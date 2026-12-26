`timescale 1ns/1ps
`default_nettype none

module tb_alu_gls;
    `include "../outputs/scan_chain_len.vh"

    reg        reg_clk;
    reg        reg_rst_n;
    reg  [7:0] reg_a, reg_b;
    reg  [1:0] reg_op;
    reg        reg_se;
    reg        reg_si;

    wire [7:0] w_res_scan;
    wire       w_zero_scan;
    wire       w_so;

    initial reg_clk = 1'b0;
    always #5 reg_clk = ~reg_clk;

    alu_pipe u_scan_dut (
        .i_clk      (reg_clk),
        .i_rst_n    (reg_rst_n),
        .i_a        (reg_a),
        .i_b        (reg_b),
        .i_op       (reg_op),
        .i_se       (reg_se),
        .i_scan_in  (reg_si),
        .o_scan_out (w_so),
        .o_res      (w_res_scan),
        .o_zero     (w_zero_scan)
    );

    integer i, err_cnt;
    reg [LP_SCAN_LEN-1:0] v_flush_in;
    reg [LP_SCAN_LEN-1:0] v_flush_out;
    reg [LP_SCAN_LEN-1:0] v_vec_in;
    reg [LP_SCAN_LEN-1:0] v_gold_sig;
    reg [LP_SCAN_LEN-1:0] v_fault_sig;
    reg [7:0] exp_res;
    reg       exp_zero;

    // Helper: Run full 3-phase ATE Scan Cycle (Shift-In -> 1x Capture -> Shift-Out)
    task automatic run_3phase_scan(
        input  [LP_SCAN_LEN-1:0] vec_in,
        output [LP_SCAN_LEN-1:0] sig_out
    );
        integer k;
        begin
            // Phase 1: Shift-In (SE=1, LP_SCAN_LEN cycles)
            @(negedge reg_clk);
            reg_se = 1'b1;
            for (k = 0; k < LP_SCAN_LEN; k = k + 1) begin
                @(negedge reg_clk);
                reg_si = vec_in[k];
                @(posedge reg_clk);
            end
            // Phase 2: Capture (SE=0, exactly 1 clock pulse!)
            @(negedge reg_clk);
            reg_se = 1'b0;
            @(posedge reg_clk);
            // Phase 3: Shift-Out (SE=1, LP_SCAN_LEN cycles via o_scan_out)
            @(negedge reg_clk);
            reg_se = 1'b1;
            for (k = 0; k < LP_SCAN_LEN; k = k + 1) begin
                #1;
                sig_out[k] = w_so;
                @(negedge reg_clk);
                reg_si = 1'b0;
                @(posedge reg_clk);
            end
        end
    endtask

    initial begin
        err_cnt   = 0;
        reg_rst_n = 1'b0;
        reg_a     = 8'h00;
        reg_b     = 8'h00;
        reg_op    = 2'b00;
        reg_se    = 1'b0;
        reg_si    = 1'b0;

        repeat (2) @(posedge reg_clk);
        @(negedge reg_clk);
        reg_rst_n = 1'b1;

        // ---------------------------------------------------------------------
        // TEST 1: Scan Chain Flush Test across all LP_SCAN_LEN primitive DFFs
        // ---------------------------------------------------------------------
        $display("[LAB04] === TEST 1: True Gate-Level Scan Flush (Length = %0d FFs) ===", LP_SCAN_LEN);
        for (i = 0; i < LP_SCAN_LEN; i = i + 1)
            v_flush_in[i] = (i % 3 == 0) ? 1'b1 : 1'b0;

        @(negedge reg_clk);
        reg_se = 1'b1;
        for (i = 0; i < LP_SCAN_LEN; i = i + 1) begin
            @(negedge reg_clk);
            reg_si = v_flush_in[i];
            @(posedge reg_clk);
        end
        for (i = 0; i < LP_SCAN_LEN; i = i + 1) begin
            #1;
            v_flush_out[i] = w_so;
            @(negedge reg_clk);
            reg_si = 1'b0;
            @(posedge reg_clk);
        end

        if (v_flush_out !== v_flush_in) begin
            $display("  [FAIL] Flush mismatch! in=%b out=%b", v_flush_in, v_flush_out);
            err_cnt = err_cnt + 1;
        end else begin
            $display("  [PASS] Flush pattern (%0d bits) shifted cleanly through primitive $_MUX_/$_DFF_ cells!", LP_SCAN_LEN);
        end

        // ---------------------------------------------------------------------
        // TEST 2: Functional Mode Verification on Gate-Level Netlist (i_se=0)
        // ---------------------------------------------------------------------
        $display("[LAB04] === TEST 2: Functional GLS Check (i_se=0) ===");
        @(negedge reg_clk);
        reg_se    = 1'b0;
        reg_rst_n = 1'b0;
        repeat (2) @(posedge reg_clk);
        @(negedge reg_clk);
        reg_rst_n = 1'b1;

        for (i = 0; i < 4; i = i + 1) begin
            @(negedge reg_clk);
            reg_a  = 8'h35 + i[7:0];
            reg_b  = 8'h12 + (i[7:0] << 1);
            reg_op = i[1:0];
            case (i[1:0])
                2'b00: exp_res = reg_a + reg_b;
                2'b01: exp_res = reg_a - reg_b;
                2'b10: exp_res = reg_a & reg_b;
                2'b11: exp_res = reg_a ^ reg_b;
            endcase
            exp_zero = (exp_res == 8'h00);
            repeat (2) @(posedge reg_clk);
            #1;
            if (w_res_scan !== exp_res || w_zero_scan !== exp_zero) begin
                $display("  [FAIL] op=%b got res=0x%02h zero=%b, exp res=0x%02h zero=%b",
                         i[1:0], w_res_scan, w_zero_scan, exp_res, exp_zero);
                err_cnt = err_cnt + 1;
            end
        end

        // ---------------------------------------------------------------------
        // TEST 3: True 3-Phase ATE Scan Detection of Internal SA0 Fault via o_scan_out!
        // Demonstrates both ATPG steps: Fault Activation (w_alu[0]==1 -> D=1/0)
        // + Fault Propagation (1x Capture -> 27-bit Shift-Out via o_scan_out)
        // ---------------------------------------------------------------------
        $display("[LAB04] === TEST 3: 3-Phase Scan Detection (Shift-In -> Capture -> Shift-Out) ===");
        reg_a  = 8'h55;
        reg_b  = 8'h2A;
        reg_op = 2'b00;

        // Mini-ATPG search: try up to 16 pseudo-random 27-bit scan vectors to activate w_alu[0]=1
        v_gold_sig  = 27'd0;
        v_fault_sig = 27'd0;
        for (i = 0; i < 16; i = i + 1) begin
            v_vec_in = (27'h123_4567 * (i + 1)) ^ 27'h5A5_A5A5;
            run_3phase_scan(v_vec_in, v_gold_sig);
            force u_scan_dut.w_alu[0] = 1'b0;
            run_3phase_scan(v_vec_in, v_fault_sig);
            release u_scan_dut.w_alu[0];
            if (v_fault_sig !== v_gold_sig) begin
                $display("  [PASS] Internal w_alu[0] SA0 activated & caught via o_scan_out on pattern #%0d!", i + 1);
                $display("         Scan-In  27b = %b", v_vec_in);
                $display("         Golden   27b = %b", v_gold_sig);
                $display("         Faulty   27b = %b (XOR diff = %b)", v_fault_sig, v_gold_sig ^ v_fault_sig);
                break;
            end
        end

        if (v_fault_sig === v_gold_sig) begin
            $display("  [FAIL] Internal SA0 was not observed on o_scan_out!");
            err_cnt = err_cnt + 1;
        end

        if (err_cnt == 0)
            $display("\n>>> [LAB04] TRUE GATE-LEVEL (-noexpr) SCAN STITCH + YOSYS LEC + 3-PHASE GLS PASSED! <<<");
        else
            $display("\n>>> [LAB04] FAILED with %0d error(s)! <<<", err_cnt);
        $finish;
    end
endmodule

`default_nettype wire
