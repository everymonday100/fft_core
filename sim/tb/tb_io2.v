`timescale 1ns / 1ps
// C_IO2 testbench: 4-word load / 4-word unload, memory compare vs gold.hex.
//   +ifft  -> IFFT mode (else FFT)
//   +stall -> random load/unload backpressure (stress)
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

    reg scan_req = 1'b0;
    always @(posedge clk) begin
        if (rstn && (dut.st == 3'd2)) scan_req <= 1'b1;
        else scan_req <= 1'b0;
    end

    reg [31:0] vec [0:4095];
    reg [31:0] gold [0:4095];
    integer lg, un, mism, i, L;
    integer ofld_n = 0;
    reg ofld_on = 1'b1;
    integer ufd;
    integer mfd;
    reg stall;

    // ---- 4-word load driver: one group per accepted cycle ------------------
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

    // ---- 4-word unload checker -------------------------------------------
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

    // ---- optional backpressure stress ------------------------------------
    always @(negedge clk) if (stall) begin
        unload_ready <= ($random % 4) != 0;
    end

    initial begin
        mism = 0; un = 0;
        ufd = $fopen("out.txt", "w");
        mfd = $fopen("mism.txt", "w");
        stall = 0;
        if ($test$plusargs("ifft")) ifft_mode = 1'b1;
        if ($test$plusargs("stall")) stall = 1;
        $display("MODE %s%s", ifft_mode ? "IFFT" : "FFT",
                 stall ? " +STALL" : "");
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 1;
        #100;
        wait (done == 1'b1);
        @(negedge clk);
        @(negedge clk);
        $fclose(mfd);
        $fclose(ufd);
        $display("cycles=%0d mismatches=%0d writes=%0d chk=%08x",
                 cycles, mism, wr_count, chk_out);
        $display("frame_cycles=%0d unloaded=%0d frame_end_seen=%0d",
                 frame_cycles, un, un);
        if (mism == 0 && un == 1024) $display("FFT RESULT PASS");
        else $display("FFT RESULT FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
