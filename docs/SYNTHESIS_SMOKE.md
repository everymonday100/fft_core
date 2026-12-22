# Optional synthesis smoke — R4/R5 (smoke only, not acceptance)

An optional, single sequential **Gowin synthesis-only** smoke ran on
`examples/fft_shell_minimal_top.v`: public `rtl/filelist.f` 14 RTL files plus
that wrapper, using the real Gowin `pROMX9` from the tool installation.
`sim/models/pROMX9.v` was **not** in the project. No P&R was run.

## Result and stage-aware resources

- Tool: Gowin EDA **V1.9.12.02_SP2** `gw_sh`, target
  **GW5AST-LV138FPG676AC1/I0** / GW5AST-138B.
- Command: `open_project ...; set_option -top_module fft_shell_minimal_top;
  run syn; exit`; log confirms that top. Synthesis finished with **0 ERROR
  lines** and **797 disclosed WARN lines** (not warning-free; see below).
- **Pre-conversion synthesis logical census:** Register **7778**, ALU **4126**,
  LUT **62403**, MULTALU27X18 **61**, BSRAM **178 logical**.

### 178 BSRAM is NOT physical utilization

`178` is pre-conversion logical (`64 SDPB + 11 pROM + 103 pROMX9`). The
accepted pnr4 flow has **`Convert_SDP32_36_to_SDP16_18 = true` mandatory**;
the same accepted RTL then maps to:

| Stage | SDPB | pROM | pROMX9 | BSRAM | Utilization / meaning |
|---|---:|---:|---:|---:|---|
| minimal smoke — **pre-conversion logical** | 64 | 11 | 103 | **178** | logical census only; **not** 178/340 utilization |
| accepted pnr4 — **post-conversion physical** | 128 | 11 | 151 | **290/340** | **85.3 % real device utilization** |

`178/340 = 52.4 %` must **not** be published as device utilization. The ratio
290/178 ≈1.63 is exactly the logical-vs-physical trap that stopped C_IO3
(+32 logical became +64 physical). P&R was not run for the minimal top; 290
is the accepted converted mapping of this unchanged RTL, and is the number to
plan capacity against. The smoke does not claim post-P&R resource acceptance.

## Warnings classified, inherited from accepted byte-identical RTL

797 = **754 `NL0002`** swept-module notices + 6 EX3670 port width12→11 +
28 EX2526 hex entry20→18 width +5 EX3791 expression truncation +2 CV0020 +
1 CV0018 +1 EX3858.

The 754 `NL0002` are **only**:

| Narrow module class | Notices | Meaning |
|---|---:|---|
| `benes_switch_2x2` | 710 | constant-controlled/unused switch branches after proven schedule/width optimization |
| `benes_stage_32` | 44 | enclosing stage whose switches were optimized; nested notice, not 44 extra functional blocks |
| anything else | **0** | no registers, memories, ROMs, multipliers, engines or other module classes were swept |

Direct comparison with the accepted demo synthesis log
(`syn_c_io2_shell/syn.log`, demo top `fft_top_shell`):

| Warning class | Minimal-top smoke | Accepted demo `syn.log` | Match |
|---|---:|---:|---|
| NL0002 `benes_switch_2x2` | 710 | 710 | yes |
| NL0002 `benes_stage_32` | 44 | 44 | yes |
| NL0002 other module class | 0 | 0 | yes |
| EX2526 | 28 | 28 | yes |
| EX3670 | 6 | 6 | yes |
| EX3791 | 5 | 5 | yes |
| CV0020 | 2 | 2 | yes |
| EX3858 | 1 | 1 | yes |
| CV0018 | 1 | 1 | yes |
| **Total** | **797** | **797** | **yes** |

The accepted demo synthesis log has the same warning-type counts (`NL0002`
754, EX2526 28, EX3670 6, EX3791 5, CV0020 2, EX3858/CV0018 1 each) because
the RTL is byte-identical. These warnings are an inherent property of the
frozen accepted sources; suppressing them by editing RTL would change SHA-256
and invalidate the gates. That is a deliberate principle, not negligence.

**Coverage on minimal top was audited independently, not inherited from the
demo's 267/267.** `sim/audit_minimal_coverage.py` reports:
267/267 engine output bits reach `fft_shell.obs`; all **229 `fft_shell`
output bits** (9 names) are wired directly to top output pins with no fold or
truncation; all **216 input bits** are live direct top inputs; wrapper has
zero internal nets/agents. In particular `unload_data[127:0]` is a real
128-bit top output (more observable than demo's XOR-fold-only view). The
audit found **no swept class outside the two constant-selector classes above**.
This is static RTL port coverage + synthesis census, not gate-level
simulation/timing sign-off of the netlist.
The audit is treated as an instrument and has four negative controls:
`python sim/audit_minimal_coverage.py --negative-control` performs
in-memory-only mutations. Top mutations disconnect `obs` (tie to0) and
truncate top `unload_data` to64 bits → FAIL missing `obs`32 / `unload_data`128.
Shell/obs-closure mutations remove `rd_data` from the fold (`^ rd_data` →
`^ 32'd0`) and zero `eng_unload_data[127:96]` → both FAIL through
`missing_engine_outputs`: `("rd_data",32)` and `("unload_data",32)`.
Thus both identity/width and alias-closure halves are exercised; staged
files are not edited. Evidence: private `R5_COVERAGE_NEGATIVE_CONTROLS.json`.
The expected counts267/229/216 are intentional pins for the accepted RTL
hashes (drift detector), not universal constants: porting the IP requires
updating pins and rerunning gates, not deleting the checks.

## Scope and non-claims

- Only `run syn` was invoked; `gprj.user` records Synthesis complete, P&R not
  run. No `process_config` was produced by synth-only; no process/P&R option
  acceptance is claimed.
- **Timing NOT_MEASURED, P&R acceptance NOT_CLAIMED, bitstream NOT_GENERATED,
  silicon/production NOT_CLAIMED, GL NOT_CLAIMED.**
- **Minimal top is not placeable on GW5AST-138B:** it exposes≈445 port bits,
  ≈390 placeable after pruning55 unused inputs, against292 pins. `run syn`
  does not place and therefore cannot catch this. It is a wiring template
  for on-chip data planes only; no P&R as top was run or is expected to fit.
- The generated netlist is private smoke evidence, not included in this
  public package or manifest. RTL-simulation model `pROMX9.v` is not usable
  for post-conversion netlist simulation (16/18-bit primitives trigger its
  fixed-parameter guard); `.vo` is absent and netlist sim is unsupported in
  v1.0.0.

R5 audit JSONs: private `R5_SYNTH_CLASSIFICATION.json` and
`R5_MINIMAL_TOP_COVERAGE.json`; public port audit is reproducible via
`python sim/audit_minimal_coverage.py`.
