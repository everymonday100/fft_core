# KNOWN_LIMITATIONS — C_IO2 `fft_shell` RTL IP v1.0.0-c_io2-shell

Read with `PERFORMANCE.md`, `docs/SYNTHESIS_SMOKE.md`, `docs/INTEGRATION.md`.

## Timing, acceptance and silicon

- **Not production timing/PASS.** No silicon/production claim for this RTL
  release. Accepted pnr4 45.69 MSPS@36.726 MHz is a STA shell-alone reference
  requiring the demo hierarchy +351 INS_LOC + Place4/Route2/Maxfan23/
  conversion true + specific Gowin version/device. It is not silicon and not
  achievable by arbitrary integration.
  Full option list is verified from accepted pnr4 `cmd.do` SHA
  `7716EBE4…E3F240960`, which includes `-clock_route_order 0`; report prose
  omitted it but on-disk command is authority (see `PERFORMANCE.md` recipe).
- **`fft_shell_minimal_top` is a port-connection template, not a placeable
  P&R top for GW5AST-138B.** Full interface445 port bits; after55 unused
  inputs are pruned ≈390 placeable I/O vs292 pins (≈98 over). Its256 data-plane
  bits must stay on-chip in real use. `run syn` can finish because it does not
  place; no P&R as top was run or expected to fit.
- Accepted shell builds **do not close20 ns**: pnr4 setup slack −7.229 ns,
  baseline −9.475 ns. Fmax36.726/33.927 are derived from negative slack.
  Baseline without INS_LOC is42.21 MSPS@33.927. `example.sdc` defaults to
  **40 ns/25 MHz**, derived from the only silicon-stable board point, as a
  safe start; it is not a production or custom-top closure guarantee. That
  hint comes from the non-shipped A2a carrier at321 BSRAM with base logic;
  minimal/custom top has different netlist/placement, so it transfers only
  partially and does not validate this RTL IP on silicon.
- `example.sdc` is **clock-only**: no input/output delays, so data-plane/AHB
  interface timing is uncovered and asynchronous `rstn` assertion/release is
  outside it. Zero violations under this SDC do not mean interface closure;
  integrator must constrain/verify those in the real system.
- **Silicon numbers belong to a carrier not supplied here.** A2a31.1 MSPS@25
  and A2b41.47 MSPS@33.333 were measured on an AE350 carrier with vendor
  MAC/PHY/DDR/base logic, excluded from v1.0.0 pending licence. They are
  context only, not bundled artifacts and **not silicon proof of this RTL IP
  or minimal/custom top**. On that non-shipped carrier A2b is marginal
  SRAM-only, not stable/default/flash; only A2a is stable/flash known-good.
- C_IO3 is stopped/not accepted/not in RTL. 139.3 is only its paper estimate;
  not a result. No multi-frame overlap, no `RUN_FRAMES 0x28`.

## Synthesis, warnings, resources

- v1.0.0 as-is synthesis is **Gowin GW5A only** because four `m2_rom_*`
  wrappers instantiate explicit `pROMX9`; other families need a separate ROM
  wrapper port. No generic FPGA portability claim.
- Optional synthesis smoke is **not warning-free**: 0 errors,797 warnings
  inherited from byte-identical accepted RTL. 754 NL0002 are only constant-
  controlled `benes_switch_2x2` (710) and enclosing `benes_stage_32` (44);
  no other module class swept. Fixing them by editing RTL would change
  accepted hashes and is not done.
- Smoke is **synthesis-only**: no P&R run, no timing measured, no bitstream;
  no process_config/P&R option acceptance. Post-synth netlist is private and
  not shipped.
- **BSRAM178 is pre-conversion logical only.** Mandatory accepted conversion
  gives physical **290/340=85.3 %**, not52.4 %. Do not use178 for capacity
  planning. LUT62403 etc are raw synthesis census, not post-P&R/timing proof.
- Minimal-top coverage was re-audited:267/267 engine output bits still reach
  shell `obs`; all229 `fft_shell` output bits direct to top pins including
  real128-bit `unload_data`;216 input bits live. This is static RTL port
  coverage, not routed netlist/GL sign-off.

## Simulation, model and GL scope

- Icarus Verilog/vvp validation is Windows10 x64, version12.0
  (devel)s20150603, Python3.12.10. Runner code is path-portable in design
  (`pathlib`/`subprocess`, no shell), but Linux/macOS is **untested**; other
  Icarus versions can differ in X/`$readmemh`. Record your tool version.
- RTL `$readmemh` names are **bare**. vvp CWD must contain all34 ROM hex and
  selected bare `vec_in.hex`/`gold.hex`; missing file can otherwise be only a
  warning and wrong data. Runner preflights presence/SHA of every input and
  fails hard. Do not bypass it without equivalent checks.
- `sim/models/pROMX9.v` is project-authored **RTL simulation only** for fixed
  `READ_MODE=0/BIT_WIDTH=36/RESET_MODE=SYNC`. Unsupported parameterization
  hard-fails `$fatal`. **Post-conversion GL/netlist simulation is not
  supported** (converted netlists use16/18-bit primitives). No `.vo` shipped;
  GL is not claimed for v1.0.0. The model is not synthesis RTL and must never
  enter `rtl/filelist.f`.
- R3/R4 evidence: full R3 RTL G1–G11 clean-clone PASS and new R4 preflight
  G1+five negatives/gate/regen PASS. Full fresh52-run R6 on final manifest is
  still mandatory; R4 re-evaluation of old logs is not a substitute.

## Packaging, licensing, board boundary

- Apache-2.0 via root `LICENSE`/`NOTICE`; accepted RTL/TB/golden remain
  byte-identical (no SPDX header edits). New files may carry SPDX.
- No Gowin vendor simulation library, encrypted vendor blobs, board
  AE350/MAC/PHY/DDR3, prebuilt `.fs`, or generated `.vo/.vg` in package.
  A2a board reference is separate optional and not v1.0.0. No official Gowin
  IP claim (`ipcore.json` neutral metadata).
- Empty directories do not survive git/file manifests. Helpers must create
  output dirs or carry a tracked file. R3 first regeneration-helper fail is
  preserved in history. Any post-gate model/runner/helper change requires
  affected gate/negative rerun, manifest refresh and preserved old logs.
- Systematic throughput is on-chip only with sustained128-bit4 words/cycle
  streaming and full-rate load/unload. No gain on100M Ethernet system from
  this IP alone; no system throughput promise.
- R5 is documentation stage; **publication remains prohibited until R6
  release gate and separate owner publish approval**.
