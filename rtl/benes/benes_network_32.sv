// OAC-M2 Phase 2J - Beneš 32x32 network, 9 stages, 144 control bits.
// Stage pairing bits are frozen: 4,3,2,1,0,1,2,3,4.
// The control word is cfg[stage*16 + sid] for stage 0..8 and switch 0..15,
// exactly the layout produced by R6_BENES_ROUTE_VALIDATOR.py.
// No destination decoding: the network is a pure controlled permutation.
`default_nettype none
module benes_network_32 #(
    parameter integer W = 8
) (
    input  wire [32*W-1:0] din,
    input  wire [143:0]    cfg,
    output wire [32*W-1:0] dout
);
    wire [32*W-1:0] s0, s1, s2, s3, s4, s5, s6, s7;

    benes_stage_32 #(.W(W), .B(4)) u_st0 (.din(din), .cfg(cfg[ 15:  0]), .dout(s0));
    benes_stage_32 #(.W(W), .B(3)) u_st1 (.din(s0),  .cfg(cfg[ 31: 16]), .dout(s1));
    benes_stage_32 #(.W(W), .B(2)) u_st2 (.din(s1),  .cfg(cfg[ 47: 32]), .dout(s2));
    benes_stage_32 #(.W(W), .B(1)) u_st3 (.din(s2),  .cfg(cfg[ 63: 48]), .dout(s3));
    benes_stage_32 #(.W(W), .B(0)) u_st4 (.din(s3),  .cfg(cfg[ 79: 64]), .dout(s4));
    benes_stage_32 #(.W(W), .B(1)) u_st5 (.din(s4),  .cfg(cfg[ 95: 80]), .dout(s5));
    benes_stage_32 #(.W(W), .B(2)) u_st6 (.din(s5),  .cfg(cfg[111: 96]), .dout(s6));
    benes_stage_32 #(.W(W), .B(3)) u_st7 (.din(s6),  .cfg(cfg[127:112]), .dout(s7));
    benes_stage_32 #(.W(W), .B(4)) u_st8 (.din(s7),  .cfg(cfg[143:128]), .dout(dout));
endmodule
`default_nettype wire
