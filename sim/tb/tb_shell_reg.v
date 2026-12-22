`timescale 1ns / 1ps
// SHELL gate G7/G8 (short, AHB-only around a partial frame):
//   AHB-Lite protocol + register map + reset values + mode RW + START W1P /
//   start-while-busy ignore + sub-word/unmapped writes + HREADYIN wait +
//   flags sticky / clear-on-read / no re-set while the engine flag stays high /
//   re-set after clear in a new frame.
module tb_shell_reg;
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

    integer errors = 0;
    integer checks = 0;
    reg [31:0] rdata;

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

    // ---- AHB-Lite word transfer, zero-wait, one transfer per call ----
    task ahb_write(input [31:0] addr, input [31:0] data, input [2:0] size);
        begin
            @(negedge clk);
            hsel = 1; htrans = 2'b10; hwrite = 1; hsize = size;
            haddr = addr; hwdata = 32'h0;
            @(negedge clk);
            hsel = 0; htrans = 0; hwrite = 0; hsize = 3'b010; haddr = 0;
            hwdata = data;
            @(negedge clk);
            hwdata = 0;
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

    // read with HREADYIN low for `waitc` cycles in the data phase; check HRDATA
    // stays the same during the wait; returns the value seen at completion.
    task ahb_read_wait(input [31:0] addr, input integer waitc, output [31:0] data);
        integer i;
        reg [31:0] first;
        begin
            @(negedge clk);
            hsel = 1; htrans = 2'b10; hwrite = 0; hsize = 3'b010; haddr = addr;
            @(negedge clk);
            hsel = 0; htrans = 0; haddr = 0;
            hreadyin = 0;
            #1 first = hrdata;
            for (i = 0; i < waitc; i = i + 1) begin
                @(negedge clk);
                if (hrdata !== first) begin
                    errors = errors + 1;
                    $display("CHK FAIL HREADY wait hrdata moved %08x -> %08x", first, hrdata);
                end
            end
            hreadyin = 1;
            #1 data = hrdata;
            @(negedge clk);
        end
    endtask

    task ahb_write_wait(input [31:0] addr, input [31:0] data, input integer waitc);
        integer i;
        begin
            @(negedge clk);
            hsel = 1; htrans = 2'b10; hwrite = 1; hsize = 3'b010;
            haddr = addr; hwdata = 32'h0;
            @(negedge clk);
            hsel = 0; htrans = 0; hwrite = 0; haddr = 0;
            hreadyin = 0; hwdata = data;
            for (i = 0; i < waitc; i = i + 1) begin
                @(negedge clk);
                // HWDATA is held (master contract)
            end
            hreadyin = 1;
            @(negedge clk);
            hwdata = 0;
        end
    endtask

    task do_reset;
        begin
            rstn = 0; hsel = 0; htrans = 0; hwrite = 0; hwdata = 0; haddr = 0;
            hreadyin = 1; load_valid = 0; unload_ready = 1;
            #100 rstn = 1; #100;
        end
    endtask

    initial begin
        do_reset;
        chk32("HREADYOUT", {31'd0, hreadyout}, 1);
        chk32("HRESP", {31'd0, hresp}, 0);

        // ---- reset values ----
        ahb_read(32'h00, rdata); chk32("reset CTRL", rdata, 0);
        ahb_read(32'h04, rdata); chk32("reset STATUS", rdata, 0);
        ahb_read(32'h08, rdata); chk32("reset CHK_OUT", rdata, 0);
        ahb_read(32'h0C, rdata); chk32("reset WR_COUNT", rdata, 0);
        ahb_read(32'h14, rdata); chk32("reset CYCLES", rdata, 0);
        ahb_read(32'h18, rdata); chk32("reset STAGE_O", rdata, 0);
        ahb_read(32'h1C, rdata); chk32("reset FLAGS", rdata, 0);
        ahb_read(32'h20, rdata); chk32("reset LDSTALL", rdata, 0);
        ahb_read(32'h24, rdata); chk32("reset ULSTALL", rdata, 0);

        // ---- CTRL mode RW, START reads 0 ----
        ahb_write(32'h00, 32'h0000_0002, 3'b010);
        ahb_read(32'h00, rdata); chk32("CTRL mode=1", rdata, 2);
        ahb_write(32'h00, 32'h0000_0000, 3'b010);
        ahb_read(32'h00, rdata); chk32("CTRL mode=0", rdata, 0);

        // ---- unmapped write ignored ----
        ahb_write(32'h28, 32'hdead_beef, 3'b010);
        ahb_read(32'h28, rdata); chk32("unmapped 0x28", rdata, 0);
        ahb_read(32'h00, rdata); chk32("CTRL after unmapped", rdata, 0);

        // ---- sub-word write ignored (byte write to CTRL) ----
        ahb_write(32'h00, 32'h0000_0003, 3'b000);
        ahb_read(32'h00, rdata); chk32("CTRL after byte write", rdata, 0);
        ahb_read(32'h04, rdata); chk32("STATUS after byte START", rdata, 0);

        // ---- HREADYIN wait on a write: mode commits once, value correct ----
        ahb_write_wait(32'h00, 32'h0000_0002, 3);
        ahb_read(32'h00, rdata); chk32("CTRL mode=1 after write-wait", rdata, 2);
        ahb_write(32'h00, 32'h0000_0000, 3'b010);

        // ---- pre-start load stall counter (IDLE: load_ready=0) ----
        @(negedge clk); load_valid = 1;
        repeat (4) @(negedge clk);
        load_valid = 0;
        @(negedge clk);
        ahb_read(32'h20, rdata); chk32("LDSTALL before START", rdata, 4);

        // ---- START: accepted, counters cleared, engine busy ----
        ahb_write(32'h00, 32'h0000_0001, 3'b010);   // START, FFT
        repeat (6) @(negedge clk);
        ahb_read(32'h04, rdata); chk32("STATUS busy after START", rdata, 2);
        ahb_read(32'h20, rdata); chk32("LDSTALL cleared by START", rdata, 0);
        ahb_read(32'h24, rdata); chk32("ULSTALL cleared by START", rdata, 0);
        chk32("load_ready in LOAD", {31'd0, load_ready}, 1);

        // ---- mid-frame mode switch -> frame_error; underflow already set
        //      (engine in LOAD with load_valid=0 through these cycles) ----
        ahb_write(32'h00, 32'h0000_0003, 3'b010);   // mode=1, START ignored while busy
        repeat (3) @(negedge clk);
        ahb_read(32'h04, rdata); chk32("STATUS still busy", rdata, 2);
        ahb_read(32'h00, rdata); chk32("CTRL mode=1 readback", rdata, 2);
        ahb_read(32'h1C, rdata); chk32("FLAGS underflow+frame_error", rdata, 5);

        // ---- clear-on-read: second read is 0 while engine flags stay high ----
        ahb_read(32'h1C, rdata); chk32("FLAGS cleared (engine flag still high)", rdata, 0);

        // ---- HREADYIN wait on FLAGS read: not cleared while stalled, HRDATA
        //      held; mode=0 write (mid-frame) keeps frame_error sticky only
        //      once; then read FLAGS -> 0 because no new rising edge ----
        ahb_write(32'h00, 32'h0000_0001, 3'b010);   // mode=0, START ignored
        repeat (2) @(negedge clk);
        ahb_read_wait(32'h1C, 3, rdata); chk32("FLAGS read with wait (no new edge)", rdata, 0);
        ahb_read(32'h1C, rdata); chk32("FLAGS after wait read", rdata, 0);

        // ---- reset, new frame: underflow rising edge sets sticky again ----
        do_reset;
        ahb_read(32'h1C, rdata); chk32("FLAGS reset", rdata, 0);
        ahb_write(32'h00, 32'h0000_0001, 3'b010);
        repeat (8) @(negedge clk);
        ahb_read(32'h1C, rdata); chk32("FLAGS new frame underflow", rdata, 1);
        ahb_read(32'h1C, rdata); chk32("FLAGS cleared again", rdata, 0);

        // ---- status DONE stays 0 (no full frame) ----
        ahb_read(32'h04, rdata); chk32("STATUS busy no done", rdata, 2);

        $display("SHELL_REG checks=%0d errors=%0d", checks, errors);
        if (errors == 0) $display("SHELL_REG PASS");
        else             $display("SHELL_REG FAIL");
        $finish;
    end

    initial begin
        #2_000_000;
        $display("SHELL_REG TIMEOUT");
        $finish;
    end
endmodule
