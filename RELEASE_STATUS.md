# RELEASE_STATUS — package v1.0.2-c_io2-shell

**IP content version:** `1.0.0` (accepted RTL payload, unchanged).
**Package version:** `1.0.2` (documentation and Git distribution metadata).
**Status:** published RTL IP release; Apache-2.0, Copyright 2026 Yakov Kuzmin.
Repository: <https://github.com/everymonday100/fft_core>.

`ip_version` and `package_version` are deliberately separate. A docs or
transport revision does not mean the FFT core RTL changed. The RTL, testbench,
golden, known-answer and simulation-model bytes are identical across package
v1.0.0, v1.0.1 and v1.0.2; R6 evidence remains attributed to its frozen
manifest and is not rewritten by document releases.

## Gate status

Release-root evidence files are named here for audit traceability; they are
private release records, not additional public package payload. "PASS" below
never upgrades a simulation/synthesis-only class into silicon or production.

| Gate / stage | Status | Evidence carrier / artifact | Class / scope |
|---|---|---|---|
| R0–R1 scope + licence | **PASS** | owner scope/sign-off; root `LICENSE`, `NOTICE` | Apache-2.0; vendor model/board `.fs` excluded |
| R2 static closure + regeneration | **PASS** | `R2_*` audit, `R3_REGENERATED...`; 34/34 hex + twiddle RTL byte-identical | static/regeneration only |
| R3 RTL known-answer G1–G11 | **PASS** | `R3_SIM_GATE.json`; original known-good evidence,52 vvp runs | RTL simulation with project-authored model |
| R4 integration + input preflight | **PASS** | `R4_INTEGRATION_GATE.json` 20/20; five input/model negative controls expected FAIL; coverage controls | ports/docs/preflight; not silicon |
| R4 minimal-top synthesis smoke | **PASS_SMOKE_ONLY** | `R4_SYN_SMOKE.json`; `docs/SYNTHESIS_SMOKE.md` | synthesis-only,0 errors/797 warnings, no timing/P&R/bitstream |
| R5 documentation truth | **PASS** | `R5_REPORT.md`, `R5_INTEGRATION_GATE.json`, `R5_MINIMAL_TOP_COVERAGE.json` | docs/static truth only |
| R6 fresh release evidence | **PASS** | `R6_RELEASE_GATE.json`; original and manifest-only clean clone, each fresh52 runs and633/633 scalar triples | RTL simulation with independent project-authored model |
| R7 first publication | **PASS then SUPERSEDED** | initial tag `v1.0.0-c_io2-shell`, commit `f6728d3…f842dc9`; `R7_PUBLICATION_EVIDENCE.json` | initial Git payload correct; checkout defect found by R8 |
| R8 first published-tag clone | **FAIL_RECORDED** | `R8_FAILED_AUDIT_0.json`;145 files LF→CRLF under system `core.autocrlf=true` | packaging/transport defect, not RTL/manifest corruption |
| R8 after transparent packaging patch | **PASS** | published `v1.0.1-c_io2-shell`, commit `5267c5f…eeab1d2`; `R8_RELEASE_GATE.json`14/14; fresh52/633 | published-clone evidence; manifest-listed payload unchanged |
| P0 truth/version/distribution revision | **PASS** | this package v1.0.2; local validation records under release root; new manifest requires separate owner publication approval | docs + Git distribution metadata only; no RTL/TB/golden change |
| P1 feasibility read-only | **NOT_RUN** | — | planned next; no feasibility result claimed |
| P2 new wrapper RTL + gates | **NOT_RUN** | — | no new RTL in this release |
| P3 P&R + real I/O constraints | **NOT_RUN** | — | no new P&R or timing closure claimed |
| P4 bitstream + board KAT for shippable top | **NOT_RUN** | — | no `.fs`, no board/flash action in P0 |
| P5 DMA/DDR/Ethernet data path | **NOT_RUN** | — | separate future pre-registration required |

## Performance classes — do not merge

| Class | Number | Exact attribution |
|---|---:|---|
| accepted shell pnr4 | **45.69 MSPS @36.726 MHz STA** | reference `fft_top_shell` demo,351 INS_LOC,Place4/Route2/clock_route_order0/route_maxfan23/conversion true;20 ns slack−7.229; derived Fmax, not closed20 ns |
| baseline shell no INS_LOC | **42.21 MSPS @33.927 MHz STA** |20 ns slack−9.475; starting range only |
| A2a | **31.1 MSPS @25 MHz silicon stable** | same **Sipeed Tang Mega 138K Pro Dock**,GW5AST-138B,IDCODE0x0001081B,50 MHz P16; **different AE350 carrier top not shipped**; flash known-good there;321/340 BSRAM |
| A2b | **41.47 MSPS @33.333 MHz silicon marginal** | same board and non-shipped carrier family; SRAM-only, not stable/flash known-good |
| minimal-top synthesis smoke | **LUT62403 / BSRAM178 logical →290 physical** | synthesis-only,0 errors/797 warnings; no timing/P&R/bitstream |
| C_IO3 | **stopped** | not accepted/not RTL;139.3 is paper estimate, not result |

`fft_top_shell` is a **placeable and already routed** reference demo/build top
(140 port bits→85 placed I/O of292; accepted pnr4 0 unrouted and `.fs`), but it
is not included in this RTL-only package. Only `fft_shell_minimal_top` is
non-placeable (≈390 placeable I/O>292) and is a wiring template, not a board
top. Board identity and artefacts are explained in `PERFORMANCE.md`,
`KNOWN_LIMITATIONS.md`.

## Delivery principle

`VERIFY_AT_CONSUMPTION`: a hash is authoritative only at the bytes actually
consumed. Authoring staging, Git blob and checkout are different carriers.
The first R8 audit failed because a standard Windows checkout silently
changed LF→CRLF; the failed audit is preserved and fixed by transport
metadata, not by rewriting RTL or weakening hashes. See
`docs/DISTRIBUTION.md` for byte-class evidence and protected
`.gitattributes`.
