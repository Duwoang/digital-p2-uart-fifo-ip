// uart_tx: 8-N-1 transmitter, LSB first. REQ-01, REQ-10 (SPEC section 5).
// States: IDLE -> START -> DATA (8 bits) -> STOP -> IDLE
module uart_tx #(
  parameter int CLKS_PER_BIT = 434
)(
  input  logic       clk,
  input  logic       rst_n,
  input  logic [7:0] tx_data,
  input  logic       tx_valid,
  output logic       tx_ready,   // byte accepted (and copied) when tx_valid && tx_ready
  output logic       txd,        // serial line, idle HIGH
  output logic       tx_busy     // 1 from START to the end of STOP
);

  typedef enum logic [1:0] {
    ST_IDLE  = 2'd0,
    ST_START = 2'd1,
    ST_DATA  = 2'd2,
    ST_STOP  = 2'd3
  } state_t;

  state_t     state;
  logic [7:0] shreg;
  logic [2:0] bit_idx;
  logic       run, tick;

  baud_gen #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_baud (
    .clk   (clk),
    .rst_n (rst_n),
    .run   (run),
    .tick  (tick)
  );

  assign run      = (state != ST_IDLE);
  assign tx_ready = (state == ST_IDLE);
  assign tx_busy  = (state != ST_IDLE);

  always_comb begin
    unique case (state)
      ST_IDLE:  txd = 1'b1;
      ST_START: txd = 1'b0;
      ST_DATA:  txd = shreg[0];
      ST_STOP:  txd = 1'b1;
      default:  txd = 1'b1;
    endcase
  end

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      state   <= ST_IDLE;
      shreg   <= 8'd0;
      bit_idx <= 3'd0;
    end else begin
      unique case (state)
        ST_IDLE: begin
          if (tx_valid) begin
            shreg   <= tx_data;
            bit_idx <= 3'd0;
            state   <= ST_START;
          end
        end
        ST_START: begin
          if (tick) state <= ST_DATA;
        end
        ST_DATA: begin
          if (tick) begin
            shreg <= {1'b0, shreg[7:1]};
            if (bit_idx == 3'd7) begin
              state <= ST_STOP;
            end else begin
              bit_idx <= bit_idx + 3'd1;
            end
          end
        end
        ST_STOP: begin
          if (tick) state <= ST_IDLE;
        end
        default: state <= ST_IDLE;
      endcase
    end
  end

endmodule
