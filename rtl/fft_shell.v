`default_nettype none
// OAC-M2 L7C SHELL — 128-bit on-chip streaming data plane + AHB-Lite control
// registers around the accepted C_IO2 engine (fft_engine_benes).
//
// Data plane (zero added latency, pure wires):
//   load  : 128-bit valid/ready, 4 complex words/cycle, lane L = {im[31:16], re[15:0]}
//   unload: 128-bit valid/ready, same word/lane order, unload_frame_end pass-through
// The engine contract is byte-for-byte the C_IO2 one; the shell only adds the
// AHB control plane, the three flag outputs (sticky, clear-on-read) and the two
// stall counters.
//
// Register map (byte offsets, HADDR[7:0], 32-bit word accesses only):
//   0x00 CTRL               R/W  [0] START (W1P, accepted only when !BUSY), [1] IFFT_MODE
//   0x04 STATUS             R    [0] DONE (sticky until accepted START), [1] BUSY
//   0x08 CHK_OUT            R
//   0x0C WR_COUNT           R
//   0x10 FRAME_CYCLES       R    {16'd0, engine frame_cycles}
//   0x14 CYCLES             R    {16'd0, engine cycles}
//   0x18 STAGE_O            R    {29'd0, engine stage_o}
//   0x1C FLAGS              R    [0] underflow, [1] overflow, [2] frame_error (clear-on-read)
//   0x20 LOAD_STALL_CYCLES  R    32-bit
//   0x24 UNLOAD_STALL_CYCLES R   32-bit
//
// AHB-Lite: zero wait states (HREADYOUT=1, HRESP=OKAY). The address phase is
// accepted when HSEL & HREADYIN & HTRANS[1]; the data phase is the next cycle,
// held while HREADYIN=0. A sub-word write is ignored (OKAY, no state change).
module fft_shell (
    input  wire         clk,
    input  wire         rstn,

    // 128-bit on-chip load data plane
    input  wire         load_valid,
    output wire         load_ready,
    input  wire [127:0] load_data,

    // 128-bit on-chip unload data plane
    output wire         unload_valid,
    input  wire         unload_ready,
    output wire [127:0] unload_data,
    output wire         unload_frame_end,

    // AHB-Lite slave (control plane)
    input  wire         hsel,
    input  wire [31:0]  haddr,
    input  wire [1:0]   htrans,
    input  wire         hwrite,
    input  wire [2:0]   hsize,
    input  wire [31:0]  hwdata,
    input  wire         hreadyin,
    output wire [31:0]  hrdata,
    output wire         hreadyout,
    output wire         hresp,

    // engine memory readback (on-chip debug, not mapped into AHB)
    input  wire [11:0]  rd_addr,
    output wire [31:0]  rd_data,
    // XOR fold of every engine output bit (coverage carrier, not a tap)
    output wire [31:0]  obs
);
    localparam [7:0] A_CTRL       = 8'h00;
    localparam [7:0] A_STATUS     = 8'h04;
    localparam [7:0] A_CHK        = 8'h08;
    localparam [7:0] A_WRCNT      = 8'h0C;
    localparam [7:0] A_FRAMECYC   = 8'h10;
    localparam [7:0] A_CYCLES     = 8'h14;
    localparam [7:0] A_STAGE      = 8'h18;
    localparam [7:0] A_FLAGS      = 8'h1C;
    localparam [7:0] A_LDSTALL    = 8'h20;
    localparam [7:0] A_ULSTALL    = 8'h24;

    // ---------------- engine (new file: +3 output ports only) -------------
    wire        eng_load_ready;
    wire        eng_unload_valid;
    wire [127:0] eng_unload_data;
    wire        eng_unload_frame_end;
    wire [15:0] eng_frame_cycles, eng_cycles;
    wire [2:0]  eng_stage;
    wire [31:0] eng_wr_count, eng_chk;
    wire        eng_done, eng_busy;
    wire        eng_underflow, eng_overflow, eng_frame_error;

    reg         start_r;
    reg         mode_r;

    fft_engine_benes u_eng (
        .clk(clk), .rstn(rstn),
        .load_valid(load_valid), .load_ready(eng_load_ready), .load_data(load_data),
        .unload_valid(eng_unload_valid), .unload_ready(unload_ready),
        .unload_data(eng_unload_data), .unload_frame_end(eng_unload_frame_end),
        .frame_cycles(eng_frame_cycles),
        .ifft_mode(mode_r),
        .start(start_r), .done(eng_done), .busy(eng_busy),
        .rd_addr(rd_addr), .rd_data(rd_data),
        .cycles(eng_cycles), .stage_o(eng_stage),
        .wr_count(eng_wr_count), .chk_out(eng_chk),
        .underflow(eng_underflow),
        .overflow(eng_overflow),
        .frame_error(eng_frame_error)
    );

    // ---------------- width adapter = identity wires ---------------------
    assign load_ready       = eng_load_ready;
    assign unload_valid     = eng_unload_valid;
    assign unload_data      = eng_unload_data;
    assign unload_frame_end = eng_unload_frame_end;

    // ---------------- AHB-Lite slave -------------------------------------
    wire acc = hsel & hreadyin & htrans[1];

    reg [7:0] a_q;
    reg       wr_q;
    reg [2:0] sz_q;
    reg       dp_v;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            a_q  <= 8'd0;
            wr_q <= 1'b0;
            sz_q <= 3'd0;
            dp_v <= 1'b0;
        end else if (hreadyin) begin
            dp_v <= acc;
            if (acc) begin
                a_q  <= haddr[7:0];
                wr_q <= hwrite;
                sz_q <= hsize;
            end
        end
    end

    wire wr_done = dp_v & hreadyin &  wr_q & (sz_q == 3'b010); // word writes only
    wire rd_done = dp_v & hreadyin & ~wr_q;
    wire wr_ctrl = wr_done && (a_q == A_CTRL);

    // START: write-1 pulse, accepted only when the engine is idle. Mode is
    // written even while busy (a mid-frame change trips engine frame_error).
    wire start_go = wr_ctrl && hwdata[0] && !eng_busy;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) start_r <= 1'b0;
        else       start_r <= start_go;
    end
    always @(posedge clk or negedge rstn) begin
        if (!rstn)        mode_r <= 1'b0;
        else if (wr_ctrl) mode_r <= hwdata[1];
    end

    // ---------------- STATUS / flags / counters ---------------------------
    reg         done_sticky;
    always @(posedge clk or negedge rstn) begin
        if (!rstn)          done_sticky <= 1'b0;
        else if (eng_done)  done_sticky <= 1'b1;
        else if (start_r)   done_sticky <= 1'b0;
    end

    // Flags: rising edge of the engine flag sets the shell shadow; a FLAGS
    // read returns and clears. `armed` suppresses the uninitialised engine
    // flag regs before the first START (engine flags have no reset).
    reg        armed;
    reg [2:0]  flag_d, sticky;
    always @(posedge clk or negedge rstn) begin
        if (!rstn)      armed <= 1'b0;
        else if (eng_busy) armed <= 1'b1;
    end
    wire [2:0] eng_flags  = {eng_frame_error, eng_overflow, eng_underflow};
    wire [2:0] eng_flags_m = armed ? eng_flags : 3'b000;
    wire [2:0] flags_rise = eng_flags_m & ~flag_d;
    wire       flags_rd   = rd_done && (a_q == A_FLAGS);
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            flag_d <= 3'b000;
            sticky <= 3'b000;
        end else begin
            flag_d <= eng_flags_m;
            sticky <= (sticky | flags_rise) & (flags_rd ? 3'b000 : 3'b111);
        end
    end

    // Stall counters: exact handoff definition; cleared on an accepted START.
    reg [31:0] ld_stall, ul_stall;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            ld_stall <= 32'd0;
            ul_stall <= 32'd0;
        end else if (start_r) begin
            ld_stall <= 32'd0;
            ul_stall <= 32'd0;
        end else begin
            if (load_valid && !eng_load_ready)
                ld_stall <= ld_stall + 32'd1;
            if (eng_unload_valid && !unload_ready)
                ul_stall <= ul_stall + 32'd1;
        end
    end

    // ---------------- read mux -------------------------------------------
    wire [31:0] reg_rdata =
        (a_q == A_CTRL)     ? {30'd0, mode_r, 1'b0} :
        (a_q == A_STATUS)   ? {30'd0, eng_busy, done_sticky | eng_done} :
        (a_q == A_CHK)      ? eng_chk :
        (a_q == A_WRCNT)    ? eng_wr_count :
        (a_q == A_FRAMECYC) ? {16'd0, eng_frame_cycles} :
        (a_q == A_CYCLES)   ? {16'd0, eng_cycles} :
        (a_q == A_STAGE)    ? {29'd0, eng_stage} :
        (a_q == A_FLAGS)    ? {29'd0, sticky | flags_rise} :
        (a_q == A_LDSTALL)  ? ld_stall :
        (a_q == A_ULSTALL)  ? ul_stall :
        32'd0;

    assign hrdata    = dp_v ? reg_rdata : 32'd0;
    assign hreadyout = 1'b1;
    assign hresp     = 1'b0;

    // ---------------- observation fold (every engine output bit) ----------
    wire [31:0] unload_xor = eng_unload_data[31:0] ^ eng_unload_data[63:32] ^
                             eng_unload_data[95:64] ^ eng_unload_data[127:96];
    assign obs = eng_chk ^ eng_wr_count ^ rd_data ^ unload_xor
               ^ {16'd0, eng_frame_cycles} ^ {16'd0, eng_cycles}
               ^ {29'd0, eng_stage}
               ^ {31'd0, eng_unload_valid} ^ {31'd0, eng_load_ready}
               ^ {31'd0, eng_unload_frame_end} ^ {31'd0, eng_busy} ^ {31'd0, eng_done}
               ^ {29'd0, eng_underflow, eng_overflow, eng_frame_error};
endmodule

`default_nettype wire
