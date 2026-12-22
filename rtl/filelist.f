# OAC-M2 C_IO2 fft_shell RTL IP -- compile sources (paths relative to package root).
# Use with Icarus: iverilog -g2012 -s fft_shell -o build/fft_shell.vvp -c rtl/filelist.f
# Exactly ONE fft_engine_benes is present: rtl/fft_engine_c_io2_shell.v
# Its filename differs from its module name. Do not substitute old C_IO2 or carrier copies.
# Runtime $readmemh data is in rtl/hex/ and must be the vvp working directory (or copied there).
# This synthesis filelist contains project RTL only; simulation adds its model via sim targets.
rtl/fft_shell.v
rtl/fft_engine_c_io2_shell.v
rtl/fft_buf_benes_4lane.v
rtl/fft_bank_mem.v
rtl/fft_rom_sp.v
rtl/fft_twiddle_pre.v
rtl/benes/benes_switch_2x2.sv
rtl/benes/benes_stage_32.sv
rtl/benes/benes_network_32.sv
rtl/m2_ctrl_rom48.v
rtl/rom/rom_w0.v
rtl/rom/rom_r0.v
rtl/rom/rom_w1.v
rtl/rom/rom_r1.v
