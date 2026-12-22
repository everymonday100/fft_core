# INTEGRATION — C_IO2 `fft_shell` RTL IP

## What you instantiate

Top **`fft_shell`** is defined in `rtl/fft_shell.v`. It is the accepted C_IO2
engine plus AHB-Lite control shell: a 4096-point radix-4 FFT/IFFT with
Q1.15 fixed-point arithmetic and a 128-bit on-chip data plane (four complex
words per beat, lane L = `{im[31:16], re[15:0]}`).

`examples/fft_shell_minimal_top.v` is a wires-only custom-integration wrapper
whose ports are real external data/control signals. It is not in
`rtl/filelist.f`. **`fft_top_shell` is not an integration example**: it is the
accepted demo/build carrier with internal LFSR/ready agents and is not
included in the public RTL. Known-answer verification is done by TBs
G1–G11, not by the demo.

**Important placement boundary:** `fft_shell_minimal_top` is a **port
connection template, not a placeable P&R top for GW5AST-138B**. It exposes
about445 port bits; after pruning55 unused input bits roughly **390 placeable
I/O** remain against **292** pins (≈98 over). Synthesis-only smoke can
finish as this top because `run syn` does not place. In real use the256 bits
of 128-bit load+unload must stay **on-chip** (internal FIFO/consumer); only
narrow control/observation may go to pins. A deterministic on-chip board/demo
top with internal agents is not part of v1.0.0 and would be new RTL with its
own pre-registration/gates.

## Source filelists

- Synthesis: `rtl/filelist.f` — **14 project-authored RTL entries**, no
  simulation model. Includes exactly one file defining `fft_engine_benes`:
  `rtl/fft_engine_c_io2_shell.v` (filename differs from module name).
- Simulation: `sim/targets/<target>.f` adds simulation-only
  `sim/models/pROMX9.v` and one TB to those 14 RTL entries. Never include
  the model in a synthesis list: Gowin already provides the real primitive.
- Runtime `rtl/hex/`: exactly 34 bare-name ROM images (28 `tw_pre_c*`,
  five `sched_kk_*`, one `sched_stage`). They are loaded by RTL
  `$readmemh`; they are not optional extras.

## Interface contract

| Signal group | Direction/meaning |
|---|---|
| `clk`, `rstn` | clock; active-low reset |
| `load_valid`, `load_ready`, `load_data[127:0]` | input stream; transfer on valid && ready; source holds data while stalled |
| `unload_valid`, `unload_ready`, `unload_data[127:0]`, `unload_frame_end` | output stream; sink may backpressure; `frame_end` marks the 1024th accepted unload beat |
| AHB-Lite slave | `hsel/haddr[31:0]/htrans[1:0]/hwrite/hsize[2:0]/hwdata[31:0]/hreadyin`; `hrdata[31:0]/hreadyout/hresp` |
| debug/coverage | input `rd_addr[11:0]`, outputs `rd_data[31:0]`, `obs[31:0]`; on-chip debug, not AHB-mapped |

One frame is 4096 complex words = 1024 load beats of four words and 1024
unload beats. Lane order and arithmetic are frozen; words are packed Q1.15
complex data with the accepted saturating scaling/conjugation defined by the
RTL and golden. Do not reinterpret `load_data` as four ordinary 32-bit
integers. In IFFT mode the imaginary part is conjugated on load/output with
saturation (`-32768 -> +32767`), matching the accepted C_IO2 golden.

### Start / reset / done

1. Hold `rstn=0` long enough to reset; release. No partial or stale frame is
   presented after reset.
2. Set `CTRL.IFFT_MODE` (0 FFT, 1 IFFT) while idle. It is latched at accepted
   START. Changing it while a frame is active sets `FLAGS.frame_error`; do
   not change mode mid-frame.
3. Write `CTRL.START=1` (bit0, write-1 pulse). It is accepted only while idle;
   START writes while BUSY are ignored. This C_IO2 shell starts **one frame
   per START**; there is no multi-frame overlap/RUN_FRAMES.
4. Supply exactly 1024 accepted LOAD beats; consume 1024 accepted UNLOAD
   beats. `STATUS.BUSY=1` for the active frame, `STATUS.DONE` is sticky until
   the next accepted START. `unload_frame_end=1` only with the final accepted
   unload beat.
5. Verify results with the register map/stream golden. A frame can begin
   with a stalled source, which raises underflow; a normal deterministic
   full-rate run must avoid that. Deassert `load_valid` after the accepted
   1024th beat (otherwise the stall counter may keep incrementing after
   DONE, because it is tied to valid && !ready).

All offsets and flag/counter semantics are in `REGISTER_MAP.md`; the accepted
RTL itself is the final authority. `0x28 RUN_FRAMES` does not exist.

## Simulate and verify

Requirements: Python 3.10+ and Icarus Verilog/vvp with `-g2012`.
Validated on Windows 10 with Icarus **12.0 (devel) s20150603** and Python
3.12.10. Runner/helper code uses `pathlib`/`subprocess` without shell syntax
or Windows-only commands, but Linux/macOS execution has **not been tested**.
If tools are not on PATH, set `IVERILOG`/`VVP` to the executables.

From package root:

```text
python sim/run.py all
python sim/check_r4.py elab-example
python sim/check_regeneration.py
python sim/negative_controls.py
```

Or from `sim/`: `make check` (manifest + gates + regen), `make negative`,
`make elab-example`.

### Bare `$readmemh` / CWD rule (critical)

`fft_twiddle_pre.v` literally loads `tw_pre_c00.hex`… without paths, and
`fft_rom_sp` resolves its INIT parameter to bare `sched_kk_*.hex` /
`sched_stage.hex`. Therefore the **vvp process CWD must contain all 34 hex
files**, unless you use the supplied runner. Icarus can emit only a warning
for a missing file and continue producing wrong data; exit0 is not proof.

The runner's per-run preflight copies/hashes all34 ROM plus selected bare
`vec_in.hex`/`gold.hex`; any missing ROM, missing vector/golden, missing golden
expectation or hash mismatch is a hard FAIL. It also scans vvp log for
`Unable to open`/readmemh warnings. If you write your own simulation script,
reproduce this fail-closed staging and use one TB per compile: five engine TBs
share top module `tb_fft_prod`.

`sim/models/pROMX9.v` is only a project-authored simulation model for fixed
`READ_MODE=0`, `BIT_WIDTH=36`, `RESET_MODE="SYNC"`, 48 instances with 64
hardcoded `INIT_RAM_*` parameters. It is **RTL simulation only**, not vendor
code and not for synthesis. Unsupported parameterization triggers `$fatal`.
Post-conversion/netlist simulation is **not supported** by this model:
the accepted conversion produces 16/18-bit Gowin primitives, while the model
deliberately guards the fixed 36-bit RTL configuration. No `.vo` is shipped
and gate-level simulation is not claimed for v1.0.0.

## Synthesize — target lock and vendor boundary

As-is synthesis is **Gowin GW5A-specific**: the four `m2_rom_*` RTL wrappers
instantiate explicit `pROMX9` (48 instances); accepted target reference is
GW5AST-LV138FPG676AC1/I0 device B. Other FPGA families require a separate
ROM-wrapper port/replacement and are not promised by v1.0.0. The
project-authored simulation model does not provide portability for
synthesis and must not be supplied to Gowin.

Use `rtl/filelist.f` unchanged for the RTL and provide real Gowin primitives
through the tool. Include `rtl/hex/` at simulation elaboration; for
synthesis the inferred `fft_rom_sp`/`fft_twiddle_pre` memories need their
init files resolvable in the tool's working/readmem search context. Keep
license/notices (`LICENSE`, `NOTICE`) with redistributed source. Accepted
RTL/TBs stay byte-identical; do not add SPDX headers to them.

The optional R4 synthesis smoke, if recorded, is elaboration/resource smoke
only: **not P&R acceptance, not timing sign-off, not silicon/production**.
See `SYNTHESIS_SMOKE.md`: 0 errors/797 disclosed inherited warnings, no P&R.
Its **178 BSRAM is pre-conversion logical only**; the accepted conversion
must map the same RTL to **290/340 =85.3 % physical** (128 SDPB+11 pROM+151
pROMX9). Never publish 178/340=52.4 % as device utilization.

## Timing constraints: reference demo only

45.69 MSPS @ 36.726 MHz is the accepted pnr4 **STA prediction** for the
`fft_top_shell` demo/build hierarchy with **351 INS_LOC** and
Place4/Route2/clock_route_order0/Route_Maxfan23/convert_sdp32_36_to_sdp16_18.
Without those placement constraints the historical baseline is 33.927 MHz /
42.21 MSPS. It is not silicon-confirmed, not carrier, not production PASS.

Reference `.cst/.sdc` live only in
`constraints/reference/fft_top_shell_demo/` and their `u_shell/u_eng/...`
names do not match a custom `fft_shell` top. Start custom integrations from
`examples/example.sdc`: default **40 ns / 25 MHz**, a safe-start hint from the
measured A2a run on the same Sipeed Tang Mega 138K Pro Dock using the
non-shipped AE350 carrier top at321 BSRAM with base logic (positive slack), on
port `clk` with no placement LOC. Minimal/custom top differs and is not
silicon-validated or guaranteed at this period.
Tighter periods may be possible but are not verified for a custom top;
the accepted pnr4 at the aspirational 20 ns constraint still had setup slack
−7.229 ns (derived Fmax36.726) and baseline −9.475 ns (Fmax33.927). Those are
not closed 20 ns builds. Regenerate/adapt placement constraints for your own
netlist and measure your own timing; 45.69 is not promised for a custom top.

**SDC scope:** `example.sdc` defines only the clock on `clk`. It contains no
`set_input_delay` / `set_output_delay`; the128-bit data planes and AHB boundary
timing are the integrator's responsibility. `rstn` is asynchronous in RTL and
its assertion/release sequencing is outside this SDC. Do not invent interface
delays for an unknown system; "0 violated" under this clock-only SDC does not
mean interface timing is closed.

## Non-claims

C_IO3 is stopped and absent. A2b is marginal SRAM-only characterization,
not stable/flash release; stable board known-good is A2a 31.1 MSPS@25 MHz
(if a separately licensed board reference is ever published). No production
timing/PASS or system throughput claim is made. 100M Ethernet system
throughput is not implied by the on-chip engine IP figure.
