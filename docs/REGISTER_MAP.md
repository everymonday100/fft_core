# REGISTER_MAP — `fft_shell` AHB-Lite control registers

Source of truth: accepted `rtl/fft_shell.v` (A0D65534…). HADDR low byte
selects offset; 32-bit word accesses only. Slave is zero-wait
(`HREADYOUT=1`, `HRESP=OKAY`); address phase accepted on
`HSEL & HREADYIN & HTRANS[1]`, data phase next cycle while HREADYIN permits.
Sub-word writes are ignored. Unmapped reads return0. **No register at
0x28; RUN_FRAMES is C_IO3 and is not part of this IP.**

| Offset | Name | Access / fields | Reset / side effect |
|---:|---|---|---|
| `0x00` | `CTRL` | `[0]` START W1P (reads0); `[1]` IFFT_MODE RW; other bits0 | reset mode0. START accepted only when engine idle; ignored while BUSY. Mode write while busy is applied to mode_r and can trigger `frame_error`; set only while idle. Reads `{30'b0, mode_r, 1'b0}` |
| `0x04` | `STATUS` | `[0]` DONE sticky; `[1]` BUSY; other0 | reset0. DONE set by engine done, cleared on accepted START; BUSY reflects active frame |
| `0x08` | `CHK_OUT` | engine per-frame checksum, 32-bit | meaningful after frame; reset clears accumulator |
| `0x0C` | `WR_COUNT` | engine memory writes, 32-bit | expected24576 per frame; restarted on accepted START |
| `0x10` | `FRAME_CYCLES` | `[15:0]` engine frame cycles; upper0 | measured completed frame; continuous shell full-rate2051, frozen six-gate TB2052 |
| `0x14` | `CYCLES` | `[15:0]` compute cycles; upper0 | accepted C_IO2 value1239 |
| `0x18` | `STAGE_O` | `[2:0]` final stage; upper0 | final accepted value5 |
| `0x1C` | `FLAGS` | `[0]` underflow, `[1]` overflow, `[2]` frame_error; other0 | sticky shell shadow, **clear-on-read**; see semantics below |
| `0x20` | `LOAD_STALL_CYCLES` | 32-bit counter of `load_valid && !load_ready` | cleared on accepted START/reset; after DONE can still increment if external load_valid remains asserted and load_ready=0 |
| `0x24` | `UNLOAD_STALL_CYCLES` | 32-bit counter of `unload_valid && !unload_ready` | cleared on accepted START/reset; stops when unload_valid stops at frame end |

## Flags — accepted C_IO2 shell semantics

- `underflow` set when engine in LOAD sees `load_valid=0`: it stalls/does
  not advance. Data is not silently dropped; source must resume.
- `overflow` set when an unload word is pending while `unload_ready=0`; the
  engine’s unload FIFO/backpressure handles it; keep valid/ready handshake
  and do not drop output.
- `frame_error` set if `IFFT_MODE` changes while engine is not IDLE. Use one
  mode per frame; change only while idle.
- The shell takes rising edges of engine flags into a sticky shadow (it
  masks engine flags before first START via `armed`). Reading `FLAGS`
  returns the sticky bits and clears the shadow. A new rising edge in the
  same cycle wins and remains set. Engine flags clear on accepted START;
  wrapper sticky shadow otherwise survives until read/reset as implemented.
  Do not infer flags from a second read: a registered read sequence is part
  of the observed golden (first read7 then cleared0, etc.).

## Deterministic start/counter behavior

The accepted shell counter logic counts valid&&!ready regardless of BUSY.
After DONE, `load_ready=0`; a source that keeps `load_valid` high makes
`LOAD_STALL_CYCLES` grow (non-invariant live counter on the Stage A
free-running agent). For deterministic integration/KAT, deassert/limit
load_valid after the 1024th accepted beat, or read/check counters at a
pre-registered tick. Do not compare a late free-running read with an
early-snapshot RTL value. `UNLOAD_STALL_CYCLES` stops when unload_valid ends.

## Accepted recorded values (see `KNOWN_ANSWERS.md`)

- clean continuous shell stream G10: busy3292, FRAME_CYCLES0x803=2051,
  CYCLES0x4d7=1239, WR_COUNT0x6000=24576, CHK_OUTfde2fdad, STAGE5,
  FLAGS0, both stall counters0; 12/0 checks.
- G7 register/AHB:33 checks,0 errors.
- G8/G11 flags/counters: frame2 reads FLAGS7 then0; new underflow later1;
  G9 frame1 LDSTALL=0x6, ULSTALL=0x7c with gaped source; clean frame zeros.

These are reference observations, not promises for every integration source
schedule. Register map has no multi-frame overlap controls.
