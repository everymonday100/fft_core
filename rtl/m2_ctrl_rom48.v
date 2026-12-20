// OAC-M2 J6-A - 48-table control wrapper (candidate).
// Four physical tables (w0, r0, w1, r1) from the frozen J4 images; the two
// return controls are DERIVED from the read controls by mirroring the Bene?
// stage order:  cfg_rev[s][sid] = cfg_read[8-s][sid].
//
// Timing: the read ROM output during cycle t is the control of read group t.
// The return network needs the control of group t during cycle t+1, so the read
// control is registered once (144 FF per buffer) and mirrored combinationally.
// Cycle 0 therefore presents 0 on cfg_t* (return network inactive at cycle 0).
`default_nettype none
module m2_ctrl_rom48 (
    input  wire         clk,
    input  wire         run,
    input  wire [11:0]  cyc,
    output wire [143:0] cfg_w0, cfg_r0, cfg_t0,
    output wire [143:0] cfg_w1, cfg_r1, cfg_t1
);
    function [11:0] cap;
        input [11:0] v;
        begin
            cap = (v > 12'd1231) ? 12'd1231 : v;
        end
    endfunction

    wire [11:0] ad_r = run ? cap(cyc + 12'd1) : 12'd0;
    wire [11:0] ad_w = run ? cap((cyc >= 12'd7) ? (cyc - 12'd7) : 12'd0) : 12'd0;

    m2_rom_w0 u_w0 (.clk(clk), .ad(ad_w[10:0]), .dout(cfg_w0));
    m2_rom_r0 u_r0 (.clk(clk), .ad(ad_r[10:0]), .dout(cfg_r0));
    m2_rom_w1 u_w1 (.clk(clk), .ad(ad_w[10:0]), .dout(cfg_w1));
    m2_rom_r1 u_r1 (.clk(clk), .ad(ad_r[10:0]), .dout(cfg_r1));

    reg [143:0] r0_q, r1_q;
    always @(posedge clk) begin
        r0_q <= cfg_r0;
        r1_q <= cfg_r1;
    end

    genvar s;
    generate
        for (s = 0; s < 9; s = s + 1) begin : mir0
            assign cfg_t0[16*(8-s) +: 16] = r0_q[16*s +: 16];
            assign cfg_t1[16*(8-s) +: 16] = r1_q[16*s +: 16];
        end
    endgenerate
endmodule
`default_nettype wire
