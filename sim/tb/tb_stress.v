`timescale 1ns / 1ps
// I/O STRESS through the 4-word path (one frame, FFT mode):
//   * load  underflow : load_valid deasserted for 3 cycles at group 10
//                       -> `underflow` must be 1 and no word may be lost
//   * unload backpressure: unload_ready pseudo-random for the whole UNLOAD
//                       -> no lost/extra words, `unloaded` == 1024
//   * mid-frame mode switch: ifft_mode flipped during RUN
//                       -> `frame_error` must be 1 and the frame must not change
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
    integer lg, un, mism, L;
    integer ufd, mfd;
    integer stall_cycles, stalled_groups;
    reg do_underflow = 1'b1, do_mode = 1'b1, do_stall = 1'b1, do_stall_rand = 1'b1;

    always @(negedge clk) begin
        if (do_stall && !do_stall_rand) unload_ready <= 1'b0;
        else if (do_stall && rstn && busy && (dut.st == 3'd4)) begin
            if (($random % 4) == 0) begin
                unload_ready <= 1'b0;
                stall_cycles = stall_cycles + 1;
            end else begin
                unload_ready <= 1'b1;
            end
        end
    end

    always @(posedge clk) begin
        if (rstn && unload_valid && unload_ready) begin
            for (L = 0; L < 4; L = L + 1) begin
                if (unload_data[32*L +: 32] !== gold[4*un + L]) begin
                    if (mism < 10)
                        $display("STRESS MISMATCH i=%0d got=%08x want=%08x",
                                 4*un + L, unload_data[32*L +: 32], gold[4*un + L]);
                    $fdisplay(mfd, "%0d %08x %08x", 4*un + L,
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
        lg = 0; un = 0; mism = 0;
        stall_cycles = 0; stalled_groups = 0;
        ufd = $fopen("stress_out.txt", "w");
        mfd = $fopen("stress_mism.txt", "w");
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 1;
        #100;
        if ($test$plusargs("no_underflow")) do_underflow = 1'b0;
        if ($test$plusargs("no_mode")) do_mode = 1'b0;
        if ($test$plusargs("no_stall")) do_stall = 1'b0;
        if ($test$plusargs("stall_zero")) begin do_stall = 1'b1; do_stall_rand = 1'b0; end
        @(negedge clk); start = 1;
        @(negedge clk); start = 0;
        while (lg < 1024) begin
            @(negedge clk);
            if (load_ready) begin
                // load underflow: 3 cycles with valid low at group 10
                if (lg == 10 && stalled_groups == 0 && do_underflow) begin
                    load_valid = 0;
                    $display("STRESS load underflow: deassert 3 cycles at group 10");
                    repeat (3) @(negedge clk);
                    stalled_groups = 1;
                end
                if (lg < 1024) begin
                    load_valid = 1;
                    load_data[31:0]   = vec[4*lg + 0];
                    load_data[63:32]  = vec[4*lg + 1];
                    load_data[95:64]  = vec[4*lg + 2];
                    load_data[127:96] = vec[4*lg + 3];
                    lg = lg + 1;
                end
            end else begin
                load_valid = 0;
            end
        end
        @(negedge clk);
        load_valid = 0;

        // mid-frame mode switch (during RUN)
        wait (dut.st == 3'd2);
        repeat (100) @(negedge clk);
        if (do_mode) begin
            ifft_mode = 1'b1;
            $display("STRESS mid-frame mode switch: ifft_mode -> 1 at RUN cycle %0d", dut.c);
        end
        wait (done == 1'b1);
        @(negedge clk); @(negedge clk);
        $fclose(ufd); $fclose(mfd);
        $display("STRESS flags underflow=%b overflow=%b frame_error=%b",
                 dut.underflow, dut.overflow, dut.frame_error);
        $display("STRESS unloaded=%0d stall_cycles=%0d mismatches=%0d frame_cycles=%0d writes=%0d chk=%08x",
                 un, stall_cycles, mism, frame_cycles, wr_count, chk_out);
        if (dut.underflow === 1'b1 && dut.frame_error === 1'b1 &&
            dut.overflow === 1'b1 && mism == 0 && un == 1024)
            $display("IO STRESS PASS");
        else
            $display("IO STRESS FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
