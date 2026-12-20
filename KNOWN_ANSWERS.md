# KNOWN_ANSWERS — recorded KAT reference values for R3

These values were recorded from the accepted frozen C_IO2 shell simulation
(before the independent R3 model), not fitted to it. R3 must reproduce them
with `sim/models/pROMX9.v`; only the model or runner may be fixed on mismatch.
The machine-readable copy is `sim/known_answers.json`.

## Engine gates (six-gate TBs, `tb_fft_prod`)

Every FFT/IFFT case below has `cycles=1239`, `frame_cycles=2052`,
`unloaded=1024`, `writes=24576`, `mismatches=0`, result PASS.

### G3 FFT (10/10) — `tb_io2.v`, no arguments

| vector | CHK_OUT |
|---|---:|
| dc | `00007ff9` |
| nyquist | `00007ffa` |
| impulse | `00000080` |
| random_full | `fde2fdad` |
| chirp | `00c1ffce` |
| twiddle_neg | `00000000` |
| zero | `00000000` |
| twiddle_pos | `00000075` |
| min_negative | `00008006` |
| mixed_extreme | `ff4aff7e` |

### G4 IFFT (10/10) — `tb_io2.v +ifft`

| vector | CHK_OUT |
|---|---:|
| ifft_zero | `00000000` |
| ifft_nyquist | `00007ffa` |
| ifft_dc | `00007ff9` |
| ifft_impulse_freq | `00000080` |
| ifft_chirp | `00c1ffce` |
| ifft_min_negative_real | `00008006` |
| ifft_both_min_negative | `7ff98006` |
| ifft_min_negative_imag | `7ff90000` |
| ifft_random_full | `fcbb0443` |
| ifft_mixed_extreme | `4719fe44` |

### G5 roundtrip (6/6) — `tb_roundtrip.v`

Both frames: unloads=1024, frame_cycles=2052. Frame 2 IFFT mismatches=0;
`ROUNDTRIP max_err_lsb=0`.

| vector | frame 1 FFT CHK | frame 2 IFFT CHK |
|---|---:|---:|
| impulse | `00000080` | `00000008` |
| chirp | `00c1ffce` | `0001fffe` |
| random_full | `fde2fdad` | `fffb001f` |
| min_negative | `00008006` | `0000ff80` |
| mixed_extreme | `ff4aff7e` | `ffe9ffeb` |
| ifft_min_negative_imag | `80060000` | `00800000` |

### G6 I/O stress — `tb_stress.v` and `+stall` variants

- `tb_stress` random_full: `IO STRESS PASS`, flags underflow=1 overflow=1
  frame_error=1, unloaded=1024, stall_cycles=365, mismatches=0,
  chk=`fde2fdad`.
- 10 FFT `+stall` cases and 10 IFFT `+ifft +stall` cases all PASS, CHK equal
  the corresponding G3/G4 table, unloaded=1024, writes=24576,
  `frame_cycles=2364`, `cycles=1239`.

### G1/G2

- G1 marker (`tb_marker.v`, random_full): stream `out.txt` 4096/4096 equals
  `gold.hex`; DUT readback `lane_mem.txt` 4096/4096 equals gold; 16/16
  boundary addresses (512..515, 1536..1539, 2560..2563, 3584..3587) PASS;
  `MARKER PASS`; log result `cycles=1239 mismatches=0 writes=24576
  chk=fde2fdad`, `frame_cycles=2052 unloaded=1024 frame_total=3293`.
- G2 load KAT (`tb_loadkat.v`, random_full): `LOADKAT writes=4096 groups=1024
  cycles=1239 writes_engine=24576`; `load_writes.txt` has4096 unique cells
  (4096 LO lines), 0 duplicates.

## Shell gates G7–G11 (accepted RTL top `fft_shell`)

| Gate | Expected recorded values |
|---|---|
| G7 `tb_shell_reg` | `SHELL_REG checks=33 errors=0`, PASS |
| G8 sticky/clear flags | frame2 reads7 from frame1, clear→0, frame3 new underflow→1 |
| G9 counters | frame1 mid exp_ld=6 exp_ul=0; LDSTALL after ignored START=6; final LDSTALL=`00000006` (6), ULSTALL=`0000007c` (124); frame2 clean zeros |
| G10 `tb_shell_stream` | busy=3292, lg=1024, unloaded=1024, mismatches=0, frame_end=1; AHB start→done=3296, width_checks=2048, width_mismatches=0; CHK_OUT=`fde2fdad`, FRAME_CYCLES=`00000803`=2051, WR_COUNT=`00006000`=24576, CYCLES=`000004d7`=1239, STAGE5, FLAGS0, stalls0; 12 checks/0 errors; `SHELL_STREAM PASS` |
| G10 stream artifact | `out.txt` 42 730 B, 4096 words, SHA-256 `27578BC021C4D126BE312C158DF4A6F5D0642E9885331B064C7CD5A5AD9BBD1C` (equal frozen `shell/run_stream/out.txt`) |
| G11 shell stress | `SHELL_STRESS checks=16 errors=0 mism=0 total_un=2048`, PASS; frame1 mism0, frame2 mism0; flags7 read in frame2 then cleared0; frame3 new underflow1 |

### Two frame numbers are both real

`tb_io2`/frozen six-gate TB inserts one initial cycle with `load_valid=0`, so
its clean full-rate frame is **2052** `frame_cycles`. `tb_shell_stream`
drives `load_valid=1` continuously and reports **2051** `frame_cycles` and
busy **3292**. Do not unify them or “fix” either TB. The installed-IP known
answer includes both.

The reference RTL-only/meta numbers are separate: `45.69 MSPS @36.726 MHz`
is pnr4 STA for the `fft_top_shell` demo hierarchy +351 `INS_LOC` (Place4 /
Route2 / Maxfan23 / conversion true), not silicon and not a custom-top
promise; without INS_LOC baseline33.927 MHz/42.21 MSPS. A2a stable board
known-good is31.1 MSPS@25; A2b41.47 is marginal SRAM-only characterization;
C_IO3 is stopped and absent.
