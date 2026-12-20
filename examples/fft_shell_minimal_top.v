// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Yakov Kuzmin
//
// PORT-CONNECTION TEMPLATE ONLY -- NOT a placeable P&R top for GW5AST-138B.
// The full interface exposes about 445 top port bits (about 390 placeable
// after 55 unused input bits are pruned) against a 292-pin device budget.
// The 128-bit load/unload data planes MUST remain on-chip in real use
// (FIFO/consumer inside the device); only narrow control/observation goes
// to pins. Synthesis-only smoke can finish as top, but P&R as top will not
// fit. This is NOT fft_top_shell and contains no internal LFSR/ready agents.
// Use this file as the wiring template for an on-chip integration, not as
// an I/O board top. Drive/reset the ports from your own clocked system.
`default_nettype none
module fft_shell_minimal_top (
    input  wire         clk,
    input  wire         rstn,          // active-low reset

    // 128-bit external load stream: 4 complex words/beat, {im[31:16],re[15:0]}
    input  wire         load_valid,
    output wire         load_ready,
    input  wire [127:0] load_data,

    // 128-bit external unload stream
    output wire         unload_valid,
    input  wire         unload_ready,
    output wire [127:0] unload_data,
    output wire         unload_frame_end,

    // AHB-Lite slave for the register map at byte offsets 0x00..0x24
    input  wire         hsel,
    input  wire [31:0]  haddr,
    input  wire [1:0]   htrans,
    input  wire         hwrite,
    input  wire [2:0]   hsize,
    input  wire [31:0]  hwdata,
    input  wire         hreadyin,
    output wire [31:0]  hrdata,
    output wire         hreadyout,
    output wire         hresp,

    // Optional on-chip debug readback and coverage/observation fold
    input  wire [11:0]  rd_addr,
    output wire [31:0]  rd_data,
    output wire [31:0]  obs
);
    fft_shell u_fft_shell (
        .clk(clk), .rstn(rstn),
        .load_valid(load_valid), .load_ready(load_ready), .load_data(load_data),
        .unload_valid(unload_valid), .unload_ready(unload_ready),
        .unload_data(unload_data), .unload_frame_end(unload_frame_end),
        .hsel(hsel), .haddr(haddr), .htrans(htrans), .hwrite(hwrite),
        .hsize(hsize), .hwdata(hwdata), .hreadyin(hreadyin),
        .hrdata(hrdata), .hreadyout(hreadyout), .hresp(hresp),
        .rd_addr(rd_addr), .rd_data(rd_data), .obs(obs)
    );
endmodule
`default_nettype wire
