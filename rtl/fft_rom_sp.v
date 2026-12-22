`default_nettype none
// OAC-M2 Build B - one single-port registered ROM (1 read port, BSRAM class).
// Used for the schedule slots and the stage ROM: one read per cycle, so the
// physical port budget is respected (SDPB/pROM has one read port).
module fft_rom_sp #(
    parameter integer W     = 16,
    parameter integer AW    = 11,
    parameter integer DEPTH = 1232,
    parameter         INIT  = "sched_kk_0.hex"
) (
    input  wire          clk,
    input  wire [AW-1:0] ad,
    output reg  [W-1:0]  d
);
    reg [W-1:0] mem [0:DEPTH-1];
    initial $readmemh(INIT, mem);
    always @(posedge clk) d <= mem[ad];
endmodule

`default_nettype wire
