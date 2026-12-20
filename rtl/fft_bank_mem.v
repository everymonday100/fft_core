`default_nettype none
// OAC-M2 Build B — one logical bank = one SDPB block (1 write + 1 read, 128x32).
// Synthesis form: no variable bank index, one instance per bank (F-M1-2).
module fft_bank_mem (
    input  wire        clk,
    input  wire        we,
    input  wire [6:0]  waddr,   // within-bank offset = addr[11:5]
    input  wire [31:0] wdata,
    input  wire [6:0]  raddr,
    output reg  [31:0] rdata
);
    reg [31:0] mem [0:127];
    always @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
        rdata <= mem[raddr];
    end
endmodule

`default_nettype wire
