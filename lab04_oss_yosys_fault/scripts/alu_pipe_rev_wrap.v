// Functional-mode wrapper locking i_se=0 & i_scan_in=0 for Yosys Formal LEC
module alu_pipe_rev_wrap (
    input  wire       i_clk,
    input  wire       i_rst_n,
    input  wire [7:0] i_a,
    input  wire [7:0] i_b,
    input  wire [1:0] i_op,
    output wire [7:0] o_res,
    output wire       o_zero
);
    wire w_unused_so;
    alu_pipe u_rev (
        .i_clk      (i_clk),
        .i_rst_n    (i_rst_n),
        .i_a        (i_a),
        .i_b        (i_b),
        .i_op       (i_op),
        .i_se       (1'b0),
        .i_scan_in  (1'b0),
        .o_scan_out (w_unused_so),
        .o_res      (o_res),
        .o_zero     (o_zero)
    );
endmodule
