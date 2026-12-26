`timescale 1ns/1ps
`default_nettype none

module tb_mbist;
    reg        reg_clk;
    reg        reg_rst_n;
    reg        reg_bist_en;
    reg        reg_bist_start;
    reg  [3:0] reg_fault_mode;

    wire [15:0] w_func_rdata;
    wire        w_bist_done;
    wire        w_bist_pass;
    wire [7:0]  w_fail_addr;
    wire [2:0]  w_fail_step;
    wire [15:0] w_fail_rdata;
    wire [15:0] w_fail_expected;
    wire [31:0] w_op_count;

    initial reg_clk = 1'b0;
    always #5 reg_clk = ~reg_clk;

    mbist_top u_dut (
        .i_clk           (reg_clk),
        .i_rst_n         (reg_rst_n),
        .i_bist_en       (reg_bist_en),
        .i_bist_start    (reg_bist_start),
        .i_fault_mode    (reg_fault_mode),
        .i_func_ce       (1'b0),
        .i_func_we       (1'b0),
        .i_func_addr     (8'h00),
        .i_func_wdata    (16'h0000),
        .o_func_rdata    (w_func_rdata),
        .o_bist_done     (w_bist_done),
        .o_bist_pass     (w_bist_pass),
        .o_fail_addr     (w_fail_addr),
        .o_fail_step     (w_fail_step),
        .o_fail_rdata    (w_fail_rdata),
        .o_fail_expected (w_fail_expected),
        .o_op_count      (w_op_count)
    );

    string      mode_name;
    bit         exp_pass;
    logic [7:0] exp_addr;
    logic [2:0] exp_step;

    initial begin
        if (!$value$plusargs("FAULT_MODE=%s", mode_name))
            mode_name = "CLEAN";

        case (mode_name)
            "CLEAN"    : begin reg_fault_mode = 4'd0; exp_pass = 1'b1; exp_addr = 8'h00; exp_step = 3'd0; end
            "SAF0"     : begin reg_fault_mode = 4'd1; exp_pass = 1'b0; exp_addr = 8'h15; exp_step = 3'd2; end
            "SAF1"     : begin reg_fault_mode = 4'd2; exp_pass = 1'b0; exp_addr = 8'h15; exp_step = 3'd1; end
            "TF_RISE"  : begin reg_fault_mode = 4'd3; exp_pass = 1'b0; exp_addr = 8'h33; exp_step = 3'd2; end
            "CFID_UP"  : begin reg_fault_mode = 4'd4; exp_pass = 1'b0; exp_addr = 8'h21; exp_step = 3'd1; end
            "CFID_DOWN": begin reg_fault_mode = 4'd5; exp_pass = 1'b0; exp_addr = 8'h1F; exp_step = 3'd3; end
            "CFID_M4"  : begin reg_fault_mode = 4'd6; exp_pass = 1'b0; exp_addr = 8'h1F; exp_step = 3'd4; end
            "CFID_M5"  : begin reg_fault_mode = 4'd7; exp_pass = 1'b0; exp_addr = 8'h21; exp_step = 3'd5; end
            "AF"       : begin reg_fault_mode = 4'd8; exp_pass = 1'b0; exp_addr = 8'h41; exp_step = 3'd1; end
            default    : begin $fatal(1, "Unknown FAULT_MODE=%s", mode_name); end
        endcase

        reg_rst_n      = 1'b0;
        reg_bist_en    = 1'b1;
        reg_bist_start = 1'b0;

        repeat (3) @(posedge reg_clk);
        reg_rst_n = 1'b1;
        @(posedge reg_clk);
        reg_bist_start = 1'b1;

        wait (w_bist_done === 1'b1);
        @(posedge reg_clk);

        $display("[LAB02][%-9s] ops=%0d | pass=%0b | fail_step=M%0d (exp M%0d) | fail_addr=0x%02h | got=0x%04h exp=0x%04h",
                 mode_name, w_op_count, w_bist_pass, w_fail_step, exp_step, w_fail_addr, w_fail_rdata, w_fail_expected);

        if (w_op_count !== 32'd2560) begin
            $display("  [FAIL] Expected 10N = 2560 SRAM ops, got %0d", w_op_count);
            $fatal(1);
        end
        if (w_bist_pass !== exp_pass) begin
            $display("  [FAIL] pass mismatch: got %0b expected %0b", w_bist_pass, exp_pass);
            $fatal(1);
        end
        if (!exp_pass && (w_fail_addr !== exp_addr)) begin
            $display("  [FAIL] fail_addr mismatch: got 0x%02h expected 0x%02h", w_fail_addr, exp_addr);
            $fatal(1);
        end
        if (!exp_pass && (w_fail_step !== exp_step)) begin
            $display("  [FAIL] fail_step mismatch: got M%0d expected M%0d", w_fail_step, exp_step);
            $fatal(1);
        end

        $display("  [OK] Mode %-9s VERIFIED (exact addr & March step M%0d)!", mode_name, exp_step);
        $finish;
    end
endmodule

`default_nettype wire
