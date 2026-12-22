#!/usr/bin/env python3
"""P4-ROM - emit the precomputed twiddle stream as 18-bit x 2048 memories.

The behavioural 512-bit array is inferred as 36-bit pROMX9 and the frozen
`Convert_SDP32_36_to_SDP16_18` doubles it at P&R (55 -> 110 blocks).  An
18-bit-wide array maps to 18-bit BSRAM natively (J8 precedent), so the stream
is emitted as 28 columns x 18 bit x 2048 entries = 56 blocks.

Input : tw_pre.hex (2048 lines x 512 bit; regenerated here as 2048 entries)
Output: src/fft_twiddle_pre.v  +  tw_pre_c00.hex .. tw_pre_c27.hex
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
COLS = 28
DEPTH = 2048


def main():
    # regenerate the table with 2048 entries (entry 0 repeats) for the 11-bit ad
    import subprocess
    import sys
    gen = os.path.join(HERE, "gen_twiddle_pre.py")
    txt = open(gen, encoding="utf-8").read()
    if "1232 - len(entries)" in txt:
        txt = txt.replace("1232 - len(entries)", "2048 - len(entries)")
        open(gen, "w", encoding="utf-8").write(txt)
    subprocess.run([sys.executable, gen], check=True)

    words = [int(x, 16) for x in open(os.path.join(HERE, "tw_pre.hex")) if x.strip()]
    assert len(words) == 2048, len(words)
    for c in range(COLS):
        with open(os.path.join(HERE, "tw_pre_c%02d.hex" % c), "w",
                  encoding="ascii", newline="\n") as f:
            for w in words:
                f.write("%05x\n" % ((w >> (18 * c)) & 0x3FFFF))

    L = []
    a = L.append
    a("`default_nettype none")
    a("// OAC-M2 P4-ROM - precomputed twiddle stream, 28 x 18-bit x 2048.")
    a("module fft_twiddle_pre (")
    a("    input  wire         clk,")
    a("    input  wire [10:0]  ad,")
    a("    output reg  [479:0] tw_data,")
    a("    output reg  [14:0]  tw_val")
    a(");")
    for c in range(COLS):
        a("    reg [17:0] m%02d [0:%d];" % (c, DEPTH - 1))
        a("    initial $readmemh(\"tw_pre_c%02d.hex\", m%02d);" % (c, c))
    a("    reg [%d:0] q;" % (COLS * 18 - 1))
    a("    always @(posedge clk) begin")
    for c in range(COLS):
        a("        q[%d +: 18] <= m%02d[ad];" % (18 * c, c))
    a("        tw_data <= q[479:0];")
    a("        tw_val  <= q[494:480];")
    a("    end")
    a("endmodule")
    a("`default_nettype wire")
    out = os.path.join(HERE, "src", "fft_twiddle_pre.v")
    open(out, "w", encoding="ascii", newline="\n").write("\n".join(L) + "\n")
    print("wrote", out, len(L), "lines and", COLS, "hex columns")


if __name__ == "__main__":
    main()
