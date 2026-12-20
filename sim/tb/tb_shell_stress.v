`timescale 1ns / 1ps
// SHELL gates G8/G9/G11 (full frames through the shell):
//   frame 1 (stressed): load gap (underflow), unload_ready pseudo-random
//     (overflow + unload stalls), extra load_valid during RUN (load stalls),
//     mid-frame mode switch (frame_error), START-while-BUSY ignored (counters
//     not cleared). Flags are NOT read after frame 1.
//   frame 2 (clean full rate): read FLAGS early -> must still be 7 from frame 1
//     (sticky across the engine flag clear at START); second read -> 0; frame
//     completes clean; counters 0.
//   frame 3 (short): new frame, load_valid=0 -> underflow rising edge sets
//     FLAGS bit 0 again after the clear.
// TB-computed load/unload stall counts (same port formula, clear observed at
// the shell START pulse) are compared with the AHB-read counters.
module tb_shell_stress;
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
    integer frame_un = 0;
    integer total_un = 0;
    integer mism = 0;
    integer L;
    integer errors = 0;
    integer checks = 0;
    integer exp_ld = 0, exp_ul = 0;
    integer inject_done = 0;
    integer stress_unload = 0;
    integer fend_total = 0;
    reg [15:0] lfsr_tb = 16'hace1;
    reg [31:0] rdata;

    // ---- TB-computed stall counters (mirror of the shell definition) ----
    always @(posedge clk) begin
        if (!rstn) begin
            exp_ld = 0; exp_ul = 0;
        end else if (dut.start_r) begin
            exp_ld = 0; exp_ul = 0;
        end else begin
            if (load_valid && !load_ready) exp_ld = exp_ld + 1;
            if (unload_valid && !unload_ready) exp_ul = exp_ul + 1;
        end
    end

    // ---- deterministic pseudo-random unload_ready (only while stressed) ----
    always @(negedge clk) begin
        if (!rstn) begin
            lfsr_tb <= 16'hace1;
            unload_ready <= 1'b1;
        end else if (stress_unload && (dut.u_eng.st == 3'd4)) begin
            lfsr_tb <= {lfsr_tb[14:0], lfsr_tb[15]^lfsr_tb[13]^lfsr_tb[12]^lfsr_tb[10]};
            unload_ready <= |lfsr_tb[2:0];
        end else begin
            unload_ready <= 1'b1;
        end
    end

    // ---- unload checker (both full frames, same gold) ----
    always @(posedge clk) begin
        if (rstn && unload_valid && unload_ready) begin
            for (L = 0; L < 4; L = L + 1) begin
                if (unload_data[32*L +: 32] !== gold[4*frame_un + L]) begin
                    if (mism < 12)
                        $display("STRESS MISMATCH i=%0d got=%08x want=%08x",
                                 4*frame_un + L, unload_data[32*L +: 32],
                                 gold[4*frame_un + L]);
                    mism = mism + 1;
                end
            end
            frame_un = frame_un + 1;
            total_un = total_un + 1;
        end
        if (rstn && unload_frame_end) fend_total = fend_total + 1;
    end

    function [127:0] grp(input integer k);
        begin
            grp = {vec[4*k+3], vec[4*k+2], vec[4*k+1], vec[4*k+0]};
        end
    endfunction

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

    // ---- load driver: one group per handshake; optional gap at group 10
    //      and 6 extra valid cycles during RUN (load stalls) ----
    task drive_frame(input integer stress);
        begin
            @(negedge clk);
            lg = 0;
            load_data = grp(0);
            load_valid = 1'b1;
            while (lg < 1024) begin
                @(posedge clk);
                if (load_valid && load_ready) begin
                    lg = lg + 1;
                    @(negedge clk);
                    if (lg >= 1024) begin
                        load_valid = 1'b0;
                    end else if (stress && (lg == 10)) begin
                        load_valid = 1'b0;
                        load_data = grp(10);
                        repeat (3) @(negedge clk);
                        load_valid = 1'b1;
                    end else begin
                        load_data = grp(lg);
                    end
                end
            end
            if (stress) begin
                wait (dut.u_eng.st == 3'd2);   // RUN
                @(negedge clk);
                load_valid = 1'b1;
                repeat (6) @(negedge clk);
                load_valid = 1'b0;
                inject_done = 1;
            end
        end
    endtask

    integer base_un;
    integer exp_ld_snap;

    initial begin
        $readmemh("vec_in.hex", vec);
        $readmemh("gold.hex", gold);
        if ((^vec[0] === 1'bx) || (^gold[0] === 1'bx)) begin
            $display("HEX LOAD FAIL"); $finish;
        end
        #100 rstn = 0; #100 rstn = 1; #100;

        // ---------------- frame 1: stressed ----------------
        frame_un = 0; mism = 0; total_un = 0; inject_done = 0;
        stress_unload = 1;
        fork
            drive_frame(1);
            begin
                ahb_write(32'h00, 32'h0000_0001);   // START, FFT
                wait (dut.u_eng.st == 3'd2);         // RUN
                wait (inject_done == 1);
                exp_ld_snap = exp_ld;
                $display("STRESS frame1 mid: exp_ld=%0d exp_ul=%0d", exp_ld, exp_ul);
                ahb_read(32'h20, rdata);
                chk32("frame1 mid LDSTALL", rdata, exp_ld_snap);
                ahb_write(32'h00, 32'h0000_0002);   // mode=1 mid-frame
                repeat (2) @(negedge clk);
                ahb_write(32'h00, 32'h0000_0001);   // START while BUSY (ignored), mode=0
                repeat (2) @(negedge clk);
                ahb_read(32'h04, rdata);
                chk32("frame1 mid STATUS busy", rdata & 32'h3, 32'h2);
                ahb_read(32'h20, rdata);
                chk32("frame1 mid LDSTALL after ignored START", rdata, exp_ld_snap);
            end
        join
        wait (dut.u_eng.done === 1'b1);
        @(negedge clk); @(negedge clk);
        ahb_read(32'h04, rdata);
        chk32("frame1 STATUS done", rdata & 32'h3, 32'h1);
        ahb_read(32'h20, rdata);
        chk32("frame1 final LDSTALL", rdata, exp_ld);
        ahb_read(32'h24, rdata);
        chk32("frame1 final ULSTALL", rdata, exp_ul);
        $display("STRESS frame1 final: unloaded=%0d total_un=%0d mismatches=%0d exp_ld=%0d exp_ul=%0d frame_end_total=%0d",
                 frame_un, total_un, mism, exp_ld, exp_ul, fend_total);
        if (frame_un != 1024) begin errors = errors + 1; $display("CHK FAIL frame1 unloaded %0d", frame_un); end
        if (exp_ld != 6)      begin errors = errors + 1; $display("CHK FAIL frame1 exp_ld %0d", exp_ld); end
        if (exp_ul <= 0)      begin errors = errors + 1; $display("CHK FAIL frame1 exp_ul not > 0"); end
        if (mism != 0)        begin errors = errors + 1; $display("CHK FAIL frame1 mismatches %0d", mism); end

        // ---------------- frame 2: clean, flags persisted from frame 1 ----
        frame_un = 0; inject_done = 0; stress_unload = 0;
        fork
            drive_frame(0);
            begin
                ahb_write(32'h00, 32'h0000_0001);   // START, FFT (mode was 0)
                repeat (12) @(negedge clk);
                ahb_read(32'h1C, rdata);
                chk32("frame2 FLAGS persisted from frame1", rdata, 32'h7);
                ahb_read(32'h1C, rdata);
                chk32("frame2 FLAGS cleared", rdata, 32'h0);
            end
        join
        wait (dut.u_eng.done === 1'b1);
        @(negedge clk); @(negedge clk);
        ahb_read(32'h04, rdata);
        chk32("frame2 STATUS done", rdata & 32'h3, 32'h1);
        ahb_read(32'h1C, rdata);
        chk32("frame2 FLAGS end clean", rdata, 32'h0);
        ahb_read(32'h20, rdata);
        chk32("frame2 LDSTALL clean", rdata, exp_ld);
        chk32("frame2 LDSTALL zero", rdata, 32'h0);
        ahb_read(32'h24, rdata);
        chk32("frame2 ULSTALL clean", rdata, exp_ul);
        chk32("frame2 ULSTALL zero", rdata, 32'h0);
        $display("STRESS frame2 final: unloaded=%0d mismatches=%0d exp_ld=%0d exp_ul=%0d",
                 frame_un, mism, exp_ld, exp_ul);
        if (frame_un != 1024) begin errors = errors + 1; $display("CHK FAIL frame2 unloaded %0d", frame_un); end
        if (mism != 0)        begin errors = errors + 1; $display("CHK FAIL frame2 mismatches %0d", mism); end

        // ---------------- frame 3: short, underflow rising edge after clear
        stress_unload = 0;
        load_valid = 1'b0;
        ahb_write(32'h00, 32'h0000_0001);   // START, FFT
        repeat (8) @(negedge clk);
        ahb_read(32'h1C, rdata);
        chk32("frame3 FLAGS new underflow", rdata, 32'h1);
        ahb_read(32'h1C, rdata);
        chk32("frame3 FLAGS cleared", rdata, 32'h0);

        $display("SHELL_STRESS checks=%0d errors=%0d mism=%0d total_un=%0d",
                 checks, errors, mism, total_un);
        if (errors == 0) $display("SHELL_STRESS PASS");
        else             $display("SHELL_STRESS FAIL");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("SHELL_STRESS TIMEOUT");
        $finish;
    end
endmodule
