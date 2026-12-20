`timescale 1ns / 1ps
// SHELL gate G10 (width adapter + full-rate frame) and G7 end-state:
// one full FFT frame at 128 bit = 4 words/cycle through fft_shell, AHB start,
// unload_ready=1, load_valid=1 every LOAD cycle. Compares the 1024 unload
// groups with gold.hex (4096/4096 words), checks the shell/engine boundary
// words are identical (identity 4x32 -> 128), measures busy cycles, reads the
// register map after DONE.
module tb_shell_stream;
    reg clk = 0, rstn = 0;
    always #10 clk = ~clk;

    reg        load_valid = 0;
    reg [127:0] load_data = 0;
    wire       load_ready;
    wire       unload_valid;
    reg        unload_ready = 1;
    wire [127:0] unload_data;
    wire       unload_frame_end;

    reg        hsel = 0;
    reg [31:0] haddr = 0;
    reg [1:0]  htrans = 0;
    reg        hwrite = 0;
    reg [2:0]  hsize = 3'b010;
    reg [31:0] hwdata = 0;
    reg        hreadyin = 1;
    wire [31:0] hrdata;
    wire       hreadyout, hresp;

    reg [11:0] rd_addr = 0;
    wire [31:0] rd_data, obs;

    fft_shell dut (
        .clk(clk), .rstn(rstn),
        .load_valid(load_valid), .load_ready(load_ready), .load_data(load_data),
        .unload_valid(unload_valid), .unload_ready(unload_ready),
        .unload_data(unload_data), .unload_frame_end(unload_frame_end),
        .hsel(hsel), .haddr(haddr), .htrans(htrans), .hwrite(hwrite),
        .hsize(hsize), .hwdata(hwdata), .hreadyin(hreadyin),
        .hrdata(hrdata), .hreadyout(hreadyout), .hresp(hresp),
        .rd_addr(rd_addr), .rd_data(rd_data), .obs(obs)
    );

    reg [31:0] vec  [0:4095];
    reg [31:0] gold [0:4095];
    integer lg = 0;
    integer un = 0;
    integer mism = 0;
    integer L;
    integer errors = 0;
    integer checks = 0;
    integer busy_cycles = 0;
    integer cyc = 0;
    integer cyc_req_start = 0;
    integer cyc_done = 0;
    integer width_checks = 0;
    integer width_mism = 0;
    integer fend_cnt = 0;
    integer ufd, ofd;
    reg [31:0] rdata;

    always @(posedge clk) cyc = cyc + 1;
    always @(posedge clk) if (rstn && dut.u_eng.busy) busy_cycles = busy_cycles + 1;

    // ---- full-rate load driver: one 4-word group per accepted cycle ----
    always @(posedge clk) begin
        if (rstn && load_valid && load_ready) begin
            // identity at the shell/engine load boundary
            width_checks = width_checks + 1;
            if (dut.u_eng.load_data !== load_data) width_mism = width_mism + 1;
            if (lg < 1023) begin
                lg <= lg + 1;
                load_data <= {vec[4*(lg+1)+3], vec[4*(lg+1)+2],
                              vec[4*(lg+1)+1], vec[4*(lg+1)+0]};
            end else begin
                lg <= lg + 1;
                load_valid <= 1'b0;
            end
        end
    end

    // ---- unload checker + width identity at the unload boundary ----
    always @(posedge clk) begin
        if (rstn && unload_valid && unload_ready) begin
            width_checks = width_checks + 1;
            if (dut.u_eng.unload_data !== unload_data) width_mism = width_mism + 1;
            if (dut.u_eng.unload_valid !== unload_valid) width_mism = width_mism + 1;
            for (L = 0; L < 4; L = L + 1) begin
                if (unload_data[32*L +: 32] !== gold[4*un + L]) begin
                    if (mism < 12)
                        $display("STREAM MISMATCH i=%0d got=%08x want=%08x",
                                 4*un + L, unload_data[32*L +: 32], gold[4*un + L]);
                    mism = mism + 1;
                end
            end
            $fdisplay(ufd, "%0d %08x %08x %08x %08x", 4*un,
                      unload_data[31:0], unload_data[63:32],
                      unload_data[95:64], unload_data[127:96]);
            un = un + 1;
        end
        if (rstn && unload_frame_end) fend_cnt = fend_cnt + 1;
    end

    task chk32(input [511:0] name, input [31:0] got, input [31:0] exp);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("CHK FAIL %0s got=%08x exp=%08x", name, got, exp);
            end else begin
                $display("CHK PASS %0s = %08x", name, got);
            end
        end
    endtask

    task ahb_read(input [31:0] addr, output [31:0] data);
        begin
            @(negedge clk);
            hsel = 1; htrans = 2'b10; hwrite = 0; hsize = 3'b010; haddr = addr;
            @(negedge clk);
            hsel = 0; htrans = 0; haddr = 0;
            #1 data = hrdata;
            @(negedge clk);
        end
    endtask

    task ahb_write(input [31:0] addr, input [31:0] data);
        begin
            @(negedge clk);
            hsel = 1; htrans = 2'b10; hwrite = 1; hsize = 3'b010;
            haddr = addr; hwdata = 32'h0;
            @(negedge clk);
            hsel = 0; htrans = 0; hwrite = 0; haddr = 0;
            hwdata = data;
            @(negedge clk);
            hwdata = 0;
        end
    endtask

    initial begin
        ufd = $fopen("out.txt", "w");
        ofd = $fopen("stream_summary.txt", "w");
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 0; #100 rstn = 1; #100;

        // present group 0 continuously; the handshake starts only in LOAD
        @(negedge clk);
        load_valid = 1;
        load_data = {vec[3], vec[2], vec[1], vec[0]};
        lg = 0;

        cyc_req_start = cyc;
        ahb_write(32'h00, 32'h0000_0001);   // START, FFT mode

        wait (dut.u_eng.done === 1'b1);
        cyc_done = cyc;
        @(negedge clk); @(negedge clk);

        $display("STREAM busy_cycles=%0d lg=%0d unloaded=%0d mismatches=%0d frame_end=%0d",
                 busy_cycles, lg, un, mism, fend_cnt);
        $display("STREAM ahb_start_to_done_cycles=%0d width_checks=%0d width_mismatches=%0d",
                 cyc_done - cyc_req_start, width_checks, width_mism);

        // ---- register map at end of frame ----
        ahb_read(32'h00, rdata); chk32("CTRL after done", rdata, 0);
        ahb_read(32'h04, rdata); chk32("STATUS done", rdata, 1);
        ahb_read(32'h08, rdata); chk32("CHK_OUT", rdata, 32'hfde2fdad);
        ahb_read(32'h08, rdata); chk32("CHK_OUT vs engine", rdata, dut.u_eng.chk_out);
        ahb_read(32'h0C, rdata); chk32("WR_COUNT", rdata, 32'd24576);
        // Intrinsic clean full-rate frame: LOAD 1024 + FLUSH 1 + UNLOAD 1026 = 2051.
        // The accepted tb_marker reading of 2052 includes one startup LOAD cycle
        // with load_valid low (its driver waits for load_ready at a negedge).
        ahb_read(32'h10, rdata); chk32("FRAME_CYCLES clean full rate", rdata, 32'd2051);
        ahb_read(32'h10, rdata); chk32("FRAME_CYCLES vs engine", rdata, {16'd0, dut.u_eng.frame_cycles});
        ahb_read(32'h14, rdata); chk32("CYCLES", rdata, 32'd1239);
        ahb_read(32'h18, rdata); chk32("STAGE_O vs engine", rdata, {29'd0, dut.u_eng.stage_o});
        ahb_read(32'h1C, rdata); chk32("FLAGS clean full rate", rdata, 0);
        ahb_read(32'h20, rdata); chk32("LOAD_STALL_CYCLES clean", rdata, 0);
        ahb_read(32'h24, rdata); chk32("UNLOAD_STALL_CYCLES clean", rdata, 0);
        ahb_read(32'h18, rdata); $fdisplay(ofd, "stage_o=%0d", rdata);

        if (mism != 0) errors = errors + 1;
        if (un != 1024) errors = errors + 1;
        if (lg != 1024) errors = errors + 1;
        if (busy_cycles != 3292) errors = errors + 1;
        if (fend_cnt != 1) errors = errors + 1;
        if (width_mism != 0) errors = errors + 1;
        $fclose(ufd); $fclose(ofd);
        $display("SHELL_STREAM checks=%0d errors=%0d mismatches=%0d unloaded=%0d busy=%0d",
                 checks, errors, mism, un, busy_cycles);
        if (errors == 0) $display("SHELL_STREAM PASS");
        else             $display("SHELL_STREAM FAIL");
        $finish;
    end

    initial begin
        #20_000_000;
        $display("SHELL_STREAM TIMEOUT");
        $finish;
    end
endmodule
