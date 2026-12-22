// OAC-M2 J6 - one 32-bank ping-pong buffer whose three crossbars are the
// Beneš networks (write lane->bank 40 bit, read lane->bank 8 bit, return
// bank->lane 33 bit) with the 48-table control.
//
// Normal operation (mode_r = RUN, mode_w = RUN or DRAIN): the networks carry
// {valid,data,off} / {valid,off} / {valid,data}; each bank reads its address
// from the read-network output at its own position and writes the data the
// write network delivers to its position.  The return network gets the
// registered bank data one cycle later (Lm = 1), exactly like the frozen
// fft_buf output crossbar.
//
// Port-0 bypass (mode_* = 0): the IDLE load and the rd_addr readback do not go
// through the schedule (their bank depends on the address), so they use a small
// direct path identical to fft_buf: lane 0 -> b5(addr), one 32:1 read-back mux.
// This keeps the load/readback semantics without the 61 k-LUT flat crossbar.
`default_nettype none
module fft_buf_benes_4lane #(
    parameter LOAD4 = 1
) (
    input  wire          clk,
    input  wire          mode_r,      // 1: read network active (RUN)
    input  wire          mode_w,      // 1: write network active (RUN/DRAIN)
    input  wire [143:0]  cfg_w,
    input  wire [143:0]  cfg_r,
    input  wire [143:0]  cfg_t,
    input  wire [19:0]   rv,
    input  wire [239:0]  raddr_flat,
    output wire [639:0]  rdata_flat,
    input  wire [47:0]   ul4_addr,   // 4 x 12-bit natural-order read addresses
    input  wire          ul4_en,     // 1: 4-lane unload read active
    output wire [127:0]  ul4_data,
    input  wire [19:0]   we,
    input  wire [239:0]  waddr_flat,
    input  wire [639:0]  wdata_flat
);
    function [4:0] b5(input [11:0] a);
        b5 = a[4:0] ^ a[9:5] ^ {a[11:10], 3'b000};
    endfunction
    function [6:0] off(input [11:0] a);
        off = a[11:5];
    endfunction

    // ---------------- read network: lanes -> banks {valid, off} -----------
    wire [32*8-1:0] rdin, rdout;
    genvar n;
    generate
        for (n = 0; n < 20; n = n + 1) begin : rq
            assign rdin[8*n +: 8] = {rv[n], off(raddr_flat[12*n +: 12])};
        end
        for (n = 20; n < 32; n = n + 1) begin : rq_idle
            assign rdin[8*n +: 8] = 8'd0;
        end
    endgenerate
    benes_network_32 #(.W(8)) u_rd (.din(rdin), .cfg(cfg_r), .dout(rdout));

    // ---------------- write network: lanes -> banks {valid, data, off} ---
    wire [32*40-1:0] wdin, wdout;
    generate
        for (n = 0; n < 20; n = n + 1) begin : wq
            assign wdin[40*n +: 40] = {we[n], wdata_flat[32*n +: 32],
                                       off(waddr_flat[12*n +: 12])};
        end
        for (n = 20; n < 32; n = n + 1) begin : wq_idle
            assign wdin[40*n +: 40] = 40'd0;
        end
    endgenerate
    benes_network_32 #(.W(40)) u_wr (.din(wdin), .cfg(cfg_w), .dout(wdout));

    // ---------------- banks ----------------------------------------------
    wire [31:0] bank_rdata [0:31];
    reg  [6:0]  bra  [0:31];
    reg         bwe  [0:31];
    reg  [6:0]  bwa  [0:31];
    reg  [31:0] bwd  [0:31];
    wire [4:0]  rb0  = b5(raddr_flat[11:0]);
    wire [6:0]  ro0  = off(raddr_flat[11:0]);
    wire [4:0]  wb0  = b5(waddr_flat[11:0]);
    wire [6:0]  wo0  = off(waddr_flat[11:0]);
    reg  [4:0]  rb0_q;
    wire [4:0]  ul_b0 = b5(ul4_addr[11:0]);
    reg  [4:0]  ul_lane;
    integer     ll;
    integer b;
    always @(posedge clk) rb0_q <= rb0;

    always @* begin
        for (b = 0; b < 32; b = b + 1) begin
            bra[b] = 7'd0;
            bwe[b] = 1'b0;
            bwa[b] = 7'd0;
            bwd[b] = 32'd0;
            ul_lane = 5'd0;

            if (mode_r) begin
                if (rdout[8*b + 7]) bra[b] = rdout[8*b +: 7];
            end else begin
                if (ul4_en) begin
                    // natural-order unload: lane = bank ^ b0, valid when < 4
                    ul_lane = b[4:0] ^ ul_b0;
                    if (ul_lane < 5'd4)
                        bra[b] = off(ul4_addr[12*ul_lane[1:0] +: 12]);
                end else if (rv[0] && (rb0 == b[4:0])) bra[b] = ro0;
            end
            if (mode_w) begin
                if (wdout[40*b + 39]) begin
                    bwe[b] = 1'b1;
                    bwa[b] = wdout[40*b +: 7];
                    bwd[b] = wdout[40*b + 7 +: 32];
                end
            end else begin
                if (LOAD4) begin
                    // 4-lane load.  Word k = 4m+L lands in bank base ^ (L<<3),
                    // where base = b5(address of lane 0) is shared by the four
                    // lanes.  So for bank b:
                    //     match  iff  b[2:0] == base[2:0]      (3-bit compare)
                    //     lane L  =   b[4:3] ^ base[4:3]       (2-bit index)
                    // The four lane payloads are pre-rotated ONCE by base[4:3]
                    // (lrot*), so each bank takes lrot[b[4:3]] - a CONSTANT in the
                    // unrolled loop - instead of a 4:1 mux per bank (the A5 cut,
                    // -1.2k LUT; checked against the rev4 map 4096/4096).
                    if (lrot[b[4:3]][39] && (wb0[2:0] == b[2:0])) begin
                        bwe[b] = 1'b1;
                        bwa[b] = lrot[b[4:3]][38:32];
                        bwd[b] = lrot[b[4:3]][31:0];
                    end
                end else begin
                    // buffer B: single-lane behaviour (the original decode)
                    if (we[0] && (wb0 == b[4:0])) begin
                        bwe[b] = 1'b1;
                        bwa[b] = wo0;
                        bwd[b] = wdata_flat[31:0];
                    end
                end
            end
        end
    end

    genvar gb;
    generate
        for (gb = 0; gb < 32; gb = gb + 1) begin : banks
            fft_bank_mem u_bank (
                .clk(clk), .we(bwe[gb]), .waddr(bwa[gb]), .wdata(bwd[gb]),
                .raddr(bra[gb]), .rdata(bank_rdata[gb])
            );
        end
    endgenerate

    // ---------------- return network: banks -> lanes {valid, data}, Lm=1 --
    reg  [31:0] rv_bank_q;
    integer q;
    always @(posedge clk) begin
        for (q = 0; q < 32; q = q + 1)
            rv_bank_q[q] <= mode_r ? rdout[8*q + 7] : (rv[0] && (rb0 == q[4:0]));
    end

    wire [32*33-1:0] tdin, tdout;
    generate
        for (n = 0; n < 32; n = n + 1) begin : tq
            assign tdin[33*n +: 33] = {rv_bank_q[n], bank_rdata[n]};
        end
    endgenerate
    benes_network_32 #(.W(33)) u_rt (.din(tdin), .cfg(cfg_t), .dout(tdout));

    wire [31:0] idle_rdata = bank_rdata[rb0_q];
    // ---- A5: pre-rotated 4-lane load payload (one rotation, not 32 muxes) --
    // payload = {we, offset[6:0], data[31:0]} for each lane
    wire [1:0]  lbs = wb0[4:3];
    wire [39:0] lp0 = {we[0], off(waddr_flat[11:0]),  wdata_flat[31:0]};
    wire [39:0] lp1 = {we[1], off(waddr_flat[23:12]), wdata_flat[63:32]};
    wire [39:0] lp2 = {we[2], off(waddr_flat[35:24]), wdata_flat[95:64]};
    wire [39:0] lp3 = {we[3], off(waddr_flat[47:36]), wdata_flat[127:96]};
    // lrot[k] carries the payload of lane (k ^ base[4:3]); a bank b takes
    // lrot[b[4:3]], which is a constant index after loop unrolling.
    wire [39:0] lrot [0:3];
    assign lrot[0] = (lbs == 2'd0) ? lp0 : (lbs == 2'd1) ? lp1 :
                     (lbs == 2'd2) ? lp2 : lp3;          // 0 ^ lbs
    assign lrot[1] = (lbs == 2'd0) ? lp1 : (lbs == 2'd1) ? lp0 :
                     (lbs == 2'd2) ? lp3 : lp2;          // 1 ^ lbs
    assign lrot[2] = (lbs == 2'd0) ? lp2 : (lbs == 2'd1) ? lp3 :
                     (lbs == 2'd2) ? lp0 : lp1;          // 2 ^ lbs
    assign lrot[3] = (lbs == 2'd0) ? lp3 : (lbs == 2'd1) ? lp2 :
                     (lbs == 2'd2) ? lp1 : lp0;          // 3 ^ lbs
    // The unload read has ONE cycle of latency (the bank rdata is registered),
    // so the 4 x 32:1 mux must be indexed by the bank number of the address
    // that was actually READ, not by the current one.  ul_b0_q is that index.
    // A1 measurement (clocked, per lane): the live ul_b0 is one group ahead on
    // 1020 of 1024 groups (ul_b0(t)^ul_b0(t-1) has bit 2 set), so the mux read a
    // bank that was not addressed in the previous cycle -> bra = 0 -> the word
    // was mem[bank][0] = ref[b5(A)]; on the 4 boundary groups (delta 3) it read
    // the previous group's row (offset-1).
    reg [4:0] ul_b0_q;
    always @(posedge clk) ul_b0_q <= ul_b0;
    // A4: 2-level tree instead of 4 x 32:1.  bank = ul_b0_q ^ gl changes only
    // bits [1:0] with the lane, so bank[4:2] = ul_b0_q[4:2] for all four lanes:
    //   stage 1: 8:1 over the bank groups, one 32-bit word per k = bank[1:0]
    //   stage 2: 4:1 rotate by ul_b0_q[1:0] ^ gl
    // Cost ~0.4k LUT instead of ~2.3k (measured 2 340 by u_ba-u_bb on the
    // syn_c_io2 census), which is what pushes the router past the R9/J10 crash.
    wire [2:0]  ul_g  = ul_b0_q[4:2];
    wire [1:0]  ul_lo = ul_b0_q[1:0];
    wire [127:0] ul_grp;
    genvar gk4;
    generate
        for (gk4 = 0; gk4 < 4; gk4 = gk4 + 1) begin : ulk
            assign ul_grp[32*gk4 +: 32] =
                (ul_g == 3'd0) ? bank_rdata[gk4]      :
                (ul_g == 3'd1) ? bank_rdata[4  + gk4] :
                (ul_g == 3'd2) ? bank_rdata[8  + gk4] :
                (ul_g == 3'd3) ? bank_rdata[12 + gk4] :
                (ul_g == 3'd4) ? bank_rdata[16 + gk4] :
                (ul_g == 3'd5) ? bank_rdata[20 + gk4] :
                (ul_g == 3'd6) ? bank_rdata[24 + gk4] :
                                 bank_rdata[28 + gk4];
        end
    endgenerate
    genvar gl;
    generate
        for (gl = 0; gl < 4; gl = gl + 1) begin : ul
            assign ul4_data[32*gl +: 32] = ul_grp[32*(ul_lo ^ gl) +: 32];
        end
    endgenerate
    genvar k;
    generate
        for (k = 0; k < 20; k = k + 1) begin : out
            assign rdata_flat[32*k +: 32] =
                mode_r ? tdout[33*k +: 32] : ((k == 0) ? idle_rdata : 32'd0);
        end
    endgenerate
endmodule
`default_nettype wire
