// uart_driver: drives a serial line like an external UART device.
// Independence rule: timing comes only from bit_ns (real time), never from a DUT signal or parameter.
`timescale 1ns/1ps
module uart_driver (output logic line);
  initial line = 1'b1;

  // Sends one 8-N-1 frame. bit_ns: duration of one bit. bad_stop = 1 sends the stop bit LOW.
  task automatic send(input logic [7:0] data, input real bit_ns, input logic bad_stop = 1'b0);
    int i;
    // Start bit
    line = 1'b0;
    #(bit_ns);
    // 8 data bits, LSB first
    for (i = 0; i < 8; i++) begin
      line = data[i];
      #(bit_ns);
    end
    // Stop bit
    line = bad_stop ? 1'b0 : 1'b1;
    #(bit_ns);
    // Always return line to idle HIGH
    line = 1'b1;
  endtask

  // Pulls the line LOW for low_ns only (T04: false start).
  task automatic glitch(input real low_ns);
    line = 1'b0;
    #(low_ns);
    line = 1'b1;
  endtask
endmodule
