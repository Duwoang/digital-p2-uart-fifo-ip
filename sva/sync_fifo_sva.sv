// sync_fifo_sva: assertions and cover points for sync_fifo, attached with `bind` (the RTL is not edited).
// Checked on every cycle of every testbench that contains a sync_fifo. Needs verilator --assert (set in the Makefile).
module sync_fifo_sva #(
  parameter int WIDTH = 8,
  parameter int DEPTH = 16
)(
  input logic                   clk, rst_n,
  input logic                   push_req, push_ready, pop_req, pop_valid,
  input logic [WIDTH-1:0]       push_data, pop_data,
  input logic [$clog2(DEPTH):0] count
);
  logic push_accept, pop_accept;
  assign push_accept = push_req && push_ready;
  assign pop_accept  = pop_req  && pop_valid;

  // Suppress unused warning on push_data when bound by .*
  logic _unused_ok;
  assign _unused_ok = &{1'b0, push_data};

  a_count_range: assert property (@(posedge clk) disable iff (!rst_n) int'(count) <= DEPTH)
    else $fatal(1, "FAIL a_count_range count=%0d", count);

  a_valid_eq_nonempty: assert property (@(posedge clk) disable iff (!rst_n) pop_valid == (count != '0))
    else $fatal(1, "FAIL a_valid_eq_nonempty pop_valid=%0b count=%0d", pop_valid, count);

  a_head_stable: assert property (@(posedge clk) disable iff (!rst_n)
      (pop_valid && !pop_req) |=> (pop_valid && $stable(pop_data)))
    else $fatal(1, "FAIL a_head_stable pop_valid=%0b pop_data=%0h", pop_valid, pop_data);

  a_count_next: assert property (@(posedge clk) disable iff (!rst_n)
      $past(rst_n) |-> (int'(count) == int'($past(count)) + int'($past(push_accept)) - int'($past(pop_accept))))
    else $fatal(1, "FAIL a_count_next count=%0d prev=%0d push=%0b pop=%0b",
                count, $past(count), $past(push_accept), $past(pop_accept));

  a_full_no_pop: assert property (@(posedge clk) disable iff (!rst_n)
      (int'(count) == DEPTH && !pop_req) |-> !push_ready)
    else $fatal(1, "FAIL a_full_no_pop push_ready=%0b", push_ready);

  c_full:               cover property (@(posedge clk) disable iff (!rst_n) int'(count) == DEPTH);
  c_full_push_pop:      cover property (@(posedge clk) disable iff (!rst_n) int'(count) == DEPTH && push_req && pop_req);
  c_empty_push_pop:     cover property (@(posedge clk) disable iff (!rst_n) int'(count) == 0 && push_req && pop_req);
  c_full_push_rejected: cover property (@(posedge clk) disable iff (!rst_n) int'(count) == DEPTH && push_req && !pop_req);
endmodule

bind sync_fifo sync_fifo_sva #(.WIDTH(WIDTH), .DEPTH(DEPTH)) u_sva (.*);
