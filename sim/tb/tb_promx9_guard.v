// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Yakov Kuzmin
// R4 negative test: unsupported pROMX9 parameterization must hard-fail in sim.
`timescale 1ns/1ps
module tb_promx9_guard;
    reg clk = 0;
    wire [35:0] dout;
    pROMX9 #(.READ_MODE(1'b0), .BIT_WIDTH(18), .RESET_MODE("SYNC")) bad_width (
        .CLK(clk), .CE(1'b1), .OCE(1'b0), .RESET(1'b0),
        .AD(14'd0), .DO(dout)
    );
    initial begin
        #1 $display("UNEXPECTED: unsupported parameter was accepted");
        $finish;
    end
endmodule
