// uart_fifo_top_sva: interface-level assertions and cover points for the top, attached with `bind`.
module uart_fifo_top_sva (
  input logic       clk, rst_n,
  input logic [7:0] s_tx_data, m_rx_data,
  input logic       s_tx_valid, s_tx_ready, m_rx_valid, m_rx_ready,
  input logic       clear_errors, rx_frame_err, rx_overrun
);
  // DUT obligations (a failure is an RTL bug)
  a_rx_stable: assert property (@(posedge clk) disable iff (!rst_n)
      (m_rx_valid && !m_rx_ready) |=> (m_rx_valid && $stable(m_rx_data)))
    else $fatal(1, "FAIL a_rx_stable m_rx_valid=%0b m_rx_data=%0h", m_rx_valid, m_rx_data);

  a_frame_err_sticky: assert property (@(posedge clk) disable iff (!rst_n)
      (!clear_errors && rx_frame_err) |=> rx_frame_err)
    else $fatal(1, "FAIL a_frame_err_sticky");

  a_overrun_sticky: assert property (@(posedge clk) disable iff (!rst_n)
      (!clear_errors && rx_overrun) |=> rx_overrun)
    else $fatal(1, "FAIL a_overrun_sticky");

  // Environment obligation (a failure is a testbench bug, not an RTL bug)
  a_env_tx_stable: assert property (@(posedge clk) disable iff (!rst_n)
      (s_tx_valid && !s_tx_ready) |=> (s_tx_valid && $stable(s_tx_data)))
    else $fatal(1, "FAIL a_env_tx_stable s_tx_valid=%0b s_tx_data=%0h", s_tx_valid, s_tx_data);

  c_tx_backpressure:     cover property (@(posedge clk) disable iff (!rst_n) s_tx_valid && !s_tx_ready);
  c_rx_stalled:          cover property (@(posedge clk) disable iff (!rst_n) m_rx_valid && !m_rx_ready);
  c_overrun:             cover property (@(posedge clk) disable iff (!rst_n) rx_overrun);
  c_frame_err:           cover property (@(posedge clk) disable iff (!rst_n) rx_frame_err);
  // clear_errors was 1 in the cycle in which the flag went from 0 to 1: SET and CLEAR really coincided (REQ-12)
  c_clear_with_frame_err: cover property (@(posedge clk) disable iff (!rst_n)
      $past(clear_errors) && !$past(rx_frame_err) && rx_frame_err);
  c_clear_with_overrun:   cover property (@(posedge clk) disable iff (!rst_n)
      $past(clear_errors) && !$past(rx_overrun) && rx_overrun);
endmodule

bind uart_fifo_top uart_fifo_top_sva u_sva (.*);
