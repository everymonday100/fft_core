# Reference constraints — `fft_top_shell` demo hierarchy only

These files are byte-identical copies of the accepted pnr4 inputs:

- `j6i_shell.cst` — SHA-256 `69E69A1792CCC738E40B783B4A047A607F1D0B09E16FA100540949FCAD60A99A`
- `j6i.sdc` — SHA-256 `C2A961B03F1D286A6F865A69C2789CF1592718E4B1AD0A7AA8EA4A8BFC3AE31E`

**They apply only to the reference `fft_top_shell` demo hierarchy**, whose
internal build agents make it a coverage/P&R carrier rather than a
deterministic data-plane integration example. The 351 `INS_LOC` names include
`u_shell/u_eng/...` and depend on that exact hierarchy and netlist. If you
instantiate `fft_shell` directly as your top, these names do not match; the
tool can ignore or reject them. Do not treat this `.cst` as a generic IP
constraint.

## What the 45.69 MSPS figure means

```
45.69 MSPS @ 36.726 MHz = accepted pnr4 STA prediction, shell-alone reference
requires: fft_top_shell demo hierarchy + 351 INS_LOC
          Place_Option 4 / Route_Option 2 / clock_route_order 0
          Route_Maxfan 23 / Convert_SDP32_36_to_SDP16_18 = true
without INS_LOC: historical baseline 33.927 MHz -> 42.21 MSPS
```

This is not silicon-confirmed, not an A2a/A2b carrier figure, not production
timing PASS, and not a promise for a custom `fft_shell` top or a modified
netlist. For a custom integration start from `../../../examples/example.sdc` (no hard-block
placement); regenerate/adapt placement constraints for your own synthesized
netlist and check the resulting timing.

The vendor-generated `.posp` file is not included (vendor header and
generated P&R output). The project-authored `.cst` already carries the same
351 hard-block coordinate constraints used by pnr4.
