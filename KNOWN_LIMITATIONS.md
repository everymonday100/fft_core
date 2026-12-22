# KNOWN_LIMITATIONS — C_IO2 `fft_shell` RTL IP

**IP content v1.0.0 / package v1.0.2 — published RTL IP.**
Read with `PERFORMANCE.md`, `RELEASE_STATUS.md`, `docs/SYNTHESIS_SMOKE.md`,
`docs/INTEGRATION.md`, `docs/PORTABILITY.md`, `docs/DISTRIBUTION.md`.

## Timing, silicon attribution and real-world scope

- **Not production timing/PASS.** No production or silicon proof is claimed
  for this RTL-only package. Accepted pnr4 45.69 MSPS@36.726 MHz is **STA** for
  the reference `fft_top_shell` demo hierarchy, requiring the accepted
  Gowin version/device +351 INS_LOC + Place4/Route2/clock_route_order0/
  route_maxfan23/conversion true. Without that set, baseline is42.21@33.927
  STA. Neither is a closed20 ns build or a custom-top guarantee.
- **`fft_top_shell` is placeable and already routed** in accepted evidence:
  140 top port bits→85 placed I/O of292; pnr4 0 unrouted, `.fs` produced.
  It is a reference demo/build carrier with internal agents and is **not
  included in this RTL-only package**.
- **`fft_shell_minimal_top` is not a placeable P&R top for GW5AST-138B.**
  Full interface445 port bits; after55 unused input bits pruned≈390
  placeable I/O vs292 (≈98 over). Its256-bit load/unload data planes must stay
  on-chip in real use. `run syn` succeeds because it does not place; no P&R as
  this top was run or is expected to fit.
- Accepted shell builds **do not close20 ns**: pnr4 setup slack−7.229 ns,
  baseline−9.475 ns; Fmax36.726/33.927 are derived from negative slack, not
  met constraints. `example.sdc` is a safe-start **40 ns/25 MHz clue**, not
  production SDC, custom-top closure or silicon validation.
- `example.sdc` is **clock-only**: no input/output delays. Data-plane/AHB
  boundary timing and asynchronous `rstn` assertion/release are the
  integrator's responsibility; zero violations under this SDC do not mean
  interface closure. Do not invent delays for an unknown system.
- **Silicon numbers are from the same physical board but a non-shipped
  carrier top.** A2a31.1 MSPS@25 and A2b41.47@33.333 were measured on
  **Sipeed Tang Mega 138K Pro Dock** (GW5AST-138B, IDCODE0x0001081B,50 MHz P16)
  with an **AE350 carrier** containing vendor MAC/PHY/DDR/base logic that is
  excluded from this package. Carrier≠board. A2a is stable/flash known-good on
  that non-shipped carrier; A2b is marginal SRAM-only, not stable/flash. The
  numbers are context, not contained artifacts and not silicon proof of this
  RTL IP, minimal top or a custom top.
- The40 ns start hint comes from that A2a carrier at321 BSRAM with base logic.
  Minimal/custom `fft_shell` has a different netlist/placement; the hint
  transfers only partially and is not silicon validation.
- **C_IO3 is stopped/not accepted/not in RTL.**139.3 is only its paper
  estimate, not a result. No overlap or multi-frame control: the installed IP
  is one frame per START. `3292/1240≈2.65×` is a serial-vs-overlap research
  motivation, not delivered throughput; no `RUN_FRAMES 0x28`.

## Synthesis, portability, warnings and resources

- As-is synthesis is **Gowin GW5A only** because the accepted `m2_rom_*`
  wrappers instantiate explicit `pROMX9` (48 logical). No generic FPGA
  portability claim. Other families/devices need a separate ROM-wrapper and
  verification path.
- **Measured reserve path, not applied:**15 standalone Gowin
  V1.9.12.02_SP2 synthesis projects confirmed `syn_romstyle="logic"` is
  honoured on2048×9/512×36/1232×16/1232×36 shapes, removing BSRAM at LUT
  cost. Probe data were synthetic; the2048×9 LUT128 is compressed and not an
  area estimate. Extrapolated full `m2_ctrl` rewrite≈74.5k LUT exceeds budget;
  `fft_rom_sp` subset≈10–11k LUT is only a future candidate. No carrier RTL
  changed and no carrier ROM-logic P&R/timing claim. See `docs/PORTABILITY.md`.
- The351 INS_LOC reference coordinates are tied to the reference
  device/package GW5AST-LV138FPG676AC1/I0 (FCPBGA676A). Silicon revision B≠C
  or another package needs coordinate re-verification; do not copy blindly.
- Optional synthesis smoke is **not warning-free**:0 errors,797 warnings
  inherited from byte-identical accepted RTL.754 NL0002 are only constant-
  controlled `benes_switch_2x2` (710) and enclosing `benes_stage_32` (44).
  Editing RTL to silence them would change accepted hashes and is not done.
- Smoke is **synthesis-only**: no P&R run, no timing measured, no bitstream,
  no process_config/P&R option acceptance. Post-synth netlist is private/not
  shipped.
- **BSRAM178 is pre-conversion logical only** (`64 SDPB+11 pROM+103 pROMX9`).
  Mandatory accepted conversion gives physical **290/340=85.3 %** FFT-only
  (`128 SDPB+11 pROM+151 pROMX9`);178/340=52.4 % must never be used for
  capacity. LUT62403 etc are raw synthesis census, not timing proof.
- The A2a/A2b carrier's321/340 includes **+31 physical BSRAM base memory**
  (DDR3 subsystem/Ethernet-path FIFOs), not FFT growth. Do not attribute321
  to this IP.
- Minimal-top coverage audit:267/267 engine output bits reach shell `obs`;
  all229 `fft_shell` output bits direct to pins including real128-bit
  `unload_data`;216 input bits live. Static port coverage with four negative
  controls, not routed-netlist/GL sign-off.

## Simulation, model and GL scope

- Validation: Windows10 x64, Icarus12.0 (devel)s20150603, Python3.12.10.
  Runner code uses `pathlib`/`subprocess` without Windows-only shell but
  Linux/macOS is **untested**; record your tool version in issue reports.
- RTL `$readmemh` names are **bare**. vvp CWD must contain all34 ROM hex and
  selected bare `vec_in.hex`/`gold.hex`. Runner preflights existence/SHA and
  fails hard; bypassing it can turn a missing file or silent transformation
  into wrong data.
- `sim/models/pROMX9.v` is project-authored **RTL simulation only** for fixed
  `READ_MODE=0/BIT_WIDTH=36/RESET_MODE=SYNC`. Unsupported parameterization
  hard-fails `$fatal`. **Post-conversion GL/netlist simulation is not
  supported** (16/18-bit primitives). No `.vo` shipped; GL not claimed.
  The model is not synthesis RTL and must never enter `rtl/filelist.f`.

## Verified release evidence (not erased by later docs patches)

- R3 RTL known-answer G1–G11 PASS in original and clean clone; R4 hardening
  added hash-pinned inputs, preflight negatives and model guard evidence.
- **R6 PASS** on frozen manifest `309DF116…AD6F992`: original fresh52 runs and
  independent manifest-only clean-clone fresh52 runs, each **633/633**
  expected/found/matched scalar triples,0 missing/mismatch. Four coverage
  negative controls and five input/model controls failed as expected;
  integration/guard20/20; regeneration PASS. R6 evidence remains historical
  and is not modified by this docs/transport revision.
- **R8 first audit FAIL preserved:** `v1.0.0-c_io2-shell` standard Windows
  checkout converted145 pure-LF files to CRLF (`ok=39,bad=145`).
  `v1.0.1-c_io2-shell` added only `.gitattributes * -text`; payload/manifest
  SHA stayed309…; published-clone R8 PASS. `docs/DISTRIBUTION.md` records the
  byte classes and VERIFY_AT_CONSUMPTION rule.
- Package v1.0.2 adds docs/version truth and protects `.gitattributes` with a
  manifest-listed `DISTRIBUTION_METADATA.sha256` plus executable verifier
  assertion. It does not change RTL/TB/golden/model bytes.

## Packaging, licence, future work

- Apache-2.0 via root `LICENSE`/`NOTICE`; copyright Yakov Kuzmin. Accepted
  RTL/TB/golden remain byte-identical; no SPDX header edits to them.
- No Gowin vendor simulation library, encrypted vendor blobs, AE350/MAC/PHY/
  DDR3 carrier RTL, prebuilt `.fs`, generated `.vo/.vg`, probe projects or
  C_IO3 RTL in this package. No official Gowin IP claim (`ipcore.json` is
  neutral metadata).
- Empty directories do not survive Git/manifests. Helpers must create output
  dirs or carry a tracked file. R3 first clean-regen helper failure is
  preserved in history; later gate/negative evidence was rerun after fixes.
- Systematic throughput is on-chip only with sustained128-bit four words/cycle
  streaming and full-rate load/unload. No gain on100M Ethernet system from
  this IP alone; no system throughput promise.
- P1 feasibility, P2 new shippable wrapper/gates, P3 P&R/I/O constraints,
  P4 bitstream/board KAT and P5 data path are **NOT_RUN** for this release.
  No future result is implied by the `fft_top_shell` precedent. Board/flash
  were not touched by the docs/transport P0 revision.
