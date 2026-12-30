// tb_uart_tx: T01 (bytes 55, AA, 00, FF decoded by uart_monitor), T02 (every bit lasts exactly CLKS_PER_BIT cycles).
`timescale 1ns/1ps
`include "check.svh"
module tb_uart_tx;
  localparam int CLKS_PER_BIT = 434;
  int errors = 0;

  logic       clk = 1'b0, rst_n = 1'b0;
  logic [7:0] tx_data = '0;
  logic       tx_valid = 1'b0, tx_ready, txd, tx_busy;

  uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) dut (.*);
  uart_monitor #(.BIT_NS(20.0 * CLKS_PER_BIT)) mon (.line(txd));

  always #10 clk = ~clk;   // 50 MHz

  // Measure edge-to-edge cycles during T01's 0x55 (alternating every bit!)
  int edge_cycles[$];
  int clk_cnt = 0;
  logic prev_txd = 1'b1;
  bit measure_en = 1'b0;
  int last_edge_clk = 0;

  always @(posedge clk) begin
    clk_cnt++;
    if (measure_en && (txd !== prev_txd)) begin
      if (last_edge_clk != 0) edge_cycles.push_back(clk_cnt - last_edge_clk);
      last_edge_clk = clk_cnt;
    end
    prev_txd <= txd;
  end

  task automatic send_byte(input logic [7:0] b);
    while (!tx_ready) @(negedge clk);
    @(negedge clk);
    tx_data  = b;
    tx_valid = 1'b1;
    @(posedge clk);
    @(negedge clk);
    tx_valid = 1'b0;
  endtask

  initial begin
    logic [7:0] vecs[4] = '{8'h55, 8'hAA, 8'h00, 8'hFF};
    repeat (3) @(negedge clk);
    rst_n = 1'b1;
    @(negedge clk);
    `CHECK("INIT_txd_high", 1'b1, txd)
    `CHECK("INIT_ready",    1'b1, tx_ready)

    // T02: measure bit widths on 0x55 (start=0, bits=1,0,1,0,1,0,1,0, stop=1 -> 9 exact transitions)
    edge_cycles.delete();
    last_edge_clk = 0;
    measure_en = 1'b1;
    send_byte(8'h55);
    while (tx_busy) @(posedge clk);
    @(posedge clk);
    measure_en = 1'b0;
    `CHECK("T02_edge_count", 9, edge_cycles.size())
    for (int i = 0; i < edge_cycles.size(); i++) begin
      `CHECK($sformatf("T02_bit%0d_clks", i), CLKS_PER_BIT, edge_cycles[i])
    end

    // T01: send remaining bytes back-to-back as soon as ready
    for (int i = 1; i < 4; i++) begin
      send_byte(vecs[i]);
    end
    // Measure gap between back-to-back frames (0xAA -> 0x00)
    while (tx_busy) @(posedge clk);
    repeat (20) @(posedge clk);

    `CHECK("T01_stop_errors", 0, mon.stop_errors)
    `CHECK("T01_rx_count", 4, mon.rx_q.size())
    for (int i = 0; i < 4; i++) begin
      logic [7:0] got = (mon.rx_q.size() > i) ? mon.rx_q[i] : 8'hXX;
      `CHECK($sformatf("T01_byte%0d_%02h", i, vecs[i]), vecs[i], got)
    end

    `TB_DONE
  end

  initial begin #20ms; $fatal(1, "FAIL timeout"); end
endmodule
