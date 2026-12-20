`default_nettype none
// OAC-M2 Build B ??? production engine (synthesis form), D-M2-1 variant A.
//
//   * 2 x fft_buf = 64 SDPB banks (32 per ping-pong buffer), 20R/20W crossbar;
//   * schedule ROM replay as FIVE single-port 1232 x 16 ROMs (1 read each per
//     cycle; the flat 5-read ROM was not mappable on 2-port BSRAM);
//   * banked twiddle (F-M2-3): 16 logical banks x 2 x 16-bit dual-port blocks,
//     offset = base[stage][k] + (j>>4), exponent-grouped read crossbar;
//   * registered reads everywhere, 5-deep write queue => L = 6 => 1238 cycles;
//   * stage 5 accumulates the checksum of the 4096 output words;
//   * behavioural 16x16 multiplies (DSP inference; explicit primitive in the
//     synthesis review step).
module fft_engine_benes (
    input  wire        clk,
    input  wire        rstn,
    input  wire        load_valid,
    output wire        load_ready,
    input  wire [127:0] load_data,     // 4 x complex32, lane L = {im[31:16],re[15:0]}
    output wire        unload_valid,
    input  wire        unload_ready,
    output wire [127:0] unload_data,
    output wire        unload_frame_end,
    output reg  [15:0] frame_cycles,
    input  wire        ifft_mode,
    input  wire        start,
    output reg         done,
    output reg         busy,
    input  wire [11:0] rd_addr,
    output wire [31:0] rd_data,
    output reg  [15:0] cycles,
    output reg  [2:0]  stage_o,
    output reg  [31:0] wr_count,
    output wire [31:0] chk_out,
    // SHELL branch: the three flags already exist as internal regs; only their
    // output ports are added (no data-path change).
    output reg         underflow,
    output reg         overflow,
    output reg         frame_error
);
    localparam NCYC = 1232;

    function signed [15:0] scale(input signed [39:0] v);
        reg signed [39:0] t;
        begin
            t = (v + 40'sd65536) >>> 17;
            if (t > 40'sd32767) scale = 16'sd32767;
            else if (t < -40'sd32768) scale = -16'sd32768;
            else scale = t[15:0];
        end
    endfunction

    // twiddle offset base per (stage, k): cumulative ceil(s/16)
    function [8:0] twb(input [3:0] sg, input integer kn);
        begin
            case (sg[2:0])
            3'd0: twb = (kn == 1) ? 9'd0   : (kn == 2) ? 9'd1   : 9'd2;
            3'd1: twb = (kn == 1) ? 9'd3   : (kn == 2) ? 9'd4   : 9'd5;
            3'd2: twb = (kn == 1) ? 9'd6   : (kn == 2) ? 9'd7   : 9'd8;
            3'd3: twb = (kn == 1) ? 9'd9   : (kn == 2) ? 9'd13  : 9'd17;
            3'd4: twb = (kn == 1) ? 9'd21  : (kn == 2) ? 9'd37  : 9'd53;
            3'd5: twb = (kn == 1) ? 9'd69  : (kn == 2) ? 9'd133 : 9'd197;
            default: twb = 9'd0;
            endcase
        end
    endfunction

    // ---------------- schedule / stage ROMs (1 read port each) ------------
    reg  [11:0] slot_ad;
    wire [15:0] sl0, sl1, sl2, sl3, sl4;
    wire [3:0]  stg;

    fft_rom_sp #(.W(16), .AW(11), .DEPTH(1232), .INIT("sched_kk_0.hex"))
        u_s0 (.clk(clk), .ad(slot_ad), .d(sl0));
    fft_rom_sp #(.W(16), .AW(11), .DEPTH(1232), .INIT("sched_kk_1.hex"))
        u_s1 (.clk(clk), .ad(slot_ad), .d(sl1));
    fft_rom_sp #(.W(16), .AW(11), .DEPTH(1232), .INIT("sched_kk_2.hex"))
        u_s2 (.clk(clk), .ad(slot_ad), .d(sl2));
    fft_rom_sp #(.W(16), .AW(11), .DEPTH(1232), .INIT("sched_kk_3.hex"))
        u_s3 (.clk(clk), .ad(slot_ad), .d(sl3));
    fft_rom_sp #(.W(16), .AW(11), .DEPTH(1232), .INIT("sched_kk_4.hex"))
        u_s4 (.clk(clk), .ad(slot_ad), .d(sl4));
    fft_rom_sp #(.W(4),  .AW(11), .DEPTH(1232), .INIT("sched_stage.hex"))
        u_ss (.clk(clk), .ad(slot_ad), .d(stg));

    // ---------------- buffers ----------------
    reg  [239:0] raddr_flat;
    wire [639:0] rdata_a, rdata_b;
    wire [127:0] ul4_data_b;
    reg  [19:0]  we_a, we_b;
    reg  [239:0] waddr_a, waddr_b;
    reg  [639:0] wdata_a, wdata_b;

    reg [19:0] rv_a, rv_b;
    integer ri;
    always @* begin
        for (ri = 0; ri < 20; ri = ri + 1) begin
            rv_a[ri] = (st == RUN) ? (iv[ri] && !stage[0]) : (ri == 0);
            rv_b[ri] = (st == RUN) ? (iv[ri] &&  stage[0]) : 1'b0;
        end
    end
    // ---------------- 48-table control (4 ROMs + derived return) ---------
    reg  [11:0] pc;
    reg         run_ctrl, mode_r, mode_w;
    wire [143:0] ctl_w0, ctl_r0, ctl_t0, ctl_w1, ctl_r1, ctl_t1;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) pc <= 12'd0;
        else if (st == IDLE) pc <= 12'd0;
        else if ((st == RUN) || (st == DRAIN) || (st == DONE)) begin
            if (pc < 12'd1238) pc <= pc + 12'd1;
        end
    end
    always @* begin
        run_ctrl = (st == RUN) || (st == DRAIN) || (st == DONE);
        mode_r   = (st == RUN);
        mode_w   = (st == RUN) || (st == DRAIN) || (st == DONE);
                                 // OFF in LOAD (4-lane bypass) and UNLOAD
    end
    m2_ctrl_rom48 u_ctrl (
        .clk(clk), .run(run_ctrl), .cyc(pc),
        .cfg_w0(ctl_w0), .cfg_r0(ctl_r0), .cfg_t0(ctl_t0),
        .cfg_w1(ctl_w1), .cfg_r1(ctl_r1), .cfg_t1(ctl_t1));

    fft_buf_benes_4lane u_ba (
        .clk(clk), .mode_r(mode_r), .mode_w(mode_w),
        .cfg_w(ctl_w0), .cfg_r(ctl_r0), .cfg_t(ctl_t0),
        .rv(rv_a), .raddr_flat(raddr_flat), .rdata_flat(rdata_a),
        .we(we_a), .waddr_flat(waddr_a), .wdata_flat(wdata_a),
        .ul4_addr(ul4_addr), .ul4_en(ul4_en), .ul4_data(ul4_data_a));
    fft_buf_benes_4lane #(.LOAD4(0)) u_bb (
        .clk(clk), .mode_r(mode_r), .mode_w(mode_w),
        .cfg_w(ctl_w1), .cfg_r(ctl_r1), .cfg_t(ctl_t1),
        .rv(rv_b), .raddr_flat(raddr_flat), .rdata_flat(rdata_b),
        .we(we_b), .waddr_flat(waddr_b), .wdata_flat(wdata_b),
        .ul4_addr(48'd0), .ul4_en(1'b0), .ul4_data(ul4_data_b));

    // ---------------- IFFT: saturating imaginary conjugate ----------
    // IFFT(X) = conj_im(E(conj_im(X))) = IDFT(X); E = DFT/N already
    // supplies the 1/N, so no extra scaling is applied.
    // -(-32768) is not representable in int16 -> saturate to +32767.
    function automatic signed [15:0] sat_conj(input signed [15:0] v);
        sat_conj = (v == -16'sd32768) ? 16'sd32767 : -v;
    endfunction

    wire signed [15:0] ld_im_eff = ifft_q ? sat_conj(load_data[31:16])
                                         : load_data[31:16];
    wire signed [15:0] rd_im_eff = ifft_q ? sat_conj(rdata_a[31:16])
                                         : rdata_a[31:16];

    // ---------------- C_IO2 I/O: rev4 addressing, counters, flags -------
    function [11:0] rev4_12(input [11:0] k);
        integer d;
        begin
            rev4_12 = 12'd0;
            for (d = 0; d < 6; d = d + 1)
                rev4_12 = (rev4_12 << 2) | ((k >> (2*d)) & 3);
        end
    endfunction

    reg  [9:0]  lm;          // load group counter  0..1023
    reg  [10:0] lm2;         // unload address counter 0..1024 (11 bit: 1024 must fit)
    reg  [9:0]  ul_cnt;      // unload accepted counter
    reg          ifft_q;     // mode latched at frame start
    reg  [15:0] fc;

    wire [47:0] ul4_addr;
    wire        ul4_en = (st == UNLOAD);
    wire [127:0] ul4_data_a;

    assign ul4_addr[11:0]  = {lm2[9:0], 2'b00} | 12'd0;
    assign ul4_addr[23:12] = {lm2[9:0], 2'b00} | 12'd1;
    assign ul4_addr[35:24] = {lm2[9:0], 2'b00} | 12'd2;
    assign ul4_addr[47:36] = {lm2[9:0], 2'b00} | 12'd3;

    // ---------------- unload: 2-entry skid FIFO, 1 word/cycle ---------------
    // A3: the bank read has ONE cycle of latency (address at t -> rdata at t+1).
    // A single pipeline stage cannot hold a word across an `unload_ready`
    // deassertion: at the accept cycle the read for the NEXT group is already in
    // flight, so a stalled cycle loses that group.  Measured on the 1-stage form
    // (tb_stress, random_full, 365 stall cycles): 1092 wrong words, every one a
    // +4 (one group) displacement, chk correct (fde2fdad) - the compute was
    // fine, only the unload stream slipped.
    // The FIFO holds the in-flight word (q1) and the word ready for accept (q0)
    // and gates the address issue so the queue never overflows.
    reg  [127:0] ul_q0, ul_q1;
    reg          ul_q0v, ul_q1v;
    reg          ul_issq;        // a read was issued last cycle

    wire        ul_pop   = ul_q0v && unload_ready;
    wire        ul_push  = ul_issq;
    wire [1:0]  ul_occ   = {1'b0, ul_q0v} + {1'b0, ul_q1v};
    wire [1:0]  ul_occpp = ul_occ - {1'b0, ul_pop};           // post-pop occupancy
    wire [1:0]  ul_occa  = ul_occpp + {1'b0, ul_push};
    wire        ul_issue = (lm2 < 11'd1024) && (ul_occa < 2'd2);

    assign load_ready       = (st == LOAD);
    assign unload_valid     = ul_q0v;
    // A2: the 4-word unload is an OUTPUT port, so in IFFT mode it must carry the
    // same saturating output conjugate as the readback path
    // (IFFT = conj_im(E(conj_im(X)))).  Measured before the fix:
    // ifft_min_negative_imag word 0 = 7ff90000 where the contract wants
    // 80070000 (+32761 vs -32761), and ifft_chirp 3 346 mismatches.
    function [31:0] ul_word(input [31:0] v);
        ul_word = ifft_q ? {sat_conj(v[31:16]), v[15:0]} : v;
    endfunction
    assign unload_data      = {ul_word(ul_q0[127:96]),
                               ul_word(ul_q0[95:64]),
                               ul_word(ul_q0[63:32]),
                               ul_word(ul_q0[31:0])};
    assign unload_frame_end = ul_q0v && unload_ready && (ul_cnt == 10'd1023);

    // ---------------- FSM state ----------------
    localparam IDLE = 3'd0, LOAD = 3'd1, RUN = 3'd2, DRAIN = 3'd3,
                   UNLOAD = 3'd4, DONE = 3'd5, LOAD_FLUSH = 3'd6;
    reg [2:0]  st;
    reg [11:0] c;
    reg [2:0]  drain_cnt;
    reg        src_q;
    reg [31:0] chk_acc;

    wire [3:0]  stage = stg;
    wire [11:0] s = 12'd1 << (2 * stage);

    // ---------------- slot -> lanes + twiddle requests -------------------
    reg  [11:0] ia [0:19];
    reg         iv [0:19];
    reg  [14:0] rq_val;
    reg  [74:0] rq_bank;
    reg  [134:0] rq_off;
    reg  [179:0] rq_e;
    integer kk, mm, k3, rq;
    reg [11:0] ii, jj;
    reg        vv;
    reg [21:0] ee;
    reg [8:0]  bse;

    always @* begin
        rq_val = 15'd0; rq_bank = 75'd0; rq_off = 135'd0; rq_e = 180'd0;
        for (kk = 0; kk < 5; kk = kk + 1) begin
            ii = (kk == 0) ? sl0[11:0] : (kk == 1) ? sl1[11:0] :
                 (kk == 2) ? sl2[11:0] : (kk == 3) ? sl3[11:0] : sl4[11:0];
            vv = (kk == 0) ? sl0[12] : (kk == 1) ? sl1[12] :
                 (kk == 2) ? sl2[12] : (kk == 3) ? sl3[12] : sl4[12];
            vv = vv && (c < NCYC);
            jj = ii & (s - 12'd1);
            for (mm = 0; mm < 4; mm = mm + 1) begin
                ia[4*kk + mm] = ii + mm * s;
                iv[4*kk + mm] = vv;
            end
            // 3 twiddle reads per butterfly; j == 0 is W^0 (e == 0, constant),
            // so it performs no memory read (frozen rule).
            for (k3 = 1; k3 <= 3; k3 = k3 + 1) begin
                rq = 3*kk + k3 - 1;
                bse = twb(stage, k3);
                rq_val[rq] = vv && (jj != 12'd0);
                rq_bank[5*rq +: 5] = (jj[3:0] + (k3 - 1) * 5) & 4'hF;
                rq_off[9*rq +: 9] = bse + (jj >> 4);
                // exponent e = (k*j*step) mod 4096, k in {1,2,3}: shifts/adds
                // only, so the twiddle comparator adds no DSP sites.
                if (k3 == 1) ee = jj;
                else if (k3 == 2) ee = jj << 1;
                else ee = jj + (jj << 1);
                ee = (ee << (10 - 2 * stage)) & 22'h00FFF;
                rq_e[12*rq +: 12] = ee[11:0];
            end
        end
    end

    wire [479:0] tw_data;
    wire [14:0]  tw_val;
    fft_twiddle_pre u_tw (
        .clk(clk), .ad(slot_ad[10:0]), .tw_data(tw_data), .tw_val(tw_val));

    always @* begin
        raddr_flat = 240'd0;
        for (kk = 0; kk < 20; kk = kk + 1)
            raddr_flat[12*kk +: 12] = ia[kk];
        if (st != RUN) raddr_flat[11:0] = rd_addr;
    end

    always @* begin
        slot_ad = (st == RUN) ? ((c < NCYC - 1) ? c + 12'd1 : NCYC - 1) : 12'd0;
    end

    // compute inputs: registered bank data + registered twiddle + latched meta
    reg [3:0]  stage_q;
    reg [11:0] ia_q [0:19];
    reg        iv_q [0:19];
    reg        vq;

    wire [31:0] dw [0:19];
    genvar n;
    generate
        for (n = 0; n < 20; n = n + 1) begin : rdsel
            assign dw[n] = src_q ? rdata_b[32*n +: 32] : rdata_a[32*n +: 32];
        end
    endgenerate


    // ---- fallback: fabric registers on the multiplier operands (+1 cycle) ----
    reg [31:0] dwq [0:19];
    reg [15:0] twrq [0:14];
    reg [15:0] twiq [0:14];
    reg        twvq [0:14];
    reg [11:0] ia_q1 [0:19];
    reg        iv_q1 [0:19];
    reg        vq1;
    reg        src_q1;
    integer b2;
    always @(posedge clk) begin
        if (!rstn) begin
            for (b2 = 0; b2 < 20; b2 = b2 + 1) begin
                dwq[b2] <= 32'd0; ia_q1[b2] <= 12'd0; iv_q1[b2] <= 1'b0;
            end
            for (b2 = 0; b2 < 15; b2 = b2 + 1) begin
                twrq[b2] <= 16'd0; twiq[b2] <= 16'd0; twvq[b2] <= 1'b0;
            end
            vq1 <= 1'b0;
            src_q1 <= 1'b0;
        end else begin
            for (b2 = 0; b2 < 20; b2 = b2 + 1) begin
                dwq[b2] <= dw[b2];
                ia_q1[b2] <= ia_q[b2];
                iv_q1[b2] <= iv_q[b2];
            end
            for (b2 = 0; b2 < 15; b2 = b2 + 1) begin
                twrq[b2] <= tw_val[b2] ? tw_data[32*b2 +: 16] : 16'sd32767;
                twiq[b2] <= tw_val[b2] ? tw_data[32*b2 + 16 +: 16] : 16'sd0;
                twvq[b2] <= tw_val[b2];
            end
            vq1 <= vq;
            src_q1 <= src_q;
        end
    end
    reg [31:0] ow [0:19];
    reg [11:0] oa [0:19];
    reg        ov [0:19];
    integer k2, m2;
    reg signed [15:0] w1r, w1i, w2r, w2i, w3r, w3i;
    reg signed [39:0] x0r, x0i, x1r, x1i, x2r, x2i, x3r, x3i;
    reg signed [39:0] y0r, y0i, y1r, y1i, y2r, y2i, y3r, y3i;
    always @* begin
        for (k2 = 0; k2 < 5; k2 = k2 + 1) begin
            if (twvq[3*k2 + 0]) begin
                w1r = twrq[3*k2 + 0];
                w1i = twiq[3*k2 + 0];
            end else begin
                w1r = 16'sd32767; w1i = 16'sd0;
            end
            if (twvq[3*k2 + 1]) begin
                w2r = twrq[3*k2 + 1];
                w2i = twiq[3*k2 + 1];
            end else begin
                w2r = 16'sd32767; w2i = 16'sd0;
            end
            if (twvq[3*k2 + 2]) begin
                w3r = twrq[3*k2 + 2];
                w3i = twiq[3*k2 + 2];
            end else begin
                w3r = 16'sd32767; w3i = 16'sd0;
            end
            x0r = $signed(dwq[4*k2+0][15:0]) <<< 15;
            x0i = $signed(dwq[4*k2+0][31:16]) <<< 15;
            x1r = $signed(dwq[4*k2+1][15:0]) * w1r - $signed(dwq[4*k2+1][31:16]) * w1i;
            x1i = $signed(dwq[4*k2+1][15:0]) * w1i + $signed(dwq[4*k2+1][31:16]) * w1r;
            x2r = $signed(dwq[4*k2+2][15:0]) * w2r - $signed(dwq[4*k2+2][31:16]) * w2i;
            x2i = $signed(dwq[4*k2+2][15:0]) * w2i + $signed(dwq[4*k2+2][31:16]) * w2r;
            x3r = $signed(dwq[4*k2+3][15:0]) * w3r - $signed(dwq[4*k2+3][31:16]) * w3i;
            x3i = $signed(dwq[4*k2+3][15:0]) * w3i + $signed(dwq[4*k2+3][31:16]) * w3r;
            y0r = x0r + x1r + x2r + x3r;  y0i = x0i + x1i + x2i + x3i;
            y1r = x0r - x2r + x1i - x3i;  y1i = x0i - x2i - x1r + x3r;
            y2r = x0r - x1r + x2r - x3r;  y2i = x0i - x1i + x2i - x3i;
            y3r = x0r - x2r - x1i + x3i;  y3i = x0i - x2i + x1r - x3r;
            for (m2 = 0; m2 < 4; m2 = m2 + 1) begin
                oa[4*k2 + m2] = ia_q1[4*k2 + m2];
                ov[4*k2 + m2] = vq1 & iv_q1[4*k2 + m2];
                ow[4*k2 + m2] = (m2 == 0) ? {scale(y0i), scale(y0r)} :
                                (m2 == 1) ? {scale(y1i), scale(y1r)} :
                                (m2 == 2) ? {scale(y2i), scale(y2r)} :
                                            {scale(y3i), scale(y3r)};
            end
        end
    end
    wire [31:0] grp_xor = ow[0]^ow[1]^ow[2]^ow[3]^ow[4]^ow[5]^ow[6]^ow[7]^
                          ow[8]^ow[9]^ow[10]^ow[11]^ow[12]^ow[13]^ow[14]^ow[15]^
                          ow[16]^ow[17]^ow[18]^ow[19];

    // 5-deep write queue {valid, dst, addr, data}
    reg [45:0] wq [0:4][0:19];
    integer q, m3;
    reg [11:0] wa;
    reg [31:0] wd;
    reg        wdst;
    reg [31:0] wn;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            st <= IDLE; c <= 0; drain_cnt <= 0; src_q <= 0; chk_acc <= 0;
            done <= 0; busy <= 0; cycles <= 0; stage_o <= 0; wr_count <= 0;
            vq <= 0; stage_q <= 0;
            we_a <= 0; we_b <= 0; waddr_a <= 0; waddr_b <= 0;
            wdata_a <= 0; wdata_b <= 0;
            for (q = 0; q < 5; q = q + 1)
                for (m3 = 0; m3 < 20; m3 = m3 + 1) wq[q][m3] <= 46'd0;
        end else begin
            we_a <= 20'd0; we_b <= 20'd0;
            if ((st != IDLE) && (ifft_mode != ifft_q)) frame_error <= 1'b1;
            wn = 0;
            // drain oldest
            for (m3 = 0; m3 < 20; m3 = m3 + 1) begin
                if (wq[4][m3][45]) begin
                    wa = wq[4][m3][43:32];
                    wd = wq[4][m3][31:0];
                    wdst = wq[4][m3][44];
                    $display("W %0d %0d %0d %0d", c, m3, wa[11:5], wdst);
                    if (wdst) begin
                        we_b[m3] <= 1'b1; waddr_b[12*m3 +: 12] <= wa; wdata_b[32*m3 +: 32] <= wd;
                    end else begin
                        we_a[m3] <= 1'b1; waddr_a[12*m3 +: 12] <= wa; wdata_a[32*m3 +: 32] <= wd;
                    end
                    wn = wn + 1;
                end
            end
            wr_count <= wr_count + wn;
            // 4-word load (C_IO2): lanes 0..3 of the write buses, buffer A
            if (load_valid && (st == LOAD)) begin
                we_a[3:0] <= 4'hF;
                waddr_a[11:0]   <= rev4_12({lm, 2'd0});
                waddr_a[23:12]  <= rev4_12({lm, 2'd1});
                waddr_a[35:24]  <= rev4_12({lm, 2'd2});
                waddr_a[47:36]  <= rev4_12({lm, 2'd3});
                wdata_a[31:0]   <= {ifft_q ? sat_conj(load_data[31:16]) : load_data[31:16],
                                    load_data[15:0]};
                wdata_a[63:32]  <= {ifft_q ? sat_conj(load_data[63:48]) : load_data[63:48],
                                    load_data[47:32]};
                wdata_a[95:64]  <= {ifft_q ? sat_conj(load_data[95:80]) : load_data[95:80],
                                    load_data[79:64]};
                wdata_a[127:96] <= {ifft_q ? sat_conj(load_data[127:112]) : load_data[127:112],
                                    load_data[111:96]};
            end
            for (q = 4; q > 0; q = q - 1)
                for (m3 = 0; m3 < 20; m3 = m3 + 1) wq[q][m3] <= wq[q-1][m3];

            case (st)
            IDLE: begin
                done <= 0;
                if (start) begin
                    busy <= 1; c <= 0; drain_cnt <= 0; src_q <= 0; chk_acc <= 0;
                    stage_q <= 0; vq <= 0; lm <= 10'd0; lm2 <= 11'd0;
                    ul_cnt <= 10'd0; ul_issq <= 1'b0; ul_q0v <= 1'b0; ul_q1v <= 1'b0;
                    ifft_q <= ifft_mode;
                    underflow <= 0; overflow <= 0; frame_error <= 0;
                    fc <= 16'd0; wr_count <= 32'd0;
                    for (m3 = 0; m3 < 20; m3 = m3 + 1) wq[0][m3] <= 46'd0;
                    st <= LOAD;
                end
            end
            LOAD: begin
                fc <= fc + 16'd1;
                if (load_valid) begin
                    if (lm == 10'd1023) st <= LOAD_FLUSH;   // one extra cycle so the last registered load write still lands through the bypass
                    else lm <= lm + 10'd1;
                end else begin
                    underflow <= 1'b1;            // stall, do not advance
                end
            end
            LOAD_FLUSH: begin
                fc <= fc + 16'd1;
                st <= RUN;                 // the last load group has now landed
            end
            UNLOAD: begin
                fc <= fc + 16'd1;
                ul_issq <= ul_issue;
                if (ul_issue) lm2 <= lm2 + 11'd1;
                if (ul_pop) begin
                    ul_cnt <= ul_cnt + 10'd1;
                    if (ul_cnt == 10'd1023) st <= DONE;
                end
                // shift the queue on a pop, then push the word that just arrived
                if (ul_pop) begin
                    ul_q0 <= ul_q1; ul_q0v <= ul_q1v; ul_q1v <= 1'b0;
                end
                if (ul_push && (ul_occpp < 2'd2)) begin
                    if (ul_occpp == 2'd0) begin ul_q0 <= ul4_data_a; ul_q0v <= 1'b1; end
                    else                  begin ul_q1 <= ul4_data_a; ul_q1v <= 1'b1; end
                end
                if (ul_q0v && !unload_ready) overflow <= 1'b1;
            end
            RUN: begin
                stage_o <= stage_q;
                for (m3 = 0; m3 < 20; m3 = m3 + 1)
                    wq[0][m3] <= {ov[m3], ~src_q1, oa[m3], ow[m3]};
                if (stage_q == 4'd5) chk_acc <= chk_acc ^ grp_xor;
                stage_q <= stage;
                for (m3 = 0; m3 < 20; m3 = m3 + 1) begin ia_q[m3] <= ia[m3]; iv_q[m3] <= iv[m3]; end
                vq <= 1'b1;
                src_q <= (c < NCYC) ? stage[0] : src_q;
                if (c == NCYC) begin
                    drain_cnt <= 0;
                    st <= DRAIN;
                end else c <= c + 1;
            end
            DRAIN: begin
                for (m3 = 0; m3 < 20; m3 = m3 + 1) wq[0][m3] <= {ov[m3], ~src_q1, oa[m3], ow[m3]};
                if (drain_cnt == 3'd6) begin
                    st <= UNLOAD; lm2 <= 11'd0; ul_cnt <= 10'd0;
                    ul_issq <= 1'b0; ul_q0v <= 1'b0; ul_q1v <= 1'b0;
                end else drain_cnt <= drain_cnt + 1;
            end
            DONE: begin
                done <= 1; busy <= 0; cycles <= 1239;
                ul_q0v <= 1'b0; ul_q1v <= 1'b0; ul_issq <= 1'b0;
                frame_cycles <= fc; st <= IDLE;
            end
            endcase
        end
    end

    assign rd_data = {rd_im_eff, rdata_a[15:0]};
    assign chk_out = chk_acc;

`ifdef TRACE
    // Independent trace for src/sim/trace_prod.py (simulation only, never
    // synthesised).
    //   R <tc> <stage> <s>  <addr>:<valid> x20      read requests issued
    //   T <tc> <group>      <bank>/<off>/<val> x15  twiddle reads issued
    //   W <tc>              A<addr>=<data> ...      memory writes applied
    integer      tfd;
    integer      tk;
    reg [1023:0] tname;
    reg [15:0]   tc;
    initial begin
        if (!$value$plusargs("trace=%s", tname)) tname = "prod_trace.txt";
        tfd = $fopen(tname, "w");
        tc = 0;
    end
    always @(posedge clk) if (rstn && busy) begin
        if (st == RUN && c < NCYC) begin
            $fwrite(tfd, "R %0d %0d %0d", tc, stage, s);
            for (tk = 0; tk < 20; tk = tk + 1)
                $fwrite(tfd, " %0d:%0d", ia[tk], iv[tk]);
            $fwrite(tfd, "\n");
            $fwrite(tfd, "T %0d %0d", tc, c);
            for (tk = 0; tk < 15; tk = tk + 1)
                $fwrite(tfd, " %0d/%0d/%0d", rq_bank[5*tk +: 5],
                        rq_off[9*tk +: 9], rq_val[tk]);
            $fwrite(tfd, "\n");
        end
        if (we_a != 20'd0 || we_b != 20'd0) begin
            $fwrite(tfd, "W %0d", tc);
            for (tk = 0; tk < 20; tk = tk + 1)
                if (we_a[tk])
                    $fwrite(tfd, " A%0d=%08x", waddr_a[12*tk +: 12], wdata_a[32*tk +: 32]);
            for (tk = 0; tk < 20; tk = tk + 1)
                if (we_b[tk])
                    $fwrite(tfd, " B%0d=%08x", waddr_b[12*tk +: 12], wdata_b[32*tk +: 32]);
            $fwrite(tfd, "\n");
        end
        tc = tc + 1;
    end
`endif

`ifdef DBG2
    always @(posedge clk) if (st == RUN && (c == 410 || c == 411)) begin
        $display("D c=%0d stg=%0d twv=%b bq10=%0d sel10=%b tw10=%08x dw10=%08x ow10=%08x",
                 c, stage, tw_val, u_tw.bank_q[10], u_tw.sel_q[10],
                 tw_data[32*10 +: 32], dw[10], ow[10]);
    end
`endif

`ifdef DEBUG
    always @(posedge clk) if (st == RUN && c == 204) begin
        $display("P rb0=%0d ro0=%0d rv0=%b ia0=%0d bra23=%0d rd0=%08x",
                 u_ba.rb[0], u_ba.ro[0], rv_a[0], ia[0],
                 u_ba.banks[23].bra, rdata_a[31:0]);
    end
`endif

endmodule

`default_nettype wire
