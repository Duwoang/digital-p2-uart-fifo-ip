// tb_uart_rx: T03 (good frames), T04 (false start), T06 (bad stop bit), T15 (reset released while the line is LOW).
// rx_sync is included so that the reset / re-arm behavior is tested as it is used in the top.
`timescale 1ns/1ps
`include "check.svh"
module tb_uart_rx;
  localparam int  CLKS_PER_BIT = 434;
  localparam real BIT_NS       = 20.0 * CLKS_PER_BIT;
  int errors = 0;

  logic       clk = 1'b0, rst_n = 1'b0;
  logic       line, rxd, rx_valid, frame_err;
  logic [7:0] rx_data;

  uart_driver drv (.line(line));
  rx_sync u_sync (.clk, .rst_n, .d_async(line), .q(rxd));
  uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) dut (.*);

  always #10 clk = ~clk;   // 50 MHz

  logic [7:0] rx_q[$];
  int         ferr_cnt = 0;

  always @(posedge clk) begin
    if (!rst_n) begin
      // keep captured counts only when explicitly cleared by test
    end else begin
      if (rx_valid)  rx_q.push_back(rx_data);
      if (frame_err) ferr_cnt++;
    end
  end

  initial begin
    logic [7:0] vecs[5] = '{8'hA5, 8'h00, 8'hFF, 8'h5A, 8'h3C};
    repeat (3) @(negedge clk);
    rst_n = 1'b1;
    // Wait for rx_sync + WAIT_IDLE (2 consecutive HIGH samples)
    #1000;

    // T03: good back-to-back frames
    for (int i = 0; i < 5; i++) drv.send(vecs[i], BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T03_rx_count", 5, rx_q.size())
    `CHECK("T03_ferr_zero", 0, ferr_cnt)
    for (int i = 0; i < 5; i++) begin
      logic [7:0] got = (rx_q.size() > i) ? rx_q[i] : 8'hXX;
      `CHECK($sformatf("T03_byte%0d_%02h", i, vecs[i]), vecs[i], got)
    end

    // T04: false start (LOW pulse = 1/4 bit), then a valid byte to prove RX stays alive
    rx_q.delete(); ferr_cnt = 0;
    drv.glitch(BIT_NS / 4.0);
    #(BIT_NS);
    `CHECK("T04_no_ghost_byte", 0, rx_q.size())
    `CHECK("T04_no_ferr",       0, ferr_cnt)
    drv.send(8'hC7, BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T04_alive_count", 1, rx_q.size())
    `CHECK("T04_alive_byte",  8'hC7, (rx_q.size() != 0) ? rx_q[0] : 8'hXX)

    // T06: bad stop bit (LOW) -> drop byte, 1 frame_err pulse
    rx_q.delete(); ferr_cnt = 0;
    drv.send(8'h42, BIT_NS, 1'b1);
    #(BIT_NS);
    `CHECK("T06_dropped",   0, rx_q.size())
    `CHECK("T06_ferr_one",  1, ferr_cnt)

    // T15: reset mid-frame while sending 0x00; release reset while line is still LOW
    rx_q.delete(); ferr_cnt = 0;
    fork
      begin
        drv.send(8'h00, BIT_NS, 1'b0);
      end
      begin
        #(BIT_NS * 2.0);
        @(negedge clk); rst_n = 1'b0;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;   // line is STILL LOW (data bits of 0x00)
      end
    join
    #(BIT_NS * 2.0);
    `CHECK("T15_no_ghost_byte", 0, rx_q.size())
    `CHECK("T15_no_ferr",       0, ferr_cnt)
    // Line has been HIGH for >1 us now; send next good frame
    drv.send(8'hA5, BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T15_next_count", 1, rx_q.size())
    `CHECK("T15_next_byte",  8'hA5, (rx_q.size() != 0) ? rx_q[0] : 8'hXX)

    // T15b: line LOW at reset release, HIGH for one sample only, then LOW again.
    // One HIGH sample must not re-arm the receiver (REQ-10 asks for two), so no frame may start.
    rx_q.delete(); ferr_cnt = 0;
    fork
      begin
        drv.glitch(BIT_NS);          // LOW, reset is released inside this pulse
        #20.0;                       // HIGH for exactly one clock period
        drv.glitch(BIT_NS * 12.0);   // LOW long enough to look like start + data + bad stop
      end
      begin
        #(BIT_NS / 4.0);
        @(negedge clk); rst_n = 1'b0;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
      end
    join
    #(BIT_NS);
    `CHECK("T15b_not_armed_no_byte", 0, rx_q.size())
    `CHECK("T15b_not_armed_no_ferr", 0, ferr_cnt)
    drv.send(8'h96, BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T15b_next_byte", 8'h96, (rx_q.size() != 0) ? rx_q[0] : 8'hXX)

    `TB_DONE
  end

  initial begin #50ms; $fatal(1, "FAIL timeout"); end
endmodule
