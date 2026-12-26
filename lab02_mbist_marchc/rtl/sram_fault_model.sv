`timescale 1ns/1ps
`default_nettype none

// =============================================================================
// Module      : sram_fault_model
// Description : Behavioral synchronous 256x16 SRAM with 8 fault modes proving
//               EVERY March C- step (M1, M2, M3, M4, M5) is indispensable:
//                 0 = CLEAN
//                 1 = SAF0       : addr 0x15[3] stuck at 0                   -> caught at M2
//                 2 = SAF1       : addr 0x15[3] stuck at 1                   -> caught at M1
//                 3 = TF_RISE    : addr 0x33[7] cannot transition 0 -> 1     -> caught at M2
//                 4 = CFID_UP    : <Up; 1> agg 0x20 0->1 forces vic 0x21[0]=1 -> caught at M1
//                 5 = CFID_DOWN  : <Up; 1> agg 0x20 0->1 forces vic 0x1F[0]=1 -> masked in M1/M2; ONLY caught at M3 (Down)!
//                 6 = CFID_M4    : <Dn; 0> agg 0x20 1->0 forces vic 0x1F[0]=0 -> masked in M1-M3; ONLY caught at M4 (Down)!
//                 7 = CFID_M5    : <Dn; 1> agg 0x20 1->0 forces vic 0x21[0]=1 -> masked in M1-M4; ONLY caught at M5!
//                 8 = AF         : address 0x40 mis-decoded to 0x41          -> caught at M1
// =============================================================================
module sram_fault_model #(
    parameter integer PR_ADDR_W = 8,
    parameter integer PR_DATA_W = 16
) (
    input  wire                  i_clk,
    input  wire                  i_ce,
    input  wire                  i_we,
    input  wire [PR_ADDR_W-1:0]  i_addr,
    input  wire [PR_DATA_W-1:0]  i_wdata,
    input  wire [3:0]            i_fault_mode,
    output reg  [PR_DATA_W-1:0]  o_rdata
);
    localparam integer LP_DEPTH = (1 << PR_ADDR_W);

    reg [PR_DATA_W-1:0] reg_mem [0:LP_DEPTH-1];

    wire [PR_ADDR_W-1:0] w_eff_addr =
        ((i_fault_mode == 4'd8) && (i_addr == 8'h40)) ? 8'h41 : i_addr;

    reg [PR_DATA_W-1:0] w_wr_val;
    reg [PR_DATA_W-1:0] w_rd_val;

    always @(*) begin
        w_wr_val = i_wdata;
        if ((i_fault_mode == 4'd1) && (w_eff_addr == 8'h15))
            w_wr_val[3] = 1'b0;
        if ((i_fault_mode == 4'd2) && (w_eff_addr == 8'h15))
            w_wr_val[3] = 1'b1;
        if ((i_fault_mode == 4'd3) && (w_eff_addr == 8'h33) &&
            (reg_mem[8'h33][7] == 1'b0) && (w_wr_val[7] == 1'b1))
            w_wr_val[7] = 1'b0;

        w_rd_val = reg_mem[w_eff_addr];
        if ((i_fault_mode == 4'd1) && (w_eff_addr == 8'h15))
            w_rd_val[3] = 1'b0;
        if ((i_fault_mode == 4'd2) && (w_eff_addr == 8'h15))
            w_rd_val[3] = 1'b1;
    end

    always @(posedge i_clk) begin
        if (i_ce) begin
            if (i_we) begin
                // Mode 4: CFid <Up; 1> agg=0x20 -> victim=0x21 (vic > agg -> caught in M1 Up)
                if ((i_fault_mode == 4'd4) && (w_eff_addr == 8'h20) &&
                    (reg_mem[8'h20][0] == 1'b0) && (w_wr_val[0] == 1'b1))
                    reg_mem[8'h21][0] <= 1'b1;

                // Mode 5: CFid <Up; 1> agg=0x20 -> victim=0x1F (vic < agg -> masked in M1/M2; caught ONLY in M3 Down!)
                if ((i_fault_mode == 4'd5) && (w_eff_addr == 8'h20) &&
                    (reg_mem[8'h20][0] == 1'b0) && (w_wr_val[0] == 1'b1))
                    reg_mem[8'h1F][0] <= 1'b1;

                // Mode 6: CFid <Dn; 0> agg=0x20 -> victim=0x1F (vic < agg -> masked in M2 Up; caught ONLY in M4 Down!)
                if ((i_fault_mode == 4'd6) && (w_eff_addr == 8'h20) &&
                    (reg_mem[8'h20][0] == 1'b1) && (w_wr_val[0] == 1'b0))
                    reg_mem[8'h1F][0] <= 1'b0;

                // Mode 7: CFid <Dn; 1> agg=0x20 -> victim=0x21 (vic > agg -> masked in M2/M4; caught ONLY in M5!)
                if ((i_fault_mode == 4'd7) && (w_eff_addr == 8'h20) &&
                    (reg_mem[8'h20][0] == 1'b1) && (w_wr_val[0] == 1'b0))
                    reg_mem[8'h21][0] <= 1'b1;

                reg_mem[w_eff_addr] <= w_wr_val;
            end else begin
                o_rdata <= w_rd_val;
            end
        end
    end
endmodule

`default_nettype wire
