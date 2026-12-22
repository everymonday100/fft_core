# C_IO2 fft_shell -- R2/R3 SIMULATION FILE INVENTORY (paths relative to package root)
# NOT one concurrent compile: five frozen engine TBs define the same module tb_fft_prod.
# R3 runner compiles RTL from rtl/filelist.f + EXACTLY ONE TB below per invocation.
# R3 REQUIRED MODEL (not present in R2 payload): sim/models/promx9_behavioral.v
# R3 adds runnable per-gate runner and negative-control target; nothing here is a PASS claim.
# --- frozen engine-gate testbenches (one TB file serves each listed gate) ---
sim/tb/tb_marker.v       # G1 marker
sim/tb/tb_loadkat.v      # G2 load KAT
sim/tb/tb_io2.v          # G3 FFT and G4 IFFT (mode arguments)
sim/tb/tb_roundtrip.v    # G5 roundtrip
sim/tb/tb_stress.v       # G6 stress
# --- shell testbenches ---
sim/tb/tb_shell_reg.v    # G7 register map / AHB-Lite
sim/tb/tb_shell_stream.v # G10 full-rate width stream
sim/tb/tb_shell_stress.v # G8/G9/G11 flags, counters, backpressure
# --- test vector and golden data (46 files; runner copies chosen pair to bare names) ---
sim/golden/gold_ifft_ifft_both_min_negative.hex
sim/golden/gold_ifft_ifft_chirp.hex
sim/golden/gold_ifft_ifft_dc.hex
sim/golden/gold_ifft_ifft_impulse_freq.hex
sim/golden/gold_ifft_ifft_min_negative_imag.hex
sim/golden/gold_ifft_ifft_min_negative_real.hex
sim/golden/gold_ifft_ifft_mixed_extreme.hex
sim/golden/gold_ifft_ifft_nyquist.hex
sim/golden/gold_ifft_ifft_random_full.hex
sim/golden/gold_ifft_ifft_zero.hex
sim/golden/gold_roundtrip_chirp.hex
sim/golden/gold_roundtrip_ifft_min_negative_imag.hex
sim/golden/gold_roundtrip_impulse.hex
sim/golden/gold_roundtrip_min_negative.hex
sim/golden/gold_roundtrip_mixed_extreme.hex
sim/golden/gold_roundtrip_random_full.hex
sim/golden/par_seed_gold_chirp.hex
sim/golden/par_seed_gold_dc.hex
sim/golden/par_seed_gold_impulse.hex
sim/golden/par_seed_gold_min_negative.hex
sim/golden/par_seed_gold_mixed_extreme.hex
sim/golden/par_seed_gold_nyquist.hex
sim/golden/par_seed_gold_random_full.hex
sim/golden/par_seed_gold_twiddle_neg.hex
sim/golden/par_seed_gold_twiddle_pos.hex
sim/golden/par_seed_gold_zero.hex
sim/golden/par_seed_vec_chirp.hex
sim/golden/par_seed_vec_dc.hex
sim/golden/par_seed_vec_ifft_both_min_negative.hex
sim/golden/par_seed_vec_ifft_chirp.hex
sim/golden/par_seed_vec_ifft_dc.hex
sim/golden/par_seed_vec_ifft_impulse_freq.hex
sim/golden/par_seed_vec_ifft_min_negative_imag.hex
sim/golden/par_seed_vec_ifft_min_negative_real.hex
sim/golden/par_seed_vec_ifft_mixed_extreme.hex
sim/golden/par_seed_vec_ifft_nyquist.hex
sim/golden/par_seed_vec_ifft_random_full.hex
sim/golden/par_seed_vec_ifft_zero.hex
sim/golden/par_seed_vec_impulse.hex
sim/golden/par_seed_vec_min_negative.hex
sim/golden/par_seed_vec_mixed_extreme.hex
sim/golden/par_seed_vec_nyquist.hex
sim/golden/par_seed_vec_random_full.hex
sim/golden/par_seed_vec_twiddle_neg.hex
sim/golden/par_seed_vec_twiddle_pos.hex
sim/golden/par_seed_vec_zero.hex
