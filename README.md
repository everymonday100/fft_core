# OAC-M2 C_IO2 `fft_shell` RTL IP

**Status:** v1.0.0-c_io2-shell release candidate, R5 documentation complete.
**Not yet published:** R6 release gate and owner publish approval are still
required. No production timing/PASS, silicon or official Gowin IP claim.

License: **Apache-2.0**, Copyright 2026 Yakov Kuzmin. See `LICENSE`, `NOTICE`.

## What it is

`fft_shell` is a 4096-point radix-4 FFT/IFFT fixed-point engine with Q1.15
complex data, saturating scaling/conjugation, a 128-bit on-chip data plane
(four complex words/beat), and an AHB-Lite control/status register shell.
Stable throughput reference: **A2a board 31.1 MSPS @25 MHz** (silicon,
flash known-good). The RTL IP is the accepted C_IO2 shell; C_IO3 overlap is
stopped and absent.

- Integration top: **`fft_shell`** (`rtl/fft_shell.v`).
- Port-connection template: **`fft_shell_minimal_top`**
  (`examples/fft_shell_minimal_top.v`, 22 real ports; no internal agents).
  **Not a placeable P&R top for GW5AST-138B:** full445 port bits prune to
  ≈390 placeable I/O vs292 available; the256-bit load/unload planes must stay
  on-chip in real use. `run syn` succeeds because it does not place.
- Demo/build carrier `fft_top_shell` is not the public integration IP.
- Register map: only byte offsets `0x00..0x24`; no `RUN_FRAMES 0x28`.

## Quick start

Requirements: Python3.10+, Icarus Verilog/vvp with `-g2012`. Validated on
Windows10 x64 with Icarus12.0 (devel) s20150603 and Python3.12.10; Linux/macOS
execution is untested. Tool code uses `pathlib`/`subprocess`, no Windows-only
shell. If tools are not on PATH set `IVERILOG`/`VVP`.

From this package root:

```text
python sim/run.py all              # fresh G1-G11, 52 vvp runs, known-answer gates
python sim/check_r4.py all         # integration/ports/registers/SDC/guard/elab checks
python sim/audit_minimal_coverage.py
python sim/check_regeneration.py  # 34/34 hex + twiddle RTL byte-identical
python sim/negative_controls.py   # five expected hard failures in disposable copies
python sim/verify_manifest.py
```

Or from `sim/`: `make check`, `make negative`, `make elab-example`.
`KNOWN_ANSWERS.md` records the frozen golden/sha values, including the real
**six-gate frame2052 vs continuous shell stream2051** difference. The runner
stages all34 bare-name ROM hex + selected bare `vec_in.hex`/`gold.hex` into
each vvp CWD and hard-fails missing inputs/hash expectations/warnings. Custom
scripts must follow `docs/INTEGRATION.md` §CWD; a missing `$readmemh` file can
otherwise be only a warning and produce wrong data.

## Integrating and synthesizing

Read `docs/INTEGRATION.md` and `docs/REGISTER_MAP.md`. Instantiate
`fft_shell` or use `fft_shell_minimal_top.v` as the wiring template for an
on-chip integration (not as a board/pin top; see above), connect streams/AHB
internally, and drive `load_valid`/`unload_ready` by valid/ready handshake. One frame per
accepted START (no multi-frame overlap). `obs` is an XOR observation fold, not
a data tap; minimal top exposes real `unload_data[127:0]`.

For RTL simulation use `sim/targets/*.f` (14 RTL + simulation-only
`sim/models/pROMX9.v` + one TB). **Never add the model to `rtl/filelist.f` or
synthesis.** The model is RTL-simulation-only for the fixed 36-bit original
configuration; converted netlists have 16/18-bit primitives and are not
supported by it (the guard `$fatal`s). No `.vo` is shipped; GL is not claimed.

As-is synthesis targets **Gowin GW5A** only: `rtl/rom/rom_*.v` instantiate
explicit Gowin `pROMX9` (48 logical wrappers). Other families require a
separate ROM-wrapper port, not promised here. Provide real Gowin primitives
and make `rtl/hex/` resolvable for `$readmemh` initialization. Keep accepted
RTL/TBs byte-identical; license is applied via root `LICENSE`/`NOTICE` and
manifest, not by editing frozen source headers.

### Synthesis smoke and resource truth

Optional R4 `run syn` on the minimal top: **0 errors, 797 inherited disclosed
warnings**, timing not measured, no P&R/bitstream. Pre-conversion logical
LUT62403, ALU4126, Register7778, DSP61, **BSRAM178 logical**. Under the
mandatory accepted conversion, physical BSRAM is **290/340 =85.3 %**
(128 SDPB+11 pROM+151 pROMX9). **Do not quote 178/340=52.4 % as device
utilization.** See `docs/SYNTHESIS_SMOKE.md` for warning classification and
independent minimal-top coverage audit (267/267 engine bits to `obs`; 229
direct shell output bits to pins).

## Timing truth (five distinct classes)

| Artifact | Figure | Class |
|---|---:|---|
| shell pnr4 | 45.69 MSPS @36.726 MHz | **STA** shell-alone reference; requires demo `fft_top_shell` hierarchy +351 INS_LOC +Place4/Route2/Maxfan23/conversion true |
| baseline shell without INS_LOC | 42.21 MSPS @33.927 MHz | STA; expected starting range for a custom top without placement hard blocks |
| A2a board (non-shipped AE350 carrier) | 31.1 MSPS @25 MHz | silicon-confirmed **stable** on that carrier, flash known-good there; carrier vendor MAC/PHY/DDR excluded from package, not silicon proof of this IP |
| A2b board (non-shipped AE350 carrier) | 41.47 MSPS @33.333 MHz | silicon-confirmed **marginal**, SRAM-only on that carrier; not stable, not flash known-good; no carrier artifacts shipped |
| minimal-top synthesis smoke | LUT62403 / BSRAM178 logical →290 physical | **synthesis-only**; no timing, no P&R acceptance, no bitstream |

Accepted builds do **not** close20 ns: pnr4 setup slack −7.229 ns (derived
Fmax36.726), baseline −9.475 ns (derived Fmax33.927). Fmax is derived from
negative slack, not a met constraint. `examples/example.sdc` defaults to
**40 ns /25 MHz**, the only silicon-stable board point, a safe starting clock
for custom integration, not a timing guarantee. It comes from the non-shipped
A2a carrier at321 BSRAM with base logic; minimal/custom top differs and is
not silicon-validated. Tighter custom periods need
your own closure. Full truth/reproduction recipe: `PERFORMANCE.md` and
`KNOWN_LIMITATIONS.md`.

## Boundaries / exclusions

No vendor Gowin simulation library, encrypted vendor blobs, board
AE350/MAC/PHY/DDR sources, prebuilt `.fs`, post-synth `.vo/.vg`, or C_IO3 RTL
is included. A2a board reference is a separate optional package only after
licence review (not v1.0.0). A2b is not released as stable. Package is not an
official Gowin IP claim; `ipcore.json` is neutral metadata.

See `KNOWN_LIMITATIONS.md`, `RELEASE_NOTES.md`, `docs/INTEGRATION.md`,
`docs/REGISTER_MAP.md`, `docs/SYNTHESIS_SMOKE.md`, `LICENSE`, `NOTICE`,
`RELEASE_MANIFEST.sha256`.
