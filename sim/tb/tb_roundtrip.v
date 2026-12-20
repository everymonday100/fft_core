`timescale 1ns / 1ps
// Roundtrip THROUGH THE 4-WORD PATH, both frames:
//   frame 1  FFT   over vec_in.hex      -> unload stream captured into spec[]
//   frame 2  IFFT  over spec[]          -> compared with gold.hex
// gold.hex must be gold_roundtrip_<vector>.hex (IFFT(FFT(x)), round(x/N)).
//
// This exercises the 4-word load twice, the 4-word unload twice, the IFFT
// conjugate on load AND on readback, and the unload->load handoff.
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

    reg [31:0] vec  [0:4095];
    reg [31:0] gold [0:4095];
    reg [31:0] spec [0:4095];
    reg [31:0] out2 [0:4095];
    integer lg, un, mism, i, L;
    integer frame_sel;
    reg [15:0] fc1, fc2;
    integer ufd, mfd;

    // unload checker: frame 0 -> spec[], frame 1 -> compare with gold
    always @(posedge clk) begin
        if (rstn && unload_valid && unload_ready) begin
            if (frame_sel == 0) begin
                for (L = 0; L < 4; L = L + 1)
                    spec[4*un + L] = unload_data[32*L +: 32];
            end else begin
                for (L = 0; L < 4; L = L + 1) begin
                    out2[4*un + L] = unload_data[32*L +: 32];
                    if (unload_data[32*L +: 32] !== gold[4*un + L]) begin
                        if (mism < 20)
                            $display("RT MISMATCH i=%0d got=%08x want=%08x",
                                     4*un + L, unload_data[32*L +: 32], gold[4*un + L]);
                        $fdisplay(mfd, "%0d %08x %08x", 4*un + L,
                                  unload_data[32*L +: 32], gold[4*un + L]);
                        mism = mism + 1;
                    end
                end
                $fdisplay(ufd, "%0d %08x %08x %08x %08x", 4*un,
                          unload_data[31:0], unload_data[63:32],
                          unload_data[95:64], unload_data[127:96]);
            end
            un = un + 1;
        end
    end

    task drive_frame(input integer use_spec);
        begin
            lg = 0;
            while (lg < 1024) begin
                @(negedge clk);
                if (load_ready) begin
                    load_valid = 1;
                    load_data[31:0]   = use_spec ? spec[4*lg + 0] : vec[4*lg + 0];
                    load_data[63:32]  = use_spec ? spec[4*lg + 1] : vec[4*lg + 1];
                    load_data[95:64]  = use_spec ? spec[4*lg + 2] : vec[4*lg + 2];
                    load_data[127:96] = use_spec ? spec[4*lg + 3] : vec[4*lg + 3];
                    lg = lg + 1;
                end else begin
                    load_valid = 0;
                end
            end
            @(negedge clk);
            load_valid = 0;
        end
    endtask

    initial begin
        mism = 0; un = 0; frame_sel = 0; fc1 = 0; fc2 = 0;
        ufd = $fopen("rt_out.txt", "w");
        mfd = $fopen("rt_mism.txt", "w");
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 1;
        #100;

        // ---------------- frame 1: FFT ----------------
        ifft_mode = 0;
        @(negedge clk); start = 1;
        @(negedge clk); start = 0;
        drive_frame(0);
        wait (done == 1'b1);
        fc1 = frame_cycles;
        @(negedge clk); @(negedge clk);
        $display("FRAME1 FFT  unloads=%0d frame_cycles=%0d chk=%08x", un, fc1, chk_out);

        // ---------------- frame 2: IFFT over the captured spectrum ----
        frame_sel = 1; un = 0;
        ifft_mode = 1;
        @(negedge clk); start = 1;
        @(negedge clk); start = 0;
        wait (busy == 1'b1);
        drive_frame(1);
        wait (done == 1'b1);
        fc2 = frame_cycles;
        @(negedge clk); @(negedge clk);
        $fclose(ufd); $fclose(mfd);

        $display("FRAME2 IFFT unloads=%0d frame_cycles=%0d mismatches=%0d chk=%08x",
                 un, fc2, mism, chk_out);
        // max |error| in LSB over all words/components
        begin : maxerr
            integer k, e, emax;
            reg signed [15:0] a, b;
            emax = 0;
            for (k = 0; k < 4096; k = k + 1) begin
                for (L = 0; L < 2; L = L + 1) begin
                    a = out2[k][16*L +: 16];
                    b = gold[k][16*L +: 16];
                    e = a - b;
                    if (e < 0) e = -e;
                    if (e > emax) emax = e;
                end
            end
            $display("ROUNDTRIP max_err_lsb=%0d", emax);
        end
        if (mism == 0 && un == 1024) $display("ROUNDTRIP PASS");
        else $display("ROUNDTRIP FAIL");
        $finish;
    end

    initial begin
        #40_000_000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
