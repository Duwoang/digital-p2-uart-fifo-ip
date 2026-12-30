// tb_sync_fifo: T07-T11 (FIFO unit test).
//   Directed: T07 empty pop, T08 full push, T09 full + push + pop, T10 empty + push + pop, reset
//   Random  : T11, at least 1000 accepted transfers, compared with a SystemVerilog queue (the reference model)
`timescale 1ns/1ps
`include "check.svh"
module tb_sync_fifo;
  localparam int WIDTH = 8, DEPTH = 16;
  int errors = 0;

  logic                   clk = 1'b0, rst_n = 1'b0;
  logic                   push_req = 1'b0, pop_req = 1'b0, push_ready, pop_valid;
  logic [WIDTH-1:0]       push_data = '0, pop_data;
  logic [$clog2(DEPTH):0] count;

  sync_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (.*);

  always #10 clk = ~clk;   // 50 MHz

  logic [WIDTH-1:0] model[$];
  bit               sb_en = 1'b0;
  int               accepted_pushes = 0, accepted_pops = 0;

  // Scoreboard: compare at posedge before DUT updates on the same edge.
  always @(posedge clk) begin
    if (!rst_n) begin
      model.delete();
    end else if (sb_en) begin
      logic do_pop, do_push;
      logic [WIDTH-1:0] exp_d;
      if (int'(count) !== model.size()) begin
        $display("FAIL sb_count exp=%0d got=%0d @%0t", model.size(), count, $time);
        errors++;
      end
      if (pop_valid !== (model.size() != 0)) begin
        $display("FAIL sb_pop_valid exp=%0b got=%0b @%0t", (model.size() != 0), pop_valid, $time);
        errors++;
      end
      do_pop  = pop_req && (model.size() != 0);
      do_push = push_req && ((model.size() < DEPTH) || do_pop);
      if (do_pop) begin
        exp_d = model.pop_front();
        if (pop_data !== exp_d) begin
          $display("FAIL sb_pop_data exp=%0h got=%0h @%0t", exp_d, pop_data, $time);
          errors++;
        end
        accepted_pops++;
      end
      if (do_push) begin
        model.push_back(push_data);
        accepted_pushes++;
      end
    end
  end

  task automatic step(input logic pr, input logic [WIDTH-1:0] pd, input logic po);
    @(negedge clk);
    push_req  = pr;
    push_data = pd;
    pop_req   = po;
    @(posedge clk);
    #1;
  endtask

  initial begin
`ifdef WAVE
    $dumpfile("wave.vcd"); $dumpvars(0, tb_sync_fifo);
`endif
    repeat (3) @(negedge clk);
    rst_n = 1'b1;
    sb_en = 1'b1;

    // T07: pop while empty
    step(1'b0, 8'h00, 1'b1);
    `CHECK("T07_empty_pop_count", 5'd0, count)
    `CHECK("T07_empty_pop_valid", 1'b0, pop_valid)

    // T10: empty + push + pop (only push accepted, no bypass)
    step(1'b1, 8'hA5, 1'b1);
    `CHECK("T10_empty_pp_count", 5'd1, count)
    `CHECK("T10_empty_pp_valid", 1'b1, pop_valid)
    `CHECK("T10_empty_pp_head",  8'hA5, pop_data)

    // Fill remaining DEPTH-1 slots
    for (int i = 1; i < DEPTH; i++) begin
      step(1'b1, 8'('h10 + i), 1'b0);
    end
    `CHECK("FILL_count", 5'd16, count)

    // T08: push while full (rejected, head intact)
    step(1'b1, 8'hEE, 1'b0);
    `CHECK("T08_full_push_count", 5'd16, count)
    `CHECK("T08_full_push_head",  8'hA5, pop_data)

    // T09: full + push + pop (both accepted, count stays 16)
    step(1'b1, 8'hC3, 1'b1);
    `CHECK("T09_full_pp_count", 5'd16, count)
    `CHECK("T09_full_pp_head",  8'h11, pop_data)

    // Drain all 16 entries across wrap
    for (int i = 0; i < DEPTH; i++) begin
      step(1'b0, 8'h00, 1'b1);
    end
    `CHECK("DRAIN_count", 5'd0, count)

    // T11: bursty random test (>= 1000 accepted transfers)
    accepted_pushes = 0;
    accepted_pops   = 0;
    for (int phase = 0; phase < 16; phase++) begin
      int push_pct = (phase % 2 == 0) ? 85 : 25;
      int pop_pct  = (phase % 2 == 0) ? 25 : 85;
      for (int k = 0; k < 250; k++) begin
        logic pr, po;
        logic [7:0] pd;
        pr = ($urandom_range(0, 99) < push_pct);
        po = ($urandom_range(0, 99) < pop_pct);
        pd = 8'($urandom);
        step(pr, pd, po);
      end
    end
    // Ensure we also drain cleanly at end
    while (count != 0) step(1'b0, 8'h00, 1'b1);
    `CHECK("T11_min_transfers", 1'b1, (accepted_pushes >= 1000) && (accepted_pops >= 1000))
    `CHECK("T11_push_eq_pop", accepted_pushes, accepted_pops)
    $display("INFO T11 accepted_pushes=%0d accepted_pops=%0d", accepted_pushes, accepted_pops);

    // Sync reset check from non-empty state
    step(1'b1, 8'h55, 1'b0);
    step(1'b1, 8'h66, 1'b0);
    @(negedge clk);
    push_req = 1'b0; pop_req = 1'b0; rst_n = 1'b0;
    @(posedge clk); #1;
    `CHECK("RST_count_zero", 5'd0, count)
    `CHECK("RST_valid_zero", 1'b0, pop_valid)

    `TB_DONE
  end

  initial begin #5ms; $fatal(1, "FAIL timeout"); end
endmodule
