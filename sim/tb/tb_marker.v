`timescale 1ns / 1ps
// MARKER testbench: 4-word load / 4-word unload vs gold.hex, plus the DUT's own
// post-frame memory readback (carrier 2 for marker_gate.py).
//   out.txt       the unload stream (4 words per accepted group)
//   lane_mem.txt  M <addr> <data>  (natural-order readback, 1 cycle per address)
module tb_fft_prod;
    reg clk = 0, rstn = 0, start = 0;
    reg         load_valid = 0;
    reg  [127:0] load_data = 0;
    wire        load_ready;
    reg         unload_ready = 1;
    wire        unload_valid;
    wire [127:0] unload_data;
    wire        unload_frame_end;
    reg         ifft_mode = 0;
    reg  [11:0] rd_addr = 0;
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

    reg [31:0] vec [0:4095];
    reg [31:0] gold [0:4095];
    integer lg, un, mism, i, L;
    integer ufd, mfd, memfd;
    integer tot;                 // busy cycles from start to done = the frame

    always @(posedge clk) if (rstn && busy) tot = tot + 1;

    initial begin
        lg = 0;
        @(posedge rstn);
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
    end

    always @(posedge clk) begin
        if (rstn && unload_valid && unload_ready) begin
            for (L = 0; L < 4; L = L + 1) begin
                if (unload_data[32*L +: 32] !== gold[4*un + L]) begin
                    if (mism < 25)
                        $display("MISMATCH i=%0d got=%08x want=%08x",
                                 (4*un + L) % 4096, unload_data[32*L +: 32],
                                 gold[4*un + L]);
                    $fdisplay(mfd, "%0d %08x %08x", (4*un + L) % 4096,
                              unload_data[32*L +: 32], gold[4*un + L]);
                    mism = mism + 1;
                end
            end
            $fdisplay(ufd, "%0d %08x %08x %08x %08x", 4*un,
                      unload_data[31:0], unload_data[63:32],
                      unload_data[95:64], unload_data[127:96]);
            un = un + 1;
        end
    end

    initial begin
        mism = 0; un = 0; tot = 0;
        ufd = $fopen("out.txt", "w");
        mfd = $fopen("mism.txt", "w");
        memfd = $fopen("lane_mem.txt", "w");
        if ($test$plusargs("ifft")) ifft_mode = 1'b1;
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 1;
        #100;
        wait (done == 1'b1);
        @(negedge clk); @(negedge clk);
        // post-frame readback of buffer A through the DUT's own port
        if (!ifft_mode) begin
            rd_addr = 12'd0;
            for (i = 0; i < 4096; i = i + 1) begin
                @(posedge clk);
                #1 $fdisplay(memfd, "M %0d %08x", i, rd_data);
                @(negedge clk);
                rd_addr = i + 1;
            end
        end
        $fclose(ufd); $fclose(mfd); $fclose(memfd);
        $display("cycles=%0d mismatches=%0d writes=%0d chk=%08x",
                 cycles, mism, wr_count, chk_out);
        $display("frame_cycles=%0d unloaded=%0d frame_total=%0d", frame_cycles, un, tot);
        if (mism == 0 && un == 1024) $display("MARKER PASS");
        else $display("MARKER FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
