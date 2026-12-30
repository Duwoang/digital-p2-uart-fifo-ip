// rx_sync: two-flip-flop synchronizer for the asynchronous uart_rx pin. REQ-02, REQ-10.
// Resets to 1'b0 so that releasing reset while uart_rx is LOW cannot present a false
// HIGH sample that fools WAIT_IDLE into arming early (SPEC section 6).
module rx_sync (
  input  logic clk,
  input  logic rst_n,
  input  logic d_async,
  output logic q
);

  logic ff1, ff2;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      ff1 <= 1'b0;
      ff2 <= 1'b0;
    end else begin
      ff1 <= d_async;
      ff2 <= ff1;
    end
  end

  assign q = ff2;

endmodule
