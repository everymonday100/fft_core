// OAC-M2 Phase 2J - Beneš 2x2 switch.
// cfg = 0: straight (a->y0, b->y1); cfg = 1: cross (a->y1, b->y0).
// No destination decoding here: the switch is a pure 2x2 crossbar.
`default_nettype none
module benes_switch_2x2 #(
    parameter integer W = 8
) (
    input  wire [W-1:0] a,
    input  wire [W-1:0] b,
    input  wire         cfg,
    output wire [W-1:0] y0,
    output wire [W-1:0] y1
);
    assign y0 = cfg ? b : a;
    assign y1 = cfg ? a : b;
endmodule
`default_nettype wire
