`timescale 1ns/1ps
`default_nettype none

// =============================================================================
// Module      : mbist_marchc_ctrl
// Description : Synthesizable MBIST Controller implementing March C- (10N)
//               M0: Up(w0)
//               M1: Up(r0, w1)
//               M2: Up(r1, w0)
//               M3: Down(r0, w1)
//               M4: Down(r1, w0)
//               M5: Up(r0)
//               Handles registered command + 1-cycle synchronous SRAM read
//               latency cleanly via a 1-cycle wait state before compare.
// =============================================================================
module mbist_marchc_ctrl #(
    parameter integer PR_ADDR_W = 8,
    parameter integer PR_DATA_W = 16
) (
    input  wire                  i_clk,
    input  wire                  i_rst_n,
    input  wire                  i_bist_start,

    // SRAM interface
    output reg                   o_sram_ce,
    output reg                   o_sram_we,
    output reg  [PR_ADDR_W-1:0]  o_sram_addr,
    output reg  [PR_DATA_W-1:0]  o_sram_wdata,
    input  wire [PR_DATA_W-1:0]  i_sram_rdata,

    // Status & Diagnostic outputs
    output reg                   o_bist_done,
    output reg                   o_bist_pass,
    output reg  [PR_ADDR_W-1:0]  o_fail_addr,
    output reg  [2:0]            o_fail_step,
    output reg  [PR_DATA_W-1:0]  o_fail_rdata,
    output reg  [PR_DATA_W-1:0]  o_fail_expected,
    output reg  [31:0]           o_op_count
);
    localparam [PR_ADDR_W-1:0] LP_MAX_ADDR = {PR_ADDR_W{1'b1}};
    localparam [PR_ADDR_W-1:0] LP_MIN_ADDR = {PR_ADDR_W{1'b0}};
    localparam [PR_DATA_W-1:0] LP_ALL0     = {PR_DATA_W{1'b0}};
    localparam [PR_DATA_W-1:0] LP_ALL1     = {PR_DATA_W{1'b1}};

    localparam [3:0]
        LP_S_IDLE       = 4'd0,
        LP_S_M0_W0      = 4'd1,
        LP_S_M1_R0      = 4'd2,
        LP_S_M1_CHK_W1  = 4'd3,
        LP_S_M2_R1      = 4'd4,
        LP_S_M2_CHK_W0  = 4'd5,
        LP_S_M3_R0      = 4'd6,
        LP_S_M3_CHK_W1  = 4'd7,
        LP_S_M4_R1      = 4'd8,
        LP_S_M4_CHK_W0  = 4'd9,
        LP_S_M5_R0      = 4'd10,
        LP_S_M5_CHK     = 4'd11,
        LP_S_DONE       = 4'd12;

    reg [3:0]           reg_state;
    reg [PR_ADDR_W-1:0] reg_addr;
    reg                 reg_fail_seen;
    reg                 reg_rd_wait; // 1-cycle wait for synchronous SRAM rdata

    always @(posedge i_clk or negedge i_rst_n) begin
        if (!i_rst_n) begin
            reg_state       <= LP_S_IDLE;
            reg_addr        <= LP_MIN_ADDR;
            reg_fail_seen   <= 1'b0;
            reg_rd_wait     <= 1'b0;
            o_sram_ce       <= 1'b0;
            o_sram_we       <= 1'b0;
            o_sram_addr     <= LP_MIN_ADDR;
            o_sram_wdata    <= LP_ALL0;
            o_bist_done     <= 1'b0;
            o_bist_pass     <= 1'b1;
            o_fail_addr     <= LP_MIN_ADDR;
            o_fail_step     <= 3'd0;
            o_fail_rdata    <= LP_ALL0;
            o_fail_expected <= LP_ALL0;
            o_op_count      <= 32'd0;
        end else begin
            o_sram_ce <= 1'b0;
            o_sram_we <= 1'b0;

            case (reg_state)
                LP_S_IDLE: begin
                    reg_rd_wait <= 1'b0;
                    if (i_bist_start) begin
                        reg_addr        <= LP_MIN_ADDR;
                        reg_fail_seen   <= 1'b0;
                        o_bist_done     <= 1'b0;
                        o_bist_pass     <= 1'b1;
                        o_fail_addr     <= LP_MIN_ADDR;
                        o_fail_step     <= 3'd0;
                        o_fail_rdata    <= LP_ALL0;
                        o_fail_expected <= LP_ALL0;
                        o_op_count      <= 32'd0;
                        reg_state       <= LP_S_M0_W0;
                    end
                end

                // M0: Up (w0)
                LP_S_M0_W0: begin
                    o_sram_ce    <= 1'b1;
                    o_sram_we    <= 1'b1;
                    o_sram_addr  <= reg_addr;
                    o_sram_wdata <= LP_ALL0;
                    o_op_count   <= o_op_count + 32'd1;
                    if (reg_addr == LP_MAX_ADDR) begin
                        reg_addr    <= LP_MIN_ADDR;
                        reg_rd_wait <= 1'b0;
                        reg_state   <= LP_S_M1_R0;
                    end else begin
                        reg_addr    <= reg_addr + 1'b1;
                    end
                end

                // M1: Up (r0, w1)
                LP_S_M1_R0: begin
                    if (!reg_rd_wait) begin
                        o_sram_ce   <= 1'b1;
                        o_sram_we   <= 1'b0;
                        o_sram_addr <= reg_addr;
                        o_op_count  <= o_op_count + 32'd1;
                        reg_rd_wait <= 1'b1;
                    end else begin
                        reg_rd_wait <= 1'b0;
                        reg_state   <= LP_S_M1_CHK_W1;
                    end
                end

                LP_S_M1_CHK_W1: begin
                    if ((i_sram_rdata != LP_ALL0) && !reg_fail_seen) begin
                        reg_fail_seen   <= 1'b1;
                        o_bist_pass     <= 1'b0;
                        o_fail_addr     <= reg_addr;
                        o_fail_step     <= 3'd1;
                        o_fail_rdata    <= i_sram_rdata;
                        o_fail_expected <= LP_ALL0;
                    end
                    o_sram_ce    <= 1'b1;
                    o_sram_we    <= 1'b1;
                    o_sram_addr  <= reg_addr;
                    o_sram_wdata <= LP_ALL1;
                    o_op_count   <= o_op_count + 32'd1;
                    if (reg_addr == LP_MAX_ADDR) begin
                        reg_addr  <= LP_MIN_ADDR;
                        reg_state <= LP_S_M2_R1;
                    end else begin
                        reg_addr  <= reg_addr + 1'b1;
                        reg_state <= LP_S_M1_R0;
                    end
                end

                // M2: Up (r1, w0)
                LP_S_M2_R1: begin
                    if (!reg_rd_wait) begin
                        o_sram_ce   <= 1'b1;
                        o_sram_we   <= 1'b0;
                        o_sram_addr <= reg_addr;
                        o_op_count  <= o_op_count + 32'd1;
                        reg_rd_wait <= 1'b1;
                    end else begin
                        reg_rd_wait <= 1'b0;
                        reg_state   <= LP_S_M2_CHK_W0;
                    end
                end

                LP_S_M2_CHK_W0: begin
                    if ((i_sram_rdata != LP_ALL1) && !reg_fail_seen) begin
                        reg_fail_seen   <= 1'b1;
                        o_bist_pass     <= 1'b0;
                        o_fail_addr     <= reg_addr;
                        o_fail_step     <= 3'd2;
                        o_fail_rdata    <= i_sram_rdata;
                        o_fail_expected <= LP_ALL1;
                    end
                    o_sram_ce    <= 1'b1;
                    o_sram_we    <= 1'b1;
                    o_sram_addr  <= reg_addr;
                    o_sram_wdata <= LP_ALL0;
                    o_op_count   <= o_op_count + 32'd1;
                    if (reg_addr == LP_MAX_ADDR) begin
                        reg_addr  <= LP_MAX_ADDR;
                        reg_state <= LP_S_M3_R0;
                    end else begin
                        reg_addr  <= reg_addr + 1'b1;
                        reg_state <= LP_S_M2_R1;
                    end
                end

                // M3: Down (r0, w1)
                LP_S_M3_R0: begin
                    if (!reg_rd_wait) begin
                        o_sram_ce   <= 1'b1;
                        o_sram_we   <= 1'b0;
                        o_sram_addr <= reg_addr;
                        o_op_count  <= o_op_count + 32'd1;
                        reg_rd_wait <= 1'b1;
                    end else begin
                        reg_rd_wait <= 1'b0;
                        reg_state   <= LP_S_M3_CHK_W1;
                    end
                end

                LP_S_M3_CHK_W1: begin
                    if ((i_sram_rdata != LP_ALL0) && !reg_fail_seen) begin
                        reg_fail_seen   <= 1'b1;
                        o_bist_pass     <= 1'b0;
                        o_fail_addr     <= reg_addr;
                        o_fail_step     <= 3'd3;
                        o_fail_rdata    <= i_sram_rdata;
                        o_fail_expected <= LP_ALL0;
                    end
                    o_sram_ce    <= 1'b1;
                    o_sram_we    <= 1'b1;
                    o_sram_addr  <= reg_addr;
                    o_sram_wdata <= LP_ALL1;
                    o_op_count   <= o_op_count + 32'd1;
                    if (reg_addr == LP_MIN_ADDR) begin
                        reg_addr  <= LP_MAX_ADDR;
                        reg_state <= LP_S_M4_R1;
                    end else begin
                        reg_addr  <= reg_addr - 1'b1;
                        reg_state <= LP_S_M3_R0;
                    end
                end

                // M4: Down (r1, w0)
                LP_S_M4_R1: begin
                    if (!reg_rd_wait) begin
                        o_sram_ce   <= 1'b1;
                        o_sram_we   <= 1'b0;
                        o_sram_addr <= reg_addr;
                        o_op_count  <= o_op_count + 32'd1;
                        reg_rd_wait <= 1'b1;
                    end else begin
                        reg_rd_wait <= 1'b0;
                        reg_state   <= LP_S_M4_CHK_W0;
                    end
                end

                LP_S_M4_CHK_W0: begin
                    if ((i_sram_rdata != LP_ALL1) && !reg_fail_seen) begin
                        reg_fail_seen   <= 1'b1;
                        o_bist_pass     <= 1'b0;
                        o_fail_addr     <= reg_addr;
                        o_fail_step     <= 3'd4;
                        o_fail_rdata    <= i_sram_rdata;
                        o_fail_expected <= LP_ALL1;
                    end
                    o_sram_ce    <= 1'b1;
                    o_sram_we    <= 1'b1;
                    o_sram_addr  <= reg_addr;
                    o_sram_wdata <= LP_ALL0;
                    o_op_count   <= o_op_count + 32'd1;
                    if (reg_addr == LP_MIN_ADDR) begin
                        reg_addr  <= LP_MIN_ADDR;
                        reg_state <= LP_S_M5_R0;
                    end else begin
                        reg_addr  <= reg_addr - 1'b1;
                        reg_state <= LP_S_M4_R1;
                    end
                end

                // M5: Up (r0)
                LP_S_M5_R0: begin
                    if (!reg_rd_wait) begin
                        o_sram_ce   <= 1'b1;
                        o_sram_we   <= 1'b0;
                        o_sram_addr <= reg_addr;
                        o_op_count  <= o_op_count + 32'd1;
                        reg_rd_wait <= 1'b1;
                    end else begin
                        reg_rd_wait <= 1'b0;
                        reg_state   <= LP_S_M5_CHK;
                    end
                end

                LP_S_M5_CHK: begin
                    if ((i_sram_rdata != LP_ALL0) && !reg_fail_seen) begin
                        reg_fail_seen   <= 1'b1;
                        o_bist_pass     <= 1'b0;
                        o_fail_addr     <= reg_addr;
                        o_fail_step     <= 3'd5;
                        o_fail_rdata    <= i_sram_rdata;
                        o_fail_expected <= LP_ALL0;
                    end
                    if (reg_addr == LP_MAX_ADDR) begin
                        reg_state <= LP_S_DONE;
                    end else begin
                        reg_addr  <= reg_addr + 1'b1;
                        reg_state <= LP_S_M5_R0;
                    end
                end

                LP_S_DONE: begin
                    o_bist_done <= 1'b1;
                    if (!i_bist_start)
                        reg_state <= LP_S_IDLE;
                end

                default: reg_state <= LP_S_IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
