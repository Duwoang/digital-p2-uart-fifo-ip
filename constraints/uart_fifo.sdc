# uart_fifo.sdc: timing assumptions for uart_fifo_top (sky130_fd_sc_hd, pre-layout).
# Read by scripts/sta.tcl, which sets $period (ns) first.
create_clock -name clk -period $period [get_ports clk]

set_clock_uncertainty -setup 0.20 [get_clocks clk]
set_clock_uncertainty -hold  0.10 [get_clocks clk]

# Every non-clock input, including synchronous rst_n and uart_rx (needed so check_setup stays clean).
set in_ports [delete_from_list [all_inputs] [get_ports clk]]
set_input_delay  -max [expr {0.4 * $period}] -clock clk $in_ports
set_input_delay  -min 0.20                  -clock clk $in_ports
set_input_transition  0.10                              $in_ports

# Every output (buf_4 added by Yosys iopadmap drives the 0.02 pF external load).
set out_ports [all_outputs]
set_output_delay -max [expr {0.2 * $period}] -clock clk $out_ports
set_output_delay -min 0.00                  -clock clk $out_ports
set_load              0.02                              $out_ports

# uart_rx is an asynchronous external serial pin feeding straight into the 2-FF synchronizer (rx_sync).
# There is no fixed setup/hold phase relationship to clk; metastability is handled by rx_sync.
# Input delay above is still required so OpenSTA check_setup does not flag uart_rx as unconstrained.
set_false_path -from [get_ports uart_rx]
