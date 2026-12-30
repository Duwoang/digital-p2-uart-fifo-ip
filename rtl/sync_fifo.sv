// sync_fifo: single-clock, show-ahead FIFO. REQ-05, REQ-07, REQ-08, REQ-09, REQ-10 (SPEC section 4).
// DEPTH must be a power of two (pointers wrap naturally).
module sync_fifo #(
  parameter int WIDTH = 8,
  parameter int DEPTH = 16
)(
  input  logic                   clk,
  input  logic                   rst_n,       // synchronous, active-low
  // write side
  input  logic                   push_req,
  input  logic [WIDTH-1:0]       push_data,
  output logic                   push_ready,  // write accepted when push_req && push_ready
  // read side
  input  logic                   pop_req,
  output logic [WIDTH-1:0]       pop_data,    // oldest entry, meaningful when pop_valid = 1
  output logic                   pop_valid,   // read accepted when pop_req && pop_valid
  output logic [$clog2(DEPTH):0] count        // 0 .. DEPTH
);

  localparam int PTR_W = $clog2(DEPTH);
  localparam int CNT_W = PTR_W + 1;
  localparam logic [CNT_W-1:0] DEPTH_C = DEPTH[CNT_W-1:0];

  logic [WIDTH-1:0] mem [0:DEPTH-1];
  logic [PTR_W-1:0] wr_ptr, rd_ptr;
  logic [CNT_W-1:0] cnt;

  logic push_accept, pop_accept;

  assign pop_valid   = (cnt != '0);
  assign pop_accept  = pop_req && pop_valid;
  // Full + push + pop in the same cycle is accepted (slot rd_ptr is read & overwritten).
  assign push_ready  = (cnt != DEPTH_C) || pop_accept;
  assign push_accept = push_req && push_ready;
  assign pop_data    = mem[rd_ptr];
  assign count       = cnt;

  // Memory array (no reset to reduce fanout / area)
  always_ff @(posedge clk) begin
    if (push_accept)
      mem[wr_ptr] <= push_data;
  end

  // Pointers and occupancy count
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      wr_ptr <= '0;
      rd_ptr <= '0;
      cnt    <= '0;
    end else begin
      if (push_accept) wr_ptr <= wr_ptr + {{(PTR_W-1){1'b0}}, 1'b1};
      if (pop_accept)  rd_ptr <= rd_ptr + {{(PTR_W-1){1'b0}}, 1'b1};
      case ({push_accept, pop_accept})
        2'b10:   cnt <= cnt + {{(CNT_W-1){1'b0}}, 1'b1};
        2'b01:   cnt <= cnt - {{(CNT_W-1){1'b0}}, 1'b1};
        default: cnt <= cnt;
      endcase
    end
  end

endmodule
