// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Yakov Kuzmin
//
// Project-authored, simulation-only functional model for the fixed pROMX9
// configuration used by the C_IO2 fft_shell RTL: READ_MODE=0, BIT_WIDTH=36.
// This is NOT a Gowin primitive, must NOT be included in rtl/filelist.f or
// sent to synthesis, and is not a copy of the vendor simulation library.
// See docs/PRIMITIVE_SPEC.md and NOTICE.
`timescale 1ns/1ps
module pROMX9 #(
    parameter READ_MODE = 1'b0,
    parameter BIT_WIDTH = 36,
    parameter RESET_MODE = "SYNC",
    parameter [287:0] INIT_RAM_00 = 288'd0,
    parameter [287:0] INIT_RAM_01 = 288'd0,
    parameter [287:0] INIT_RAM_02 = 288'd0,
    parameter [287:0] INIT_RAM_03 = 288'd0,
    parameter [287:0] INIT_RAM_04 = 288'd0,
    parameter [287:0] INIT_RAM_05 = 288'd0,
    parameter [287:0] INIT_RAM_06 = 288'd0,
    parameter [287:0] INIT_RAM_07 = 288'd0,
    parameter [287:0] INIT_RAM_08 = 288'd0,
    parameter [287:0] INIT_RAM_09 = 288'd0,
    parameter [287:0] INIT_RAM_0A = 288'd0,
    parameter [287:0] INIT_RAM_0B = 288'd0,
    parameter [287:0] INIT_RAM_0C = 288'd0,
    parameter [287:0] INIT_RAM_0D = 288'd0,
    parameter [287:0] INIT_RAM_0E = 288'd0,
    parameter [287:0] INIT_RAM_0F = 288'd0,
    parameter [287:0] INIT_RAM_10 = 288'd0,
    parameter [287:0] INIT_RAM_11 = 288'd0,
    parameter [287:0] INIT_RAM_12 = 288'd0,
    parameter [287:0] INIT_RAM_13 = 288'd0,
    parameter [287:0] INIT_RAM_14 = 288'd0,
    parameter [287:0] INIT_RAM_15 = 288'd0,
    parameter [287:0] INIT_RAM_16 = 288'd0,
    parameter [287:0] INIT_RAM_17 = 288'd0,
    parameter [287:0] INIT_RAM_18 = 288'd0,
    parameter [287:0] INIT_RAM_19 = 288'd0,
    parameter [287:0] INIT_RAM_1A = 288'd0,
    parameter [287:0] INIT_RAM_1B = 288'd0,
    parameter [287:0] INIT_RAM_1C = 288'd0,
    parameter [287:0] INIT_RAM_1D = 288'd0,
    parameter [287:0] INIT_RAM_1E = 288'd0,
    parameter [287:0] INIT_RAM_1F = 288'd0,
    parameter [287:0] INIT_RAM_20 = 288'd0,
    parameter [287:0] INIT_RAM_21 = 288'd0,
    parameter [287:0] INIT_RAM_22 = 288'd0,
    parameter [287:0] INIT_RAM_23 = 288'd0,
    parameter [287:0] INIT_RAM_24 = 288'd0,
    parameter [287:0] INIT_RAM_25 = 288'd0,
    parameter [287:0] INIT_RAM_26 = 288'd0,
    parameter [287:0] INIT_RAM_27 = 288'd0,
    parameter [287:0] INIT_RAM_28 = 288'd0,
    parameter [287:0] INIT_RAM_29 = 288'd0,
    parameter [287:0] INIT_RAM_2A = 288'd0,
    parameter [287:0] INIT_RAM_2B = 288'd0,
    parameter [287:0] INIT_RAM_2C = 288'd0,
    parameter [287:0] INIT_RAM_2D = 288'd0,
    parameter [287:0] INIT_RAM_2E = 288'd0,
    parameter [287:0] INIT_RAM_2F = 288'd0,
    parameter [287:0] INIT_RAM_30 = 288'd0,
    parameter [287:0] INIT_RAM_31 = 288'd0,
    parameter [287:0] INIT_RAM_32 = 288'd0,
    parameter [287:0] INIT_RAM_33 = 288'd0,
    parameter [287:0] INIT_RAM_34 = 288'd0,
    parameter [287:0] INIT_RAM_35 = 288'd0,
    parameter [287:0] INIT_RAM_36 = 288'd0,
    parameter [287:0] INIT_RAM_37 = 288'd0,
    parameter [287:0] INIT_RAM_38 = 288'd0,
    parameter [287:0] INIT_RAM_39 = 288'd0,
    parameter [287:0] INIT_RAM_3A = 288'd0,
    parameter [287:0] INIT_RAM_3B = 288'd0,
    parameter [287:0] INIT_RAM_3C = 288'd0,
    parameter [287:0] INIT_RAM_3D = 288'd0,
    parameter [287:0] INIT_RAM_3E = 288'd0,
    parameter [287:0] INIT_RAM_3F = 288'd0
) (
    input  wire        CLK,
    input  wire        CE,
    input  wire        OCE,
    input  wire        RESET,
    input  wire [13:0] AD,
    output wire [35:0] DO
);
    // INIT_RAM_00 is the lowest 288-bit slice of the 18432-bit image.
    // Word w occupies ROM_IMAGE[36*w +: 36]; w = AD[13:5].
    localparam [18431:0] ROM_IMAGE = {
        INIT_RAM_3F, INIT_RAM_3E, INIT_RAM_3D, INIT_RAM_3C,
        INIT_RAM_3B, INIT_RAM_3A, INIT_RAM_39, INIT_RAM_38,
        INIT_RAM_37, INIT_RAM_36, INIT_RAM_35, INIT_RAM_34,
        INIT_RAM_33, INIT_RAM_32, INIT_RAM_31, INIT_RAM_30,
        INIT_RAM_2F, INIT_RAM_2E, INIT_RAM_2D, INIT_RAM_2C,
        INIT_RAM_2B, INIT_RAM_2A, INIT_RAM_29, INIT_RAM_28,
        INIT_RAM_27, INIT_RAM_26, INIT_RAM_25, INIT_RAM_24,
        INIT_RAM_23, INIT_RAM_22, INIT_RAM_21, INIT_RAM_20,
        INIT_RAM_1F, INIT_RAM_1E, INIT_RAM_1D, INIT_RAM_1C,
        INIT_RAM_1B, INIT_RAM_1A, INIT_RAM_19, INIT_RAM_18,
        INIT_RAM_17, INIT_RAM_16, INIT_RAM_15, INIT_RAM_14,
        INIT_RAM_13, INIT_RAM_12, INIT_RAM_11, INIT_RAM_10,
        INIT_RAM_0F, INIT_RAM_0E, INIT_RAM_0D, INIT_RAM_0C,
        INIT_RAM_0B, INIT_RAM_0A, INIT_RAM_09, INIT_RAM_08,
        INIT_RAM_07, INIT_RAM_06, INIT_RAM_05, INIT_RAM_04,
        INIT_RAM_03, INIT_RAM_02, INIT_RAM_01, INIT_RAM_00
    };

    // Fixed accepted configuration only. No inferred depth/width guessing.
    initial begin
        if (READ_MODE !== 1'b0 || BIT_WIDTH !== 36 || RESET_MODE !== "SYNC")
            $fatal(1, "pROMX9.v: unsupported configuration");
    end

    wire [8:0] word_addr = AD[13:5];
    reg  [35:0] rd_q;

    // READ_MODE=0 is the one-cycle synchronous read used by m2_rom_*.
    // RESET is active-high and synchronous in the fixed RESET_MODE="SYNC"
    // configuration. The RTL ties RESET low and CE high. OCE is unused in
    // this READ_MODE (it controls the optional pipeline register only).
    // rd_q intentionally has no initial value: before the first active read
    // it is unknown, so missing initialization cannot masquerade as zero.
    always @(posedge CLK) begin
        if (RESET)
            rd_q <= 36'd0;
        else if (CE)
            rd_q <= ROM_IMAGE[36*word_addr +: 36];
    end
    assign DO = rd_q;
    // OCE is an interface input; unused in READ_MODE=0 (as specified).
endmodule
