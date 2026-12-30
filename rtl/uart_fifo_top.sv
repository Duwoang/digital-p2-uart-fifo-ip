// uart_fifo_top: UART TX/RX with a 16x8 FIFO on each side. REQ-06, REQ-11, REQ-12 (SPEC sections 3 and 7).
module uart_fifo_top #(
  parameter int CLK_HZ     = 50_000_000,
  parameter int BAUD       = 115_200,
  parameter int FIFO_DEPTH = 16
)(
  input  logic                        clk,
  input  logic                        rst_n,         // synchronous, active-low
  // serial pins
  input  logic                        uart_rx,       // asynchronous input
  output logic                        uart_tx,       // idle HIGH
  // bytes to transmit
  input  logic [7:0]                  s_tx_data,
  input  logic                        s_tx_valid,
  output logic                        s_tx_ready,
  // received bytes
  output logic [7:0]                  m_rx_data,
  output logic                        m_rx_valid,
  input  logic                        m_rx_ready,
  // status
  input  logic                        clear_errors,
  output logic                        rx_frame_err,  // sticky
  output logic                        rx_overrun,    // sticky
  output logic                        tx_busy,
  output logic [$clog2(FIFO_DEPTH):0] tx_count,
  output logic [$clog2(FIFO_DEPTH):0] rx_count
);

  localparam int CLKS_PER_BIT = (CLK_HZ + BAUD/2) / BAUD;   // rounded; 434 with the defaults

  // TX path: s_tx_* -> sync_fifo -> uart_tx -> uart_tx pin
  logic [7:0] tx_fifo_data;
  logic       tx_fifo_valid, tx_fifo_ready;

  sync_fifo #(.WIDTH(8), .DEPTH(FIFO_DEPTH)) u_tx_fifo (
    .clk        (clk),
    .rst_n      (rst_n),
    .push_req   (s_tx_valid),
    .push_data  (s_tx_data),
    .push_ready (s_tx_ready),
    .pop_req    (tx_fifo_ready),
    .pop_data   (tx_fifo_data),
    .pop_valid  (tx_fifo_valid),
    .count      (tx_count)
  );

  uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
    .clk      (clk),
    .rst_n    (rst_n),
    .tx_data  (tx_fifo_data),
    .tx_valid (tx_fifo_valid),
    .tx_ready (tx_fifo_ready),
    .txd      (uart_tx),
    .tx_busy  (tx_busy)
  );

  // RX path: uart_rx pin -> rx_sync -> uart_rx -> sync_fifo -> m_rx_*
  logic       rxd_sync;
  logic [7:0] rx_byte;
  logic       rx_byte_valid, rx_ferr_pulse;
  logic       rx_fifo_ready;

  rx_sync u_rx_sync (
    .clk     (clk),
    .rst_n   (rst_n),
    .d_async (uart_rx),
    .q       (rxd_sync)
  );

  uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
    .clk       (clk),
    .rst_n     (rst_n),
    .rxd       (rxd_sync),
    .rx_data   (rx_byte),
    .rx_valid  (rx_byte_valid),
    .frame_err (rx_ferr_pulse)
  );

  sync_fifo #(.WIDTH(8), .DEPTH(FIFO_DEPTH)) u_rx_fifo (
    .clk        (clk),
    .rst_n      (rst_n),
    .push_req   (rx_byte_valid),
    .push_data  (rx_byte),
    .push_ready (rx_fifo_ready),
    .pop_req    (m_rx_ready),
    .pop_data   (m_rx_data),
    .pop_valid  (m_rx_valid),
    .count      (rx_count)
  );

  // Overrun occurs when a received byte arrives while RX FIFO cannot accept it
  // (i.e. full AND not popped on the same cycle).
  logic rx_overrun_pulse;
  assign rx_overrun_pulse = rx_byte_valid && !rx_fifo_ready;

  // Sticky error flags: SET wins over CLEAR (REQ-12)
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      rx_frame_err <= 1'b0;
      rx_overrun   <= 1'b0;
    end else begin
      if (rx_ferr_pulse)        rx_frame_err <= 1'b1;
      else if (clear_errors)    rx_frame_err <= 1'b0;

      if (rx_overrun_pulse)     rx_overrun <= 1'b1;
      else if (clear_errors)    rx_overrun <= 1'b0;
    end
  end

endmodule
