// uart_monitor: decodes a serial line like an external UART device and stores the bytes in rx_q.
// Independence rule: samples by real time (BIT_NS) from the falling edge of the start bit; reads no DUT internals.
`timescale 1ns/1ps
module uart_monitor #(parameter real BIT_NS = 8680.0) (input logic line);
  logic [7:0] rx_q[$];         // decoded bytes, oldest first
  int         stop_errors = 0; // frames whose stop bit was not HIGH

  initial begin
    forever begin
      logic [7:0] b;
      int i;
      @(negedge line);
      #(BIT_NS / 2.0);
      if (line === 1'b0) begin
        b = 8'd0;
        for (i = 0; i < 8; i++) begin
          #(BIT_NS);
          b[i] = line;
        end
        #(BIT_NS);
        if (line === 1'b1) begin
          rx_q.push_back(b);
        end else begin
          stop_errors++;
        end
      end
    end
  end
endmodule
