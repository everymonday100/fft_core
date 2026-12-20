// OAC-M2 Phase 2J - one Beneš stage: 16 switches of 2x2 on 32 flat lines.
// The stage pairs line positions that differ in bit B, so switch id `sid`
// occupies positions P0 = insert-0-bit(sid, B) and P1 = P0 | (1<<B), which is
// the exact inverse of sid(w, b) = ((w >> (b+1)) << b) | (w & ((1<<b)-1)).
`default_nettype none
module benes_stage_32 #(
    parameter integer W = 8,
    parameter integer B = 0
) (
    input  wire [32*W-1:0] din,
    input  wire [15:0]     cfg,
    output wire [32*W-1:0] dout
);
    genvar sid;
    generate
        for (sid = 0; sid < 16; sid = sid + 1) begin : sw
            localparam integer P0 = ((sid >> B) << (B + 1)) | (sid & ((1 << B) - 1));
            localparam integer P1 = P0 | (1 << B);
            benes_switch_2x2 #(.W(W)) u_sw (
                .a   (din[W*P0 +: W]),
                .b   (din[W*P1 +: W]),
                .cfg (cfg[sid]),
                .y0  (dout[W*P0 +: W]),
                .y1  (dout[W*P1 +: W])
            );
        end
    endgenerate
endmodule
`default_nettype wire
