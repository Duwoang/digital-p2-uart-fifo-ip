// tb_uart_fifo_top: end-to-end test of the IP.
//   Directed: T12-T14 (handshake, backpressure, reset), T15 (reset in mid-frame), T16-T18 (overrun, pop in the
//             same cycle, clear vs set)
//   Random  : T20, 256 bytes in each direction at the same time, random valid / ready stalls, seed from make SEED=
//   Checker : T21, a missing byte must be reported (the scoreboard queues must be empty at the end)
`timescale 1ns/1ps
`include "check.svh"
module tb_uart_fifo_top;
  // A faster baud rate keeps the random test short; the default 115200 is covered by the unit tests.
  localparam int  CLK_HZ = 50_000_000, BAUD = 3_125_000;   // 16 clocks per bit
  localparam real BIT_NS = 1.0e9 / BAUD;
  int errors = 0;

  logic       clk = 1'b0, rst_n = 1'b0;
  logic       uart_rx, uart_tx;
  logic [7:0] s_tx_data = '0, m_rx_data;
  logic       s_tx_valid = 1'b0, s_tx_ready, m_rx_valid, m_rx_ready = 1'b0;
  logic       clear_errors = 1'b0, rx_frame_err, rx_overrun, tx_busy;
  logic [4:0] tx_count, rx_count;

  uart_fifo_top #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) dut (.*);
  uart_driver                     drv (.line(uart_rx));
  uart_monitor #(.BIT_NS(BIT_NS)) mon (.line(uart_tx));

  always #10 clk = ~clk;   // 50 MHz

  logic [7:0] exp_tx[$], exp_rx[$];

  task automatic reset_dut();
    @(negedge clk);
    rst_n        = 1'b0;
    s_tx_valid   = 1'b0;
    s_tx_data    = '0;
    m_rx_ready   = 1'b0;
    clear_errors = 1'b0;
    repeat (4) @(negedge clk);
    rst_n = 1'b1;
    // Wait >= 4 cycles for rx_sync + WAIT_IDLE
    repeat (6) @(negedge clk);
    exp_tx.delete();
    exp_rx.delete();
    mon.rx_q.delete();
    mon.stop_errors = 0;
  endtask

  task automatic push_tx_byte(input logic [7:0] b);
    @(negedge clk);
    s_tx_data  = b;
    s_tx_valid = 1'b1;
    @(posedge clk);
    while (!s_tx_ready) begin
      @(posedge clk);
    end
    @(negedge clk);
    s_tx_valid = 1'b0;
  endtask

  task automatic pop_all_rx(output logic [7:0] out_q[$]);
    out_q.delete();
    @(negedge clk);
    m_rx_ready = 1'b1;
    while (m_rx_valid) begin
      out_q.push_back(m_rx_data);
      @(posedge clk);
      @(negedge clk);
    end
    m_rx_ready = 1'b0;
  endtask

  initial begin
    logic [7:0] drained[$];
    logic [7:0] got;
    int tx_sent, rx_sent, rx_got;

`ifdef WAVE
    $dumpfile("wave.vcd"); $dumpvars(0, tb_uart_fifo_top);
`endif
    reset_dut();

    // T14: reset while idle
    `CHECK("T14_tx_count_0",   5'd0, tx_count)
    `CHECK("T14_rx_count_0",   5'd0, rx_count)
    `CHECK("T14_tx_high",      1'b1, uart_tx)
    `CHECK("T14_ferr_0",       1'b0, rx_frame_err)
    `CHECK("T14_overrun_0",    1'b0, rx_overrun)
    `CHECK("T14_rx_valid_0",   1'b0, m_rx_valid)

    // T12: fill TX FIFO (16 bytes) + 1 busy in uart_tx -> backpressure s_tx_ready = 0
    for (int i = 0; i < 17; i++) push_tx_byte(8'('h40 + i));
    // Push 18th byte while s_tx_ready == 0; must hold valid & data stable until accepted
    @(negedge clk);
    s_tx_data  = 8'hFE;
    s_tx_valid = 1'b1;
    repeat (5) begin
      @(posedge clk);
    end
    `CHECK("T12_backpressure_seen", 1'b0, s_tx_ready)
    while (!s_tx_ready) @(posedge clk);
    @(negedge clk);
    s_tx_valid = 1'b0;
    // Wait until all 18 bytes finish transmitting
    while (mon.rx_q.size() < 18) @(posedge clk);
    `CHECK("T12_stop_errors", 0, mon.stop_errors)
    `CHECK("T12_tx_count_18", 18, mon.rx_q.size())
    for (int i = 0; i < 17; i++) begin
      `CHECK($sformatf("T12_byte%0d", i), 8'('h40 + i), mon.rx_q[i])
    end
    `CHECK("T12_byte17_FE", 8'hFE, mon.rx_q[17])

    // T13: RX stalled with m_rx_ready = 0 (data & valid stay stable — also checked by SVA)
    drv.send(8'h33, BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T13_valid_hi", 1'b1, m_rx_valid)
    `CHECK("T13_data_33",  8'h33, m_rx_data)
    repeat (10) @(posedge clk);
    `CHECK("T13_still_valid", 1'b1, m_rx_valid)
    `CHECK("T13_still_33",    8'h33, m_rx_data)

    // T16: fill RX FIFO to 16 (already has 1 byte), then send 17th byte -> dropped, rx_overrun = 1
    for (int i = 1; i < 16; i++) drv.send(8'('h80 + i), BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T16_full_16", 5'd16, rx_count)
    `CHECK("T16_no_overrun_yet", 1'b0, rx_overrun)
    drv.send(8'hDD, BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T16_overrun_set", 1'b1, rx_overrun)
    `CHECK("T16_still_16",    5'd16, rx_count)
    pop_all_rx(drained);
    `CHECK("T16_drained_16", 16, drained.size())
    `CHECK("T16_first_33",   8'h33, drained[0])
    `CHECK("T16_last_8F",    8'h8F, drained[15])

    // T18: clear_errors clears flags; frame_err sets sticky flag; SET wins over CLEAR
    @(negedge clk); clear_errors = 1'b1;
    @(posedge clk); @(negedge clk); clear_errors = 1'b0;
    @(posedge clk);
    `CHECK("T18_cleared_overrun", 1'b0, rx_overrun)
    // Generate frame_err while asserting clear_errors during stop-bit arrival; confirm flag stays 1
    // right on the arrival cycle (SET wins over CLEAR), then confirm a subsequent clear wipes it.
    begin
      bit saw_set_during_clear;
      saw_set_during_clear = 1'b0;
      fork
        begin drv.send(8'h55, BIT_NS, 1'b1); end
        begin
          #(BIT_NS * 9.0);
          @(negedge clk); clear_errors = 1'b1;
          for (int c = 0; c < 32; c++) begin
            @(posedge clk);
            if (rx_frame_err) saw_set_during_clear = 1'b1;
          end
          @(negedge clk); clear_errors = 1'b0;
        end
      join
      `CHECK("T18_set_wins_over_clear", 1'b1, saw_set_during_clear)
    end
    // Same rule for rx_overrun: fill the RX FIFO, then hold clear_errors while the 17th byte arrives
    begin
      bit saw_set_during_clear;
      saw_set_during_clear = 1'b0;
      for (int i = 0; i < 16; i++) drv.send(8'('hA0 + i), BIT_NS, 1'b0);
      fork
        begin drv.send(8'hEE, BIT_NS, 1'b0); end
        begin
          #(BIT_NS * 9.0);
          @(negedge clk); clear_errors = 1'b1;
          for (int c = 0; c < 32; c++) begin
            @(posedge clk);
            if (rx_overrun) saw_set_during_clear = 1'b1;
          end
          @(negedge clk); clear_errors = 1'b0;
        end
      join
      `CHECK("T18_overrun_set_wins", 1'b1, saw_set_during_clear)
      pop_all_rx(drained);
      `CHECK("T18_fifo_intact", 16, drained.size())
    end
    // Now generate a clean frame_err so we can verify standalone clear_errors resets it to 0
    drv.send(8'h55, BIT_NS, 1'b1);
    #(BIT_NS * 2.0);
    `CHECK("T18_ferr_sticky", 1'b1, rx_frame_err)
    @(negedge clk); clear_errors = 1'b1;
    @(posedge clk); @(negedge clk); clear_errors = 1'b0;
    @(posedge clk);
    `CHECK("T18_cleared_ferr", 1'b0, rx_frame_err)

    // T17: RX FIFO full, assert m_rx_ready=1 for EXACTLY 1 cycle on the byte arrival cycle
    // Sweep offset across arrival window (white-box-free: retry with 1-cycle pulse offset until popped on arrival).
    begin
      bit t17_hit;
      t17_hit = 1'b0;
      for (int off = 0; off < 14 && !t17_hit; off++) begin
        bit saw_15;
        reset_dut();
        for (int i = 0; i < 16; i++) drv.send(8'('h10 + i), BIT_NS, 1'b0);
        #(BIT_NS);
        `CHECK("T17_full_16", 5'd16, rx_count)
        saw_15 = 1'b0;
        fork
          begin
            int c;
            for (c = 0; c < 150 + off; c++) @(posedge clk);
            @(negedge clk); m_rx_ready = 1'b1;
            @(posedge clk);
            @(negedge clk); m_rx_ready = 1'b0;
            // Must stay 16 (never dip to 15!) AND must not overrun -> true simultaneous push+pop
            repeat (20) begin
              @(posedge clk);
              if (rx_count < 5'd16) saw_15 = 1'b1;
            end
            if (rx_count == 5'd16 && !saw_15 && !rx_overrun) t17_hit = 1'b1;
          end
          begin drv.send(8'h77, BIT_NS, 1'b0); end
        join
        #(BIT_NS);
      end
      `CHECK("T17_same_cycle_pop_no_overrun", 1'b1, t17_hit)
      `CHECK("T17_no_overrun", 1'b0, rx_overrun)
    end

    // T15: reset in mid-frame with line LOW at release -> no ghost byte, next frame OK
    reset_dut();
    fork
      begin drv.send(8'h00, BIT_NS, 1'b0); end
      begin
        #(BIT_NS * 2.0);
        @(negedge clk); rst_n = 1'b0;
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
      end
    join
    #(BIT_NS * 2.0);
    `CHECK("T15_no_ghost", 5'd0, rx_count)
    `CHECK("T15_no_ferr",  1'b0, rx_frame_err)
    drv.send(8'hA5, BIT_NS, 1'b0);
    #(BIT_NS);
    `CHECK("T15_valid", 1'b1, m_rx_valid)
    `CHECK("T15_data",  8'hA5, m_rx_data)

    // T20: 256 random bytes in both directions simultaneously with random stalls
    reset_dut();
    tx_sent = 0; rx_sent = 0; rx_got = 0;
    fork
      // Process 1: TX producer (random valid stalls)
      begin
        logic holding;
        logic [7:0] hold_b;
        holding = 1'b0;
        hold_b  = 8'd0;
        while (tx_sent < 256) begin
          @(negedge clk);
          if (!holding) begin
            if ($urandom_range(0, 99) < 70) begin
              hold_b     = 8'($urandom);
              s_tx_data  = hold_b;
              s_tx_valid = 1'b1;
              holding    = 1'b1;
            end else begin
              s_tx_valid = 1'b0;
            end
          end
          @(posedge clk);
          if (holding && s_tx_ready) begin
            exp_tx.push_back(hold_b);
            tx_sent++;
            holding = 1'b0;
          end
        end
        @(negedge clk); s_tx_valid = 1'b0;
      end

      // Process 2: RX external sender (256 random bytes with random inter-frame gaps)
      begin
        while (rx_sent < 256) begin
          logic [7:0] b;
          int gap;
          b = 8'($urandom);
          exp_rx.push_back(b);
          drv.send(b, BIT_NS, 1'b0);
          rx_sent++;
          gap = $urandom_range(0, 2);
          if (gap > 0) #(BIT_NS * gap);
        end
      end

      // Process 3: RX consumer (random ready stalls, average faster than RX byte rate to avoid overrun)
      begin
        while (rx_got < 256) begin
          @(negedge clk);
          m_rx_ready = ($urandom_range(0, 99) < 75);
          @(posedge clk);
          if (m_rx_valid && m_rx_ready) begin
            logic [7:0] exp_b;
            if (exp_rx.size() == 0) begin
              $display("FAIL T20_rx_unexpected got=%02h @%0t", m_rx_data, $time);
              errors++;
            end else begin
              exp_b = exp_rx.pop_front();
              if (m_rx_data !== exp_b) begin
                $display("FAIL T20_rx_mismatch idx=%0d exp=%02h got=%02h @%0t", rx_got, exp_b, m_rx_data, $time);
                errors++;
              end
            end
            rx_got++;
          end
        end
        @(negedge clk); m_rx_ready = 1'b0;
      end
    join

    // Wait for TX monitor to finish receiving all 256 bytes
    while (mon.rx_q.size() < 256) @(posedge clk);
    #(BIT_NS);
    `CHECK("T20_tx_stop_errors", 0, mon.stop_errors)
    `CHECK("T20_no_overrun",     1'b0, rx_overrun)
    `CHECK("T20_no_ferr",        1'b0, rx_frame_err)
    `CHECK("T20_tx_count",       256, mon.rx_q.size())
    while (exp_tx.size() > 0 && mon.rx_q.size() > 0) begin
      logic [7:0] e = exp_tx.pop_front();
      got = mon.rx_q.pop_front();
      if (got !== e) begin
        $display("FAIL T20_tx_mismatch exp=%02h got=%02h @%0t", e, got, $time);
        errors++;
      end
    end
    // T21: scoreboards must be completely drained (no dropped bytes)
    `CHECK("T21_tx_sb_empty", 0, exp_tx.size())
    `CHECK("T21_rx_sb_empty", 0, exp_rx.size())
    `CHECK("T21_mon_q_empty", 0, mon.rx_q.size())

    `TB_DONE
  end

  initial begin #20ms; $fatal(1, "FAIL timeout"); end
endmodule
