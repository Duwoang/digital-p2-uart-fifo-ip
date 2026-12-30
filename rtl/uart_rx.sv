// uart_rx: 8-N-1 receiver with mid-bit sampling. REQ-02, REQ-03, REQ-10 (SPEC section 6).
// States: WAIT_IDLE -> IDLE -> START -> DATA (8 bits) -> STOP -> IDLE, or WAIT_IDLE after an error
module uart_rx #(
  parameter int CLKS_PER_BIT = 434
)(
  input  logic       clk,
  input  logic       rst_n,
  input  logic       rxd,         // already synchronized by rx_sync
  output logic [7:0] rx_data,     // meaningful when rx_valid = 1
  output logic       rx_valid,    // one-cycle pulse per good frame
  output logic       frame_err    // one-cycle pulse when the stop bit is LOW (byte dropped)
);

  localparam int CNT_W = (CLKS_PER_BIT > 1) ? $clog2(CLKS_PER_BIT) : 1;
  localparam logic [CNT_W-1:0] HALF_CNT = CNT_W'((CLKS_PER_BIT / 2) - 1);
  localparam logic [CNT_W-1:0] FULL_CNT = CNT_W'(CLKS_PER_BIT - 1);

  typedef enum logic [2:0] {
    ST_WAIT_IDLE = 3'd0,
    ST_IDLE      = 3'd1,
    ST_START     = 3'd2,
    ST_DATA      = 3'd3,
    ST_STOP      = 3'd4
  } state_t;

  state_t           state;
  logic [CNT_W-1:0] cnt;
  logic [2:0]       bit_idx;
  logic [7:0]       shreg;
  logic             seen_hi;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state     <= ST_WAIT_IDLE;
      cnt       <= '0;
      bit_idx   <= 3'd0;
      shreg     <= 8'd0;
      seen_hi   <= 1'b0;
      rx_data   <= 8'd0;
      rx_valid  <= 1'b0;
      frame_err <= 1'b0;
    end else begin
      rx_valid  <= 1'b0;
      frame_err <= 1'b0;

      unique case (state)
        ST_WAIT_IDLE: begin
          cnt     <= '0;
          bit_idx <= 3'd0;
          if (rxd) begin
            if (seen_hi) begin
              seen_hi <= 1'b0;
              state   <= ST_IDLE;
            end else begin
              seen_hi <= 1'b1;
            end
          end else begin
            seen_hi <= 1'b0;
          end
        end

        ST_IDLE: begin
          cnt     <= '0;
          bit_idx <= 3'd0;
          if (!rxd) begin
            state <= ST_START;
          end
        end

        ST_START: begin
          if (cnt == HALF_CNT) begin
            cnt <= '0;
            if (!rxd) begin
              state <= ST_DATA;
            end else begin
              seen_hi <= 1'b0;
              state   <= ST_WAIT_IDLE;
            end
          end else begin
            cnt <= cnt + {{(CNT_W-1){1'b0}}, 1'b1};
          end
        end

        ST_DATA: begin
          if (cnt == FULL_CNT) begin
            cnt   <= '0;
            shreg <= {rxd, shreg[7:1]};
            if (bit_idx == 3'd7) begin
              state <= ST_STOP;
            end else begin
              bit_idx <= bit_idx + 3'd1;
            end
          end else begin
            cnt <= cnt + {{(CNT_W-1){1'b0}}, 1'b1};
          end
        end

        ST_STOP: begin
          if (cnt == FULL_CNT) begin
            cnt <= '0;
            if (rxd) begin
              rx_data  <= shreg;
              rx_valid <= 1'b1;
              state    <= ST_IDLE;
            end else begin
              frame_err <= 1'b1;
              seen_hi   <= 1'b0;
              state     <= ST_WAIT_IDLE;
            end
          end else begin
            cnt <= cnt + {{(CNT_W-1){1'b0}}, 1'b1};
          end
        end

        default: begin
          state   <= ST_WAIT_IDLE;
          seen_hi <= 1'b0;
        end
      endcase
    end
  end

endmodule
