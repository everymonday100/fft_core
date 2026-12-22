# RELEASE_NOTES — v1.0.2-c_io2-shell (package) / RTL IP v1.0.0

Published on <https://github.com/everymonday100/fft_core>. Apache-2.0,
Copyright 2026 Yakov Kuzmin. **RTL IP only, not a board bitstream or
production-timing release.**

## Version identity and SemVer clarity

- **`ip_version = 1.0.0`**: RTL payload content. It does not change in this
  release. The14 RTL files, testbench/golden/model bytes and simulation
  behavior are identical to package v1.0.0/v1.0.1.
- **`package_version = 1.0.2`**: documentation truth, metadata and Git
  distribution protection. `ipcore.json` now carries both fields separately.
- `v1.0.1-c_io2-shell` was **not** an RTL feature or bug-fix release. It added
  only `.gitattributes` (`* -text`) to preserve checkout bytes; its payload
  manifest SHA-256 was the **same** as v1.0.0:
  `309DF116EDC69F72442246BE150C361BF0903728DB4F45EFE8295F6B8AD6F992`.
  The original v1.0.0 release was marked prerelease/superseded with a warning.
- Package v1.0.2 is a new docs/transport manifest and therefore has its own
  manifest SHA-256, shown by the release asset/commit. No functional RTL
  changelog exists for1.0.0→1.0.2 beyond the engine already in1.0.0.

## What changed in package v1.0.2 (P0, docs/transport only)

- Corrected publication/version truth: `ipcore.json status=published`,
  `ip_version`/`package_version` split; removed stale pre-R6/pre-publication
  text from `KNOWN_LIMITATIONS.md`; added `RELEASE_STATUS.md` with gate/class/
  evidence table and explicit PASS/FAIL_RECORDED/SMOKE_ONLY/NOT_RUN statuses.
- Corrected silicon attribution: A2a/A2b ran on the **same Sipeed Tang Mega
  138K Pro Dock** (GW5AST-138B, IDCODE0x0001081B,50 MHz P16) using a
  **different AE350 carrier top that is not shipped**. Carrier is not board.
  `fft_top_shell` is placeable/routed in accepted evidence (140 port bits→85
  placed I/O of292; pnr4 0 unrouted, `.fs`) but is not in this RTL-only
  package. Only `fft_shell_minimal_top` is non-placeable (≈390>292).
- Added `docs/PORTABILITY.md`: Gowin GW5A as-is lock from explicit pROMX9;
  measured15-project `syn_romstyle="logic"` probe on
  2048×9/512×36/1232×16/1232×36; synthetic-data/LUT caveats; reserve lever not
  applied;351 INS_LOC tied to device/package/revision B≠C caveat.
- Added scenario separation in `PERFORMANCE.md`: installed serial single-frame
  busy3292 vs stopped C_IO3 overlap target1240 →`2.655×` research gap, not
  delivered throughput;290 FFT physical vs321 carrier includes+31 base memory
  (DDR3/Ethernet FIFOs), not FFT growth.
- Added `docs/DISTRIBUTION.md` + `docs/distribution_classification.json`:
  145 pure-LF payload files failed CRLF checkout;39 survivors were37 pure-CRLF
  +1 mixed +1 no-newline. `* -text` is mandatory; `text=auto` would normalize/
  change those blobs. `DISTRIBUTION_METADATA.sha256` pins `.gitattributes`
  SHA-256 `346C0F70…D4929C8DA4`; `sim/verify_manifest.py` asserts existence,
  hash and literal `* -text`. RTL payload manifest stays separate.
- Added GitHub issue forms requiring tool/OS versions and manifest verifier
  output for bug/distribution reports.

## Current truth and non-claims

| Class | Number | Scope |
|---|---:|---|
| accepted shell pnr4 | **45.69 MSPS @36.726 MHz STA** | reference demo +351 INS_LOC +Place4/Route2/clock_route_order0/route_maxfan23/conversion true;20 ns slack−7.229; derived Fmax, not closed20 ns |
| baseline shell no INS_LOC | **42.21 MSPS @33.927 MHz STA** |20 ns slack−9.475; starting range only |
| A2a | **31.1 MSPS @25 MHz silicon stable** | same Tang board, non-shipped AE350 carrier; flash known-good there;321/340 incl base31 |
| A2b | **41.47 MSPS @33.333 MHz silicon marginal** | same board/carrier family; SRAM-only, not stable/flash known-good |
| minimal-top synthesis smoke | **LUT62403 / BSRAM178 logical→290 physical** | synthesis-only0 errors/797 warnings; no timing/P&R/bitstream |
| C_IO3 | **stopped** | not accepted/not RTL;139.3 paper estimate, not result |

The public IP is serial single-frame per START, no multi-frame overlap, no
`RUN_FRAMES 0x28`. Physical FFT-only BSRAM is290/340=85.3 %;178 is
pre-conversion logical only. `fft_shell_minimal_top` is an on-chip wiring
template, not a placeable top. `example.sdc` is a40 ns/25 MHz clock-only
starting hint, not production SDC or custom-top guarantee. Model
`sim/models/pROMX9.v` is RTL-simulation-only; post-conversion netlist/GL is
unsupported and `.vo`/GL are not shipped/claimed. No official Gowin IP claim.

## Release evidence retained

- R6 PASS on frozen manifest309…: fresh original52 runs and independent fresh
  clean-clone52, each633/633 expected/found/matched scalars; negatives
 4+5 expected FAIL; integration/guard20/20; regeneration PASS. Later
  docs/transport releases do not edit or re-label R6 evidence.
- R8 first published v1.0.0 audit FAIL (CRLF) is preserved, not hidden;
  v1.0.1 packaging patch passed R8 from a fresh published clone. See
  `docs/DISTRIBUTION.md` and `RELEASE_STATUS.md`.
- P1 feasibility, P2 new wrapper, P3 P&R/I/O timing, P4 bitstream/board KAT,
  P5 data path: **NOT_RUN**. No synthesis/P&R/board/flash was run by P0.
