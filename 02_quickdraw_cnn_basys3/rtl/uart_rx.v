// UART receiver, 8N1, least significant bit first.
// CLKS_PER_BIT = clock frequency / baud rate (100 MHz / 115200 = 868).
// valid: one-cycle pulse when a byte with a correct stop bit is received.
module uart_rx #(
    parameter CLKS_PER_BIT = 868
) (
    input  wire       clk,
    input  wire       rx,
    output reg  [7:0] data  = 8'd0,
    output reg        valid = 1'b0
);
    reg        rx1 = 1'b1, rx2 = 1'b1;
    reg [15:0] cnt   = 16'd0;
    reg [2:0]  nbit  = 3'd0;
    reg [1:0]  state = 2'd0;           // 0 idle, 1 start bit, 2 data bits, 3 stop bit
    reg [7:0]  sr    = 8'd0;

    always @(posedge clk) begin
        rx1   <= rx;
        rx2   <= rx1;
        valid <= 1'b0;
        case (state)
            2'd0: if (!rx2) begin state <= 2'd1; cnt <= 16'd0; end
            2'd1: if (cnt == CLKS_PER_BIT / 2 - 1) begin                 // middle of the start bit
                      cnt <= 16'd0;
                      if (!rx2) begin state <= 2'd2; nbit <= 3'd0; end else state <= 2'd0;
                  end else cnt <= cnt + 16'd1;
            2'd2: if (cnt == CLKS_PER_BIT - 1) begin                     // middle of each data bit
                      cnt <= 16'd0;
                      sr  <= {rx2, sr[7:1]};
                      if (nbit == 3'd7) state <= 2'd3; else nbit <= nbit + 3'd1;
                  end else cnt <= cnt + 16'd1;
            2'd3: if (cnt == CLKS_PER_BIT - 1) begin                     // middle of the stop bit
                      cnt   <= 16'd0;
                      state <= 2'd0;
                      if (rx2) begin data <= sr; valid <= 1'b1; end
                  end else cnt <= cnt + 16'd1;
        endcase
    end
endmodule
