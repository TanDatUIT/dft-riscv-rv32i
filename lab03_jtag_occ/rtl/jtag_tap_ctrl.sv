`timescale 1ns/1ps
`default_nettype none

// =============================================================================
// Module      : jtag_tap_ctrl
// Description : IEEE 1149.1 compliant JTAG TAP Controller (16-state FSM):
//               - Clause 8.3: SAMPLE/PRELOAD is non-intrusive (updates internal
//                 reg_bsr_update only; o_bsr_pin_out switches to BSR ONLY in EXTEST)
//               - Clause 4.5.1: o_tdo_oe asserted on negedge TCK ONLY during
//                 SHIFT_IR / SHIFT_DR (High-Z pad control outside shift states)
//               - Immediate IDCODE reload on entering TEST_LOGIC_RESET
// =============================================================================
module jtag_tap_ctrl #(
    parameter [31:0] PR_IDCODE = 32'h1234_5679
) (
    input  wire       i_tck,
    input  wire       i_tms,
    input  wire       i_tdi,
    input  wire       i_trst_n,
    input  wire [7:0] i_bsr_pin_in,
    input  wire [7:0] i_core_pin_out,
    output wire [7:0] o_bsr_pin_out,
    output reg        o_tdo,
    output reg        o_tdo_oe,
    output wire [3:0] o_tap_state,
    output wire [3:0] o_ir_code
);
    localparam [3:0]
        LP_TEST_LOGIC_RESET = 4'd0,
        LP_RUN_TEST_IDLE    = 4'd1,
        LP_SELECT_DR_SCAN   = 4'd2,
        LP_CAPTURE_DR       = 4'd3,
        LP_SHIFT_DR         = 4'd4,
        LP_EXIT1_DR         = 4'd5,
        LP_PAUSE_DR         = 4'd6,
        LP_EXIT2_DR         = 4'd7,
        LP_UPDATE_DR        = 4'd8,
        LP_SELECT_IR_SCAN   = 4'd9,
        LP_CAPTURE_IR       = 4'd10,
        LP_SHIFT_IR         = 4'd11,
        LP_EXIT1_IR         = 4'd12,
        LP_PAUSE_IR         = 4'd13,
        LP_EXIT2_IR         = 4'd14,
        LP_UPDATE_IR        = 4'd15;

    localparam [3:0]
        LP_IR_IDCODE         = 4'h1,
        LP_IR_SAMPLE_PRELOAD = 4'h2,
        LP_IR_EXTEST         = 4'h3,
        LP_IR_BYPASS         = 4'hF;

    reg [3:0]  reg_state;
    reg [3:0]  w_next_state;

    reg [3:0]  reg_ir_shift;
    reg [3:0]  reg_ir_hold;

    reg [31:0] reg_idcode_shift;
    reg [7:0]  reg_bsr_shift;
    reg [7:0]  reg_bsr_update;
    reg        reg_bypass_shift;

    always @(*) begin
        case (reg_state)
            LP_TEST_LOGIC_RESET: w_next_state = i_tms ? LP_TEST_LOGIC_RESET : LP_RUN_TEST_IDLE;
            LP_RUN_TEST_IDLE   : w_next_state = i_tms ? LP_SELECT_DR_SCAN   : LP_RUN_TEST_IDLE;
            LP_SELECT_DR_SCAN  : w_next_state = i_tms ? LP_SELECT_IR_SCAN   : LP_CAPTURE_DR;
            LP_CAPTURE_DR      : w_next_state = i_tms ? LP_EXIT1_DR         : LP_SHIFT_DR;
            LP_SHIFT_DR        : w_next_state = i_tms ? LP_EXIT1_DR         : LP_SHIFT_DR;
            LP_EXIT1_DR        : w_next_state = i_tms ? LP_UPDATE_DR        : LP_PAUSE_DR;
            LP_PAUSE_DR        : w_next_state = i_tms ? LP_EXIT2_DR         : LP_PAUSE_DR;
            LP_EXIT2_DR        : w_next_state = i_tms ? LP_UPDATE_DR        : LP_SHIFT_DR;
            LP_UPDATE_DR       : w_next_state = i_tms ? LP_SELECT_DR_SCAN   : LP_RUN_TEST_IDLE;
            LP_SELECT_IR_SCAN  : w_next_state = i_tms ? LP_TEST_LOGIC_RESET : LP_CAPTURE_IR;
            LP_CAPTURE_IR      : w_next_state = i_tms ? LP_EXIT1_IR         : LP_SHIFT_IR;
            LP_SHIFT_IR        : w_next_state = i_tms ? LP_EXIT1_IR         : LP_SHIFT_IR;
            LP_EXIT1_IR        : w_next_state = i_tms ? LP_UPDATE_IR        : LP_PAUSE_IR;
            LP_PAUSE_IR        : w_next_state = i_tms ? LP_EXIT2_IR         : LP_PAUSE_IR;
            LP_EXIT2_IR        : w_next_state = i_tms ? LP_UPDATE_IR        : LP_SHIFT_IR;
            LP_UPDATE_IR       : w_next_state = i_tms ? LP_SELECT_DR_SCAN   : LP_RUN_TEST_IDLE;
            default            : w_next_state = LP_TEST_LOGIC_RESET;
        endcase
    end

    always @(posedge i_tck or negedge i_trst_n) begin
        if (!i_trst_n) begin
            reg_state        <= LP_TEST_LOGIC_RESET;
            reg_ir_shift     <= LP_IR_IDCODE;
            reg_ir_hold      <= LP_IR_IDCODE;
            reg_idcode_shift <= PR_IDCODE;
            reg_bsr_shift    <= 8'h00;
            reg_bsr_update   <= 8'h00;
            reg_bypass_shift <= 1'b0;
        end else begin
            reg_state <= w_next_state;

            // Immediate IDCODE load when transitioning into TEST_LOGIC_RESET
            if (w_next_state == LP_TEST_LOGIC_RESET) begin
                reg_ir_hold <= LP_IR_IDCODE;
            end else if (reg_state == LP_UPDATE_IR) begin
                reg_ir_hold <= reg_ir_shift;
            end

            // IR path
            if (reg_state == LP_CAPTURE_IR)
                reg_ir_shift <= 4'b0001; // IEEE 1149.1: LSBs capture 2'b01
            else if (reg_state == LP_SHIFT_IR)
                reg_ir_shift <= {i_tdi, reg_ir_shift[3:1]};

            // DR path
            if (reg_state == LP_CAPTURE_DR) begin
                case (reg_ir_hold)
                    LP_IR_IDCODE        : reg_idcode_shift <= PR_IDCODE;
                    LP_IR_SAMPLE_PRELOAD: reg_bsr_shift    <= i_bsr_pin_in;
                    LP_IR_EXTEST        : reg_bsr_shift    <= i_bsr_pin_in;
                    LP_IR_BYPASS        : reg_bypass_shift <= 1'b0;
                    default             : reg_bypass_shift <= 1'b0;
                endcase
            end else if (reg_state == LP_SHIFT_DR) begin
                case (reg_ir_hold)
                    LP_IR_IDCODE        : reg_idcode_shift <= {i_tdi, reg_idcode_shift[31:1]};
                    LP_IR_SAMPLE_PRELOAD: reg_bsr_shift    <= {i_tdi, reg_bsr_shift[7:1]};
                    LP_IR_EXTEST        : reg_bsr_shift    <= {i_tdi, reg_bsr_shift[7:1]};
                    LP_IR_BYPASS        : reg_bypass_shift <= i_tdi;
                    default             : reg_bypass_shift <= i_tdi;
                endcase
            end

            // Update BSR internal shadow register (drives pin ONLY when IR == EXTEST)
            if ((reg_state == LP_UPDATE_DR) &&
                ((reg_ir_hold == LP_IR_SAMPLE_PRELOAD) || (reg_ir_hold == LP_IR_EXTEST))) begin
                reg_bsr_update <= reg_bsr_shift;
            end
        end
    end

    reg w_dr_out;
    always @(*) begin
        case (reg_ir_hold)
            LP_IR_IDCODE        : w_dr_out = reg_idcode_shift[0];
            LP_IR_SAMPLE_PRELOAD: w_dr_out = reg_bsr_shift[0];
            LP_IR_EXTEST        : w_dr_out = reg_bsr_shift[0];
            LP_IR_BYPASS        : w_dr_out = reg_bypass_shift;
            default             : w_dr_out = reg_bypass_shift;
        endcase
    end

    // TDO and TDO Output Enable updated on negedge TCK per IEEE 1149.1 Clause 4.5.1
    always @(negedge i_tck or negedge i_trst_n) begin
        if (!i_trst_n) begin
            o_tdo    <= 1'b0;
            o_tdo_oe <= 1'b0;
        end else if (reg_state == LP_SHIFT_IR) begin
            o_tdo    <= reg_ir_shift[0];
            o_tdo_oe <= 1'b1;
        end else if (reg_state == LP_SHIFT_DR) begin
            o_tdo    <= w_dr_out;
            o_tdo_oe <= 1'b1;
        end else begin
            o_tdo    <= 1'b0;
            o_tdo_oe <= 1'b0; // Pad drives High-Z when o_tdo_oe == 0
        end
    end

    // Clause 8.3: Non-intrusive SAMPLE/PRELOAD; only EXTEST takes over chip pins
    assign o_bsr_pin_out = (reg_ir_hold == LP_IR_EXTEST) ? reg_bsr_update : i_core_pin_out;
    assign o_tap_state   = reg_state;
    assign o_ir_code     = reg_ir_hold;
endmodule

`default_nettype wire
