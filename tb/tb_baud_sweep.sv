// tb_baud_sweep: T05, receiver tolerance to the sender's baud-rate error. Main measured result of the README.
//   For each error from -8% to +8% (0.5% steps): send back-to-back frames, print one line
//     DATA <error_percent> <frames_sent> <frames_ok>
//   CHECK only the range promised in SPEC section 8 (+-4.0%); outside it, report the numbers without failing.
//   Data includes bytes with bit 7 = 0 so a slow sender shifting bit 7 into the stop slot cannot hide the error.
`timescale 1ns/1ps
`include "check.svh"
module tb_baud_sweep;
  localparam int  CLKS_PER_BIT = 434;
  localparam real BIT_NS       = 20.0 * CLKS_PER_BIT;
  localparam int  N_FRAMES     = 64;
  int errors = 0;

  logic       clk = 1'b0, rst_n = 1'b0;
  logic       line, rxd, rx_valid, frame_err;
  logic [7:0] rx_data;

  uart_driver drv (.line(line));
  rx_sync u_sync (.clk, .rst_n, .d_async(line), .q(rxd));
  uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) dut (.*);

  always #10 clk = ~clk;   // 50 MHz

  logic [7:0] got_q[$];
  always @(posedge clk) begin
    if (rst_n && rx_valid) got_q.push_back(rx_data);
  end

  task automatic run_point(input real err_pct, input bit enforce);
    real tx_bit_ns;
    logic [7:0] exp_q[$];
    int ok;
    tx_bit_ns = BIT_NS / (1.0 + err_pct / 100.0);

    // Clean reset between points
    got_q.delete();
    exp_q.delete();
    @(negedge clk); rst_n = 1'b0;
    repeat (4) @(negedge clk);
    rst_n = 1'b1;
    // Wait >= 4 cycles for rx_sync + WAIT_IDLE
    repeat (8) @(negedge clk);

    for (int i = 0; i < N_FRAMES; i++) begin
      logic [7:0] b;
      // Ensure mix with bit 7 = 0 on half the bytes (and deterministic across runs)
      b = 8'($urandom);
      if ((i & 1) == 0) b[7] = 1'b0;
      exp_q.push_back(b);
      drv.send(b, tx_bit_ns, 1'b0);
    end
    #(BIT_NS * 2.0);

    ok = 0;
    for (int i = 0; i < N_FRAMES; i++) begin
      if (got_q.size() > i && got_q[i] === exp_q[i]) ok++;
    end
    $display("DATA %0.2f %0d %0d", err_pct, N_FRAMES, ok);
    if (enforce) begin
      `CHECK($sformatf("T05_err_%0.2f", err_pct), N_FRAMES, ok)
    end
  endtask

  initial begin
    // Coarse sweep: -8.0% .. +8.0% in 0.5% steps
    for (int k = -16; k <= 16; k++) begin
      real ep = k * 0.5;
      run_point(ep, (ep >= -4.0 && ep <= 4.0));
    end
    // Fine sweep around both theoretical edges (~ -5.26% and +5.26%)
    for (int k = -112; k <= -88; k++) run_point(k * 0.05, 1'b0);
    for (int k = 88;   k <= 112; k++) run_point(k * 0.05, 1'b0);

    `TB_DONE
  end

  initial begin #2s; $fatal(1, "FAIL timeout"); end
endmodule
