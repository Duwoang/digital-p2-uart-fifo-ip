// baud_gen: bit timer for the transmitter. REQ-01, REQ-04.
// While run = 0 the counter is held at 0. While run = 1, tick is 1 for one cycle in every CLKS_PER_BIT
// cycles, on the last cycle of each bit. It is a clock enable, not a generated clock.
module baud_gen #(
  parameter int CLKS_PER_BIT = 434
)(
  input  logic clk,
  input  logic rst_n,
  input  logic run,
  output logic tick
);

  localparam int CNT_W = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;
  localparam logic [CNT_W-1:0] MAX_CNT = CNT_W'(CLKS_PER_BIT - 1);

  logic [CNT_W-1:0] cnt;

  always_ff @(posedge clk) begin
    if (!rst_n || !run) begin
      cnt <= '0;
    end else if (cnt == MAX_CNT) begin
      cnt <= '0;
    end else begin
      cnt <= cnt + {{(CNT_W-1){1'b0}}, 1'b1};
    end
  end

  assign tick = run && (cnt == MAX_CNT);

endmodule
