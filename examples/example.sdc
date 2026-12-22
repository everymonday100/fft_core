# Example timing constraint for a custom top that instantiates fft_shell
# directly (port name `clk`). Default is 40 ns / 25 MHz, a safe-start hint
# from A2a on the same Sipeed Tang board via its non-shipped AE350 carrier top
# (321 BSRAM incl base31). Carrier is not board; minimal/custom top differs
# and is NOT silicon-validated or guaranteed at this period.
# Tighter periods may be possible after your own closure but are NOT verified;
# 20 ns / 50 MHz is a reference-demo aspiration, not a promise. This is a
# starting point, not a production SDC.
# Clock-only: no set_input_delay/set_output_delay; I/O timing and async rstn
# assertion/release are the integrator's system responsibility, not covered.
# No hard-block placement constraints are supplied for a custom hierarchy:
# regenerate/adapt them for your own netlist and target device.
# 45.69 MSPS belongs only to the reference fft_top_shell demo with its
# hard-block placement reference; it is not promised for a custom fft_shell top.
create_clock -name clk -period 40 -waveform {0 20} [get_ports {clk}]
