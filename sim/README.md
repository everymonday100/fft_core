# C_IO2 `fft_shell` RTL IP — portable simulation package (R3)

This directory contains the frozen accepted testbenches/vectors, the
project-authored simulation-only `pROMX9` model, per-target filelists and a
portable Python runner for **G1–G11**. No Gowin vendor simulation model is
required or included.

## Requirements

- Python 3.10+ (validated with Python 3.12.10);
- Icarus Verilog + vvp with SystemVerilog support (`-g2012`; validated with
  Icarus Verilog **12.0 (devel)**, Windows). Other versions/locales may differ
  in `$readmemh`/X behavior; record your versions.
- `iverilog` and `vvp` on `PATH`, or set `IVERILOG` / `VVP` to their
  executables.

No absolute machine paths are used by the package scripts. Run from the
package root (`oac-m2-fft-c_io2/`).

```text
python sim/run.py all
```

The `run.py` command uses `sim/targets/<target>.f` for each TB and records
tool versions, flags, per-run logs, checks and **expected scalar values**
(`expectations` copied from `known_answers.json`) in `R3_SIM_GATE.json`.
Runs are written into fresh directories under `sim/runs/` (or `--outdir`).
`--jobs N` sets parallel vvp jobs. A single gate can be selected, e.g.
`python sim/run.py G10`. `--reuse-results` re-evaluates existing logs without
rerunning vvp; it is only for deterministic report rebuilds.

From `sim/`, `make check` verifies the manifest, elaborates the minimal
example, runs the gates and the byte-identical regeneration check;
`make elab-example`, `make integration-check`, `make negative` are available.
R4's optional Gowin synthesis smoke is tool/licence-dependent and is not run
by the public make targets (the `syn-smoke` target explains this).

## Mandatory ROM/CWD preflight

The RTL contains bare `$readmemh` names (`tw_pre_c00.hex`…,
`sched_kk_0.hex`…, `sched_stage.hex`). For **every** run the runner:

1. requires `known_answers.json` with all required expectation keys and
   `golden.sha256` with all 46 golden/vector SHA expectations; missing/corrupt
   metadata is `PREFLIGHT FAIL`, exit2;
2. verifies all 34 names in `runtime_hex.sha256` exist in `rtl/hex/` and match
   their SHA-256;
3. for the selected vector/golden requires an expected SHA entry, existing
   file and exact SHA, then copies them into the job's fresh CWD as bare
   `vec_in.hex` and `gold.hex`;
4. checks every expected file is present **in the actual vvp CWD**;
5. treats missing `$readmemh` files, missing vector/gold, missing expectation,
   hash mismatch, `Unable to open`, timeout or nonzero vvp exit as hard FAIL;
   it also scans the vvp log for `Unable to open`/readmemh warnings.

Do not run these TBs from the package root expecting `rtl/hex/` to be found:
bare `$readmemh` resolves in the process CWD. An Icarus missing-file warning
can otherwise turn into a wrong-value run rather than a hard error.

## Per-target lists and tests

`sim/targets/*.f` contain the 14 RTL files from `rtl/filelist.f` **plus**
`sim/models/pROMX9.v` **plus exactly one TB**. `rtl/filelist.f` does not list
the model. Five engine TBs share top module `tb_fft_prod`; never compile them
together. The runner compiles separately for each target.

| TB target | Top | Gates |
|---|---|---|
| `g1_marker` | `tb_fft_prod` | G1 marker: 4096 output words + memory readback |
| `g2_loadkat` | `tb_fft_prod` | G2 load KAT: 4096 unique cells, 0 dups |
| `g3_g4_io2` | `tb_fft_prod` | G3 FFT 10 vectors; G4 IFFT 10 vectors |
| `g5_roundtrip` | `tb_fft_prod` | G5 roundtrip 6 vectors, max_err=0 |
| `g6_engine_stress` | `tb_fft_prod` | G6 stress (`+stall`, `+ifft`) |
| `g7_reg` | `tb_shell_reg` | G7 register map/AHB 33 checks |
| `g8_g9_g11_stress` | `tb_shell_stress` | G8 flags, G9 counters, G11 backpressure |
| `g10_stream` | `tb_shell_stream` | G10 width adapter/full-rate frame |

Golden/vector files are copied read-only from `sim/golden/` into the job dir.
The five engine TBs read `vec_in.hex`/`gold.hex`; `tb_shell_reg` reads no
vectors. `G3/G4/G6` plusargs and expected CHK/CHK2 values are in
`known_answers.json`.

## Independent `pROMX9` behavioral model

`sim/models/pROMX9.v` is a clean project-authored functional model written to
the fixed configuration in `../docs/PRIMITIVE_SPEC.md`:

```
READ_MODE=0, BIT_WIDTH=36, RESET_MODE="SYNC"
48 instances (12 per m2_rom_*), each with 64 INIT_RAM_00..3F parameters
one synchronous 36-bit read per CLK with CE=1; word address = AD[13:5]
```

It loads each instance's hardcoded parameters; it does not read any hex. It
is **RTL simulation only**: never add it to `rtl/filelist.f`, never send it
to Gowin synthesis (it would conflict with the real primitive), and do not
confuse it with the vendor library. Missing/unread storage is not silently
zeroed. `NOTICE` marks the model as project-authored. **Post-PnR/netlist
simulation is not supported**: converted netlists contain 16/18-bit Gowin
primitives, so the fixed-36-bit guard deliberately `$fatal`s. No `.vo` is
shipped; GL for v1.0.0 is not claimed.
An `initial` guard rejects unsupported `READ_MODE`/`BIT_WIDTH`/`RESET_MODE`
with `$fatal`; the R4 guard test passes a wrong `BIT_WIDTH=18` and confirms
nonzero exit. The 48 accepted instances all use the supported fixed values.

## Negative controls and regeneration

```text
python sim/negative_controls.py
python sim/check_regeneration.py
```

Negative controls copy **only this package** to disposable directories and
there (1) corrupt the golden, (2) delete one runtime hex, (3) delete the
selected vector, (4) remove the selected golden SHA expectation, (5) perturb
the model's word-address/INIT packing. All five must fail for the intended
reason; the staged files are never edited. Golden/hash cases now fail earlier
in the hardened preflight rather than reaching vvp; R3 history is preserved
outside the public package. Results/logs are written under `negative_controls/`
by default or to `R3_NEGATIVE_LOGDIR` if set.

`check_regeneration.py` copies `tools/regenerate/` to a temporary directory,
runs the project-authored generators and checks **34/34 hex +
`fft_twiddle_pre.v` byte-identical**. Generators write into their own tree,
so never run them in-place in this immutable package.

## Packaging / empty-directory rule (R3 lesson)

Git and a file manifest do not carry empty directories. No required output
directory may exist only as an empty folder: the code/helper must create its
own output directory or the directory must contain a tracked file.
`check_regeneration.py` creates `r6/p4/src` in its temporary copy because the
first clean clone exposed this exact failure. The first failed clean log is
preserved in the private release history rather than erased.

If the model, runner or a helper is changed after a gate run: rerun the
affected positive gates and negative controls, refresh `RELEASE_MANIFEST.sha256`
and preserve the old failure log with its explanation. Do not edit accepted
RTL/TB/golden to make a helper pass. R4 strengthened preflight after R3; see
the release records for the affected rerun evidence. R6 repeated the full
fresh original+clean-clone gate on manifest309…; R8 repeated it from the
published artifact. Any later package manifest with tool change must repeat
its own affected gates.

## Byte-preserving Git delivery (R8 lesson, package v1.0.2)

`verify_manifest.py` verifies the RTL payload `entries/ok/bad/missing` **and**
separately asserts the delivery guarantee: `.gitattributes` exists, matches
the manifest-listed `DISTRIBUTION_METADATA.sha256`
(`346C0F70…D4929C8DA4`), and contains the literal `* -text` rule. The payload
manifest intentionally does not list `.gitattributes`; its separate pin keeps
deletion/mutation from silently returning Windows CRLF checkout failures.
`.git` internals are ignored as metadata and `extra` is informational, never
a gate. Details and the39/145 byte classification: `../docs/DISTRIBUTION.md`.

## Known-answer points that must not be “normalized”

- six-gate engine TB (`tb_io2`) with its initial load-valid gap:
  **frame_cycles=2052**, cycles=1239, writes=24576;
- continuous shell stream: **busy=3292, frame_cycles=2051**, AHB start→done
  3296, CHK `fde2fdad`, width checks 2048/0;
- G10 `out.txt`: 42 730 B, 4096 words, SHA-256
  `27578BC021C4D126BE312C158DF4A6F5D0642E9885331B064C7CD5A5AD9BBD1C`;
- G5 roundtrip 6/6 max_err=0; G6 flags=1/1/1; G7 33 checks/0 errors; G11
  16 checks/0 errors, flags 7.

These values are recorded from the accepted shell run; R3 must reproduce
them with the independent model, not edit RTL/TB/golden. If a value differs,
fix the model or runner and rerun. See `../KNOWN_ANSWERS.md`.
