# PERFORMANCE — numbers and their exact classes

This file is a truth table, not a benchmark promise. The five rows are
different artifacts/classes and must never be mixed.

**Silicon attribution:** the A2a and A2b numbers below were measured on an
AE350 **carrier that is not shipped in this package** (vendor MAC/PHY/DDR and
board RTL/blobs are excluded pending licence). This package contains RTL IP
only. They are reference context for board work, **not silicon proof of this
IP**, not bundled artifacts and not validation of `fft_shell_minimal_top`.

| Artifact | Figure | Class / conditions |
|---|---:|---|
| accepted C_IO2 shell pnr4 | **45.69 MSPS @36.726 MHz** | **STA prediction**, shell-alone; only with reference `fft_top_shell` demo hierarchy + **351 INS_LOC** + Place4/Route2/clock_route_order0/Route_Maxfan23/convert_sdp32_36_to_sdp16_18. Not silicon, not carrier, not a custom-top guarantee. |
| accepted baseline shell, no INS_LOC | **42.21 MSPS @33.927 MHz** | **STA** shell-alone historical baseline; expected starting range for a custom `fft_shell` top without placement hard blocks. Not a custom-top sign-off. |
| A2a board (non-shipped AE350 carrier) | **31.1 MSPS @25 MHz** | **silicon-confirmed stable on that carrier**, flash known-good there; the only stable working/release board reference. No carrier RTL/bitstream here. |
| A2b board (non-shipped AE350 carrier) | **41.47 MSPS @33.333 MHz** | **silicon-confirmed marginal on that carrier**, SRAM-only characterization; not stable, not flash known-good, not default release. No carrier artifacts here. |
| minimal-top synthesis smoke | **LUT62403 / BSRAM178 logical →290 physical** | **synthesis-only** smoke: 0 errors,797 warnings, timing NOT_MEASURED, no P&R/bitstream. No throughput number is measured. |

## How the STA numbers are derived

Accepted shell builds were constrained at20 ns and **did not close** it:

```
pnr4:     setup slack -7.229 ns at 20 ns -> derived Fmax 36.726 MHz
          full-rate shell 4096 words / 3292 cycles * 36.726 MHz = 45.69 MSPS
baseline: setup slack -9.475 ns at 20 ns -> derived Fmax 33.927 MHz
          full-rate shell 4096 words / 3292 cycles * 33.927 MHz = 42.21 MSPS
```

The Fmax values in MHz are derived from negative slack:
`1000 / (20 + |slack_ns|)` (slack in ns), e.g. `1000/(20+7.229)=36.726 MHz`.
They are derived estimates, **not** met 20 ns constraints. Do not call either
a closed 50 MHz build.
45.69/42.21 MSPS are shell-alone reference figures with the accepted
single-frame full-rate cadence (3292 cycles), not A2a/A2b carrier figures and
not a promise for a custom top. `139.3 MSPS` is only the stopped C_IO3 paper
estimate; it is not a result and must not be published as achievable.

## Exact reproduction recipe for 45.69 MSPS

Without **all** of this set the number is not reproduced:

- Gowin EDA **V1.9.12.02_SP2**;
- device **GW5AST-LV138FPG676AC1/I0** (GW5AST-138B, FCPBGA676A package);
- accepted shell RTL (C_IO2 `fft_shell` + engine/deps), demo top
  **`fft_top_shell`** (internal LFSR/rdy build agents; not minimal IP top);
- reference constraints `constraints/reference/fft_top_shell_demo/j6i_shell.cst`
  with **351 INS_LOC** (290 BSRAM +61 DSP coordinates) and 20 ns pnr4 SDC;
- **Place_Option 4 / Route_Option 2 / clock_route_order 0 / Route_Maxfan 23**;
- `Convert_SDP32_36_to_SDP16_18 = true`.

These options are **read from accepted
`syn_c_io2_shell_pnr4/impl/pnr/cmd.do` SHA-256
`7716EBE4DC8624A5EE964DEDD3C678C696F990E10A37F74BB6CFB44E3F240960`**:
actual lines include `-clock_route_order 0` in addition to
`-place_option 4`, `-route_option 2`, `-route_maxfan 23`, `-posp`, `-o`,
`-convert_sdp32_36_to_sdp16_18`. The accepted shell report §5 prose omitted
`clock_route_order`, but `cmd.do` is the on-disk fact and includes it.

The placement names `u_shell/u_eng/...` belong to that demo hierarchy. For a
custom/minimal top they do not match; use `examples/example.sdc`, adapt
placement constraints to your netlist/target, and measure your own timing.
**45.69 is not promised for a custom top.**

`examples/example.sdc` defaults to **40 ns /25 MHz, the only silicon-stable
board point (A2a, positive slack)**, as a safe starting clock without
placement LOC. It is not production SDC or a custom-top timing guarantee.
That evidence comes from the non-shipped A2a carrier with321 BSRAM and its
base logic; minimal/ custom `fft_shell` has a different netlist and placement.
40 ns is therefore a conservative starting hint transferred only partially,
**not a guarantee or silicon validation of this RTL IP**.
Tighter periods may be possible after your own closure; 20 ns is an
aspiration of the reference demo, not a verified promise.

## Synthesis smoke is not a throughput result

Optional R4 `run syn` on `fft_shell_minimal_top`: Gowin V1.9.12.02_SP2, target
GW5AST-LV138FPG676AC1/I0, real vendor pROMX9, **no** sim model in project.
0 errors, **797 warnings** (754 NL0002 swept constant-controlled
switch/stage notices +43 inherited width/init/etc warnings). Warnings are
inherent to accepted byte-identical RTL; suppressing them by editing source
would invalidate accepted hashes and gates. They are disclosed, not hidden.

Post-synthesis logical census: Register7778, ALU4126, LUT62403, DSP61,
BSRAM178 (=64 SDPB+11 pROM+103 pROMX9). **178 is pre-conversion logical and
must not be used as device utilization.**

The accepted flow requires `Convert_SDP32_36_to_SDP16_18=true`. It maps the
unchanged accepted RTL to **post-conversion physical BSRAM 290/340 =85.3 %**
(128 SDPB+11 pROM+151 pROMX9). `178/340=52.4 %` is wrong capacity planning.
This is the same logical-vs-physical trap that stopped C_IO3. P&R was not
run for the minimal top; 290 is the accepted converted mapping to plan
against, not a claim of minimal-top P&R acceptance.

No timing/P&R/bitstream/silicon claim follows from smoke. `sim/models/pROMX9.v`
is for RTL simulation only; post-conversion GL/netlist simulation is
unsupported and `.vo` is absent.

## Do not publish as truth

- 139.3 MSPS as a result; 41.47 as stable; 45.69 as silicon; production PASS.
- 178/340 as utilization; 797 warnings as zero or as fixed by editing RTL.
