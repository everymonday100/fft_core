create_clock -name clk -period 20 -waveform {0 10} [get_ports {CLK}]
report_timing -setup -max_paths 6000
