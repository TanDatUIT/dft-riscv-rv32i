`timescale 1ns/1ps
`default_nettype none

// Behavioral models of Yosys basic gate primitives for QuestaSim GLS
module \$_NOT_ (input wire A, output wire Y); assign Y = ~A; endmodule
module \$_AND_ (input wire A, input wire B, output wire Y); assign Y = A & B; endmodule
module \$_NAND_ (input wire A, input wire B, output wire Y); assign Y = ~(A & B); endmodule
module \$_OR_ (input wire A, input wire B, output wire Y); assign Y = A | B; endmodule
module \$_NOR_ (input wire A, input wire B, output wire Y); assign Y = ~(A | B); endmodule
module \$_XOR_ (input wire A, input wire B, output wire Y); assign Y = A ^ B; endmodule
module \$_XNOR_ (input wire A, input wire B, output wire Y); assign Y = ~(A ^ B); endmodule
module \$_MUX_ (input wire A, input wire B, input wire S, output wire Y); assign Y = S ? B : A; endmodule

module \$_DFF_P_ (input wire C, input wire D, output reg Q);
    always @(posedge C) Q <= D;
endmodule

module \$_DFF_PN0_ (input wire C, input wire R, input wire D, output reg Q);
    always @(posedge C or negedge R)
        if (!R) Q <= 1'b0;
        else    Q <= D;
endmodule

module \$_DFF_PN1_ (input wire C, input wire R, input wire D, output reg Q);
    always @(posedge C or negedge R)
        if (!R) Q <= 1'b1;
        else    Q <= D;
endmodule

module \$_ADFF_PN0_ (input wire C, input wire R, input wire D, output reg Q);
    always @(posedge C or negedge R)
        if (!R) Q <= 1'b0;
        else    Q <= D;
endmodule

module \$_ADFF_PN1_ (input wire C, input wire R, input wire D, output reg Q);
    always @(posedge C or negedge R)
        if (!R) Q <= 1'b1;
        else    Q <= D;
endmodule

`default_nettype wire
