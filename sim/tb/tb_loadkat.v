`timescale 1ns / 1ps
// LOAD-COVERAGE KAT, TB-ONLY taps (no instrumentation inside the DUT).
//
// Taps every bank instance's write ports (we/waddr/wdata) with a CONSTANT
// generate index, sampled on always @(posedge clk) while the FSM is in LOAD or
// LOAD_FLUSH - i.e. exactly the writes the bank array applies at that edge.
// Each applied write is dumped as  LO <bank> <off> <data>; the coverage and the
// data check (cell -> word k -> vec_in.hex[k]) are done offline.
module tb_fft_prod;
    reg clk = 0, rstn = 0, start = 0;
    reg         load_valid = 0;
    reg  [127:0] load_data = 0;
    wire        load_ready;
    localparam         unload_ready = 1'b1;
    wire        unload_valid;
    wire [127:0] unload_data;
    wire        unload_frame_end;
    localparam         ifft_mode = 1'b0;
    localparam [11:0]  rd_addr = 12'd0;
    wire [31:0] rd_data;
    wire        done, busy;
    wire [15:0] cycles, frame_cycles;
    wire [2:0]  stage_o;
    wire [31:0] wr_count, chk_out;

    always #10 clk = ~clk;

    fft_engine_benes dut (
        .clk(clk), .rstn(rstn),
        .load_valid(load_valid), .load_ready(load_ready), .load_data(load_data),
        .unload_valid(unload_valid), .unload_ready(unload_ready),
        .unload_data(unload_data), .unload_frame_end(unload_frame_end),
        .frame_cycles(frame_cycles),
        .ifft_mode(ifft_mode),
        .start(start), .done(done), .busy(busy),
        .rd_addr(rd_addr), .rd_data(rd_data),
        .cycles(cycles), .stage_o(stage_o),
        .wr_count(wr_count), .chk_out(chk_out)
    );

    integer lfd;
    integer nwrite;
    initial begin
        nwrite = 0;
        lfd = $fopen("load_writes.txt", "w");
    end

    // ---- per-bank write tap, constant generate index ---------------------
    genvar gk;
    generate
        for (gk = 0; gk < 32; gk = gk + 1) begin : tap
            always @(posedge clk) begin
                if (rstn && (dut.st == 3'd1 || dut.st == 3'd6) &&
                    dut.u_ba.banks[gk].u_bank.we) begin
                    $fdisplay(lfd, "LO %0d %0d %08x", gk,
                              dut.u_ba.banks[gk].u_bank.waddr,
                              dut.u_ba.banks[gk].u_bank.wdata);
                    nwrite = nwrite + 1;
                end
            end
        end
    endgenerate

    reg [31:0] vec [0:4095];
    reg [31:0] gold [0:4095];
    integer lg;

    initial begin
        lg = 0;
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 1;
        #100;
        @(negedge clk);
        start = 1;
        @(negedge clk);
        start = 0;
        while (lg < 1024) begin
            @(negedge clk);
            if (load_ready) begin
                load_valid = 1;
                load_data[31:0]   = vec[4*lg + 0];
                load_data[63:32]  = vec[4*lg + 1];
                load_data[95:64]  = vec[4*lg + 2];
                load_data[127:96] = vec[4*lg + 3];
                lg = lg + 1;
            end else begin
                load_valid = 0;
            end
        end
        @(negedge clk);
        load_valid = 0;
        wait (done == 1'b1);
        @(negedge clk);
        $fclose(lfd);
        $display("LOADKAT writes=%0d groups=%0d cycles=%0d writes_engine=%0d",
                 nwrite, lg, cycles, wr_count);
        $finish;
    end

    initial begin
        #20_000_000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
