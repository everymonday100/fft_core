# Integration example — `fft_shell_minimal_top`

`fft_shell_minimal_top.v` is a thin, deterministic **port-connection
template** around accepted byte-identical `rtl/fft_shell.v`. Every data/control
signal is a real external port; there are **no internal LFSR/ready agents**.
It is not in `rtl/filelist.f`.

> **Not a placeable P&R top for GW5AST-138B.** The full interface is445
> top port bits; after synthesis prunes55 unused input bits approximately
> **390 placeable I/O** remain against the device budget **292**. This is
> a structural pin-count excess of ~98. `run syn` can succeed because it
> does not place; P&R as this top will not fit. The 128-bit load/unload
> data planes **must stay on-chip** (FIFO/consumer inside the device); only
> narrow control/observation goes to pins in a real integration. Use this
> file as a wiring template for such an on-chip design, not as a board top.
> A deterministic on-chip demo with internal buffers/agents would be new RTL
> requiring its own pre-registration and gates; it is not part of v1.0.0.

## Ports (must match `fft_shell` exactly)

| Group | Ports |
|---|---|
| clock/reset | `clk`; `rstn` active-low |
| LOAD, 128-bit valid/ready | `load_valid`, `load_ready`, `load_data[127:0]` |
| UNLOAD, 128-bit valid/ready | `unload_valid`, `unload_ready`, `unload_data[127:0]`, `unload_frame_end` |
| AHB-Lite slave | `hsel`, `haddr[31:0]`, `htrans[1:0]`, `hwrite`, `hsize[2:0]`, `hwdata[31:0]`, `hreadyin`, `hrdata[31:0]`, `hreadyout`, `hresp` |
| optional debug/coverage | `rd_addr[11:0]`, `rd_data[31:0]`, `obs[31:0]` |

The wrapper is intentionally wires-only. Your system must hold LOAD data
under valid/ready, honour UNLOAD valid/ready/frame_end, drive AHB according
to the control contract, and provide `rd_addr` (tie to 0 if unused). `obs` is
an XOR observation fold, not a data tap. See `../docs/INTEGRATION.md` and
`../docs/REGISTER_MAP.md`.

## Elaboration example (simulation model is sim-only)

From package root:

```text
python sim/check_r4.py elab-example
```

This compiles `rtl/filelist.f` (14 RTL) + `sim/models/pROMX9.v` +
`examples/fft_shell_minimal_top.v` with Icarus `-g2012`, top
`fft_shell_minimal_top`. It proves elaboration/port binding only; it is not
a new replacement for R3 G1–G11.

## Timing constraint

`example.sdc` defaults to **40 ns / 25 MHz** at `clk`, a safe-start hint from
the measured A2a run on the same Tang Mega 138K Pro Dock with the non-shipped
AE350 carrier top (positive slack at321 BSRAM with base logic), with
**no placement LOC**. Minimal/custom top differs and is not silicon-validated
or guaranteed at this period. Tighter periods may be possible after your own
closure but are not verified here; 20 ns / 50 MHz is an aspiration of the
reference demo, not a promise. Adapt the clock to your system and close timing
for your own target/netlist. It is not production SDC and does not promise 45.69.

The reference pnr4 constraints under
`../constraints/reference/fft_top_shell_demo/` are for the accepted
`fft_top_shell` demo/build carrier only. Do not apply their `u_shell/u_eng/...`
hard-block names to this minimal top or any custom top. Those names depend on
the demo hierarchy and its synthesized netlist.

## Synthesis target

`rtl/rom/rom_*.v` instantiate explicit Gowin `pROMX9`. As-is synthesis is
Gowin GW5A-specific; other families need a separate ROM-wrapper port. The
project-authored `sim/models/pROMX9.v` is only for simulation and must never
be added to a synthesis filelist.

## Demo is not this example

`fft_top_shell` (not present in `rtl/`) is a coverage/build carrier with
internal LFSR/ready agents and is not deterministic known-answer data-plane
IP. R3 G1–G11 remain the functional known-answer gates; this wrapper is not
a substitute.
