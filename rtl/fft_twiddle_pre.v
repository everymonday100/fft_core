`default_nettype none
// OAC-M2 P4-ROM - precomputed twiddle stream, 28 x 18-bit x 2048.
module fft_twiddle_pre (
    input  wire         clk,
    input  wire [10:0]  ad,
    output reg  [479:0] tw_data,
    output reg  [14:0]  tw_val
);
    reg [17:0] m00 [0:2047];
    initial $readmemh("tw_pre_c00.hex", m00);
    reg [17:0] m01 [0:2047];
    initial $readmemh("tw_pre_c01.hex", m01);
    reg [17:0] m02 [0:2047];
    initial $readmemh("tw_pre_c02.hex", m02);
    reg [17:0] m03 [0:2047];
    initial $readmemh("tw_pre_c03.hex", m03);
    reg [17:0] m04 [0:2047];
    initial $readmemh("tw_pre_c04.hex", m04);
    reg [17:0] m05 [0:2047];
    initial $readmemh("tw_pre_c05.hex", m05);
    reg [17:0] m06 [0:2047];
    initial $readmemh("tw_pre_c06.hex", m06);
    reg [17:0] m07 [0:2047];
    initial $readmemh("tw_pre_c07.hex", m07);
    reg [17:0] m08 [0:2047];
    initial $readmemh("tw_pre_c08.hex", m08);
    reg [17:0] m09 [0:2047];
    initial $readmemh("tw_pre_c09.hex", m09);
    reg [17:0] m10 [0:2047];
    initial $readmemh("tw_pre_c10.hex", m10);
    reg [17:0] m11 [0:2047];
    initial $readmemh("tw_pre_c11.hex", m11);
    reg [17:0] m12 [0:2047];
    initial $readmemh("tw_pre_c12.hex", m12);
    reg [17:0] m13 [0:2047];
    initial $readmemh("tw_pre_c13.hex", m13);
    reg [17:0] m14 [0:2047];
    initial $readmemh("tw_pre_c14.hex", m14);
    reg [17:0] m15 [0:2047];
    initial $readmemh("tw_pre_c15.hex", m15);
    reg [17:0] m16 [0:2047];
    initial $readmemh("tw_pre_c16.hex", m16);
    reg [17:0] m17 [0:2047];
    initial $readmemh("tw_pre_c17.hex", m17);
    reg [17:0] m18 [0:2047];
    initial $readmemh("tw_pre_c18.hex", m18);
    reg [17:0] m19 [0:2047];
    initial $readmemh("tw_pre_c19.hex", m19);
    reg [17:0] m20 [0:2047];
    initial $readmemh("tw_pre_c20.hex", m20);
    reg [17:0] m21 [0:2047];
    initial $readmemh("tw_pre_c21.hex", m21);
    reg [17:0] m22 [0:2047];
    initial $readmemh("tw_pre_c22.hex", m22);
    reg [17:0] m23 [0:2047];
    initial $readmemh("tw_pre_c23.hex", m23);
    reg [17:0] m24 [0:2047];
    initial $readmemh("tw_pre_c24.hex", m24);
    reg [17:0] m25 [0:2047];
    initial $readmemh("tw_pre_c25.hex", m25);
    reg [17:0] m26 [0:2047];
    initial $readmemh("tw_pre_c26.hex", m26);
    reg [17:0] m27 [0:2047];
    initial $readmemh("tw_pre_c27.hex", m27);
    reg [503:0] q;
    always @(posedge clk) begin
        q[0 +: 18] <= m00[ad];
        q[18 +: 18] <= m01[ad];
        q[36 +: 18] <= m02[ad];
        q[54 +: 18] <= m03[ad];
        q[72 +: 18] <= m04[ad];
        q[90 +: 18] <= m05[ad];
        q[108 +: 18] <= m06[ad];
        q[126 +: 18] <= m07[ad];
        q[144 +: 18] <= m08[ad];
        q[162 +: 18] <= m09[ad];
        q[180 +: 18] <= m10[ad];
        q[198 +: 18] <= m11[ad];
        q[216 +: 18] <= m12[ad];
        q[234 +: 18] <= m13[ad];
        q[252 +: 18] <= m14[ad];
        q[270 +: 18] <= m15[ad];
        q[288 +: 18] <= m16[ad];
        q[306 +: 18] <= m17[ad];
        q[324 +: 18] <= m18[ad];
        q[342 +: 18] <= m19[ad];
        q[360 +: 18] <= m20[ad];
        q[378 +: 18] <= m21[ad];
        q[396 +: 18] <= m22[ad];
        q[414 +: 18] <= m23[ad];
        q[432 +: 18] <= m24[ad];
        q[450 +: 18] <= m25[ad];
        q[468 +: 18] <= m26[ad];
        q[486 +: 18] <= m27[ad];
        tw_data <= q[479:0];
        tw_val  <= q[494:480];
    end
endmodule
`default_nettype wire
