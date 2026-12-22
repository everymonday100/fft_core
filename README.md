# OAC-M2 C_IO2 `fft_shell` RTL IP

**Status:** published RTL IP release, **package v1.0.2-c_io2-shell**;
**IP RTL content v1.0.0** (unchanged since first publication). No production
timing/PASS, silicon qualification of this RTL-only package or official
Gowin IP claim. See `RELEASE_STATUS.md` and `RELEASE_NOTES.md`.

License: **Apache-2.0**, Copyright 2026 Yakov Kuzmin. See `LICENSE`, `NOTICE`.

## What it is

`fft_shell` is a 4096-point radix-4 FFT/IFFT fixed-point engine with Q1.15
complex data, saturating scaling/conjugation, a 128-bit on-chip data plane
(four complex words/beat), and an AHB-Lite control/status register shell.
Stable throughput reference: **A2a board 31.1 MSPS @25 MHz** (silicon,
flash known-good) measured on the same Sipeed Tang Mega 138K Pro Dock with a
different AE350 carrier top that is not shipped. The RTL IP is the accepted
C_IO2 shell; C_IO3 overlap is stopped and absent.

- Integration top: **`fft_shell`** (`rtl/fft_shell.v`).
- Port-connection template: **`fft_shell_minimal_top`**
  (`examples/fft_shell_minimal_top.v`, 22 real ports; no internal agents).
  **Not a placeable P&R top for GW5AST-138B:** full445 port bits prune to
  ≈390 placeable I/O vs292 available; the256-bit load/unload planes must stay
  on-chip in real use. `run syn` succeeds because it does not place.
- Reference demo/build carrier **`fft_top_shell` is placeable and already
  routed** (140 port bits→85 placed I/O of292; accepted pnr4 0 unrouted with
  `.fs`) but is not included in this RTL-only package and is not the public
  `fft_shell` integration top. Only `fft_shell_minimal_top` is non-placeable.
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
python sim/check_p0.py --negative-control  # v1.0.2 truth + distribution-metadata guard controls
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
| A2a on Tang Mega 138K Pro Dock (non-shipped AE350 carrier top) | 31.1 MSPS @25 MHz | silicon-confirmed **stable** on that carrier, flash known-good there; same board, different top-level; vendor MAC/PHY/DDR excluded, not silicon proof of this RTL IP |
| A2b on Tang Mega 138K Pro Dock (non-shipped AE350 carrier top) | 41.47 MSPS @33.333 MHz | silicon-confirmed **marginal**, SRAM-only on that carrier; not stable, not flash known-good; no carrier artifacts shipped |
| minimal-top synthesis smoke | LUT62403 / BSRAM178 logical →290 physical | **synthesis-only**; no timing, no P&R acceptance, no bitstream |

Accepted builds do **not** close20 ns: pnr4 setup slack −7.229 ns (derived
Fmax36.726), baseline −9.475 ns (derived Fmax33.927). Fmax is derived from
negative slack, not a met constraint. `examples/example.sdc` defaults to
**40 ns /25 MHz**, the only silicon-stable board point, a safe starting clock
for custom integration, not a timing guarantee. It comes from the measured
A2a run on the same Tang board with the non-shipped AE350 carrier top at321
BSRAM (FFT290 + base31); minimal/custom top differs and is
not silicon-validated. Tighter custom periods need
your own closure. Full truth/reproduction recipe: `PERFORMANCE.md` and
`KNOWN_LIMITATIONS.md`.

## Boundaries / exclusions

No vendor Gowin simulation library, encrypted vendor blobs, AE350 carrier
MAC/PHY/DDR sources, prebuilt `.fs`, post-synth `.vo/.vg`, or C_IO3 RTL is
included. A2a/A2b board-carrier artifacts are not in this RTL-only package;
A2b is not stable. Package is not an official Gowin IP claim; `ipcore.json`
is neutral metadata. Portability paths/limits: `docs/PORTABILITY.md`.
Git byte delivery protection: `docs/DISTRIBUTION.md`.
For bug or clone/distribution reports use the GitHub issue forms under
`.github/ISSUE_TEMPLATE/`; include OS/tool versions and full
`python sim/verify_manifest.py` output.

See `KNOWN_LIMITATIONS.md`, `RELEASE_NOTES.md`, `RELEASE_STATUS.md`,
`docs/INTEGRATION.md`, `docs/REGISTER_MAP.md`, `docs/SYNTHESIS_SMOKE.md`,
`docs/PORTABILITY.md`, `docs/DISTRIBUTION.md`, `LICENSE`, `NOTICE`,
`RELEASE_MANIFEST.sha256` and `DISTRIBUTION_METADATA.sha256`.
