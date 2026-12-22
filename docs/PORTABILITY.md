# PORTABILITY — Gowin GW5A lock and measured ROM-style path

## As-is lock: Gowin GW5A only

The accepted RTL intentionally instantiates the Gowin primitive `pROMX9` in
the `m2_rom_*` wrappers (48 logical instances). This is part of the accepted
byte-identical payload. VHDL/Verilog source is not a generic FPGA netlist
portability claim: another vendor/family needs a different ROM wrapper and
new synthesis/P&R evidence. The project-authored `sim/models/pROMX9.v` is for
RTL simulation only and does not remove this synthesis lock.

The reference device is **GW5AST-LV138FPG676AC1/I0**, GW5AST-138B package
`FCPBGA676A`, device database `gw5ast138b-007`. The accepted physical mapping
uses `Convert_SDP32_36_to_SDP16_18=true`; synthesis-only logical counts are
not device utilization (`docs/SYNTHESIS_SMOKE.md`).

## Measured reserve lever: `syn_romstyle="logic"`

A standalone synthesis probe on Gowin EDA **V1.9.12.02_SP2** exercised15
projects:12 base/attribute/control shapes plus the1232×36 rewrite shape
family. All15 exited0 with no attribute warning/error. The tool honoured the
RTL attribute `syn_romstyle="logic"` on the real target shapes:

| Shape | Default/base BSRAM | `logic` BSRAM | `logic` LUT | Note |
|---|---:|---:|---:|---|
| 256×9 | 0 | 0 | 1 | already logic |
| 2048×9 | 1 | **0** | 128 | synthetic linear data compresses heavily; do not use128 as random-ROM area estimate |
| 512×36 | 1 | **0** | 1155 | ≈storage bound |
| 1232×16 | 2 | **0** | 1999 | stage-shaped |
| 1232×36 | 4 | **0** | 4659 | rewrite-shaped |

`blockrom` positive controls forced the expected BSRAM count on every shape
(256×9→1, 2048×9→1, 512×36→1, 1232×16→2, 1232×36→4), showing the attribute is
not silently ignored.

**What this does and does not prove**

- It proves a measured path for converting **Gowin block-ROM inference** to
  fabric logic without changing the function's mathematical contract.
- It is a **reserve lever only**, not applied to the accepted RTL. No carrier
  RTL was changed, no carrier ROM→logic P&R was launched, and no timing claim
  follows from standalone synthesis.
- Probe data were synthetic. The2048×9 LUT128 result is compressed and must
  not be extrapolated. The measured1232×16 result suggests the
  `fft_rom_sp` subset could cost roughly10–11k LUT (estimate) and free11
  pROM; this needs its own new RTL/pre-registration/timing gate.
- Extrapolated full `m2_ctrl` rewrite is≈74.5k LUT>65.8k budget and is not a
  viable blanket conversion. Partial candidates are not accepted features.
- This lever does not make the current package portable to non-Gowin
  devices by itself. It is a Gowin-tool-specific path to trade BSRAM for LUT.

## Placement coordinates are device/package/revision-specific

The reference45.69 MSPS@36.726 MHz STA result requires the accepted demo
hierarchy +351 INS_LOC + Place4/Route2/clock_route_order0/route_maxfan23/
conversion true on the reference device/tool version. The351 hard-block
coordinates are tied to **this device and package**.

Silicon revision **B≠C** (or a different package/board layout) requires
re-verification of coordinates and I/O placement; never copy the351 LOC set
blindly. The minimal/custom top does not match the demo hierarchy names and
has no promise of45.69. `examples/example.sdc` is a40 ns/25 MHz safe-start
hint only, not a portability or timing guarantee.

## Current release boundary

Package v1.0.2 ships the Gowin GW5A-locked RTL IP only. The probe projects,
board carrier, vendor MAC/PHY/DDR and generated artifacts are not shipped.
Any ROM→logic carrier, new wrapper or non-Gowin port is future work requiring
a separate feasibility record, pre-registration and gates.
