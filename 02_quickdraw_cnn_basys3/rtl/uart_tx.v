// UART transmitter, 8N1, least significant bit first.
// send: one-cycle pulse, taken only when ready = 1 ; data must be stable during that cycle.
module uart_tx #(
    parameter CLKS_PER_BIT = 868
) (
    input  wire       clk,
    input  wire [7:0] data,
    input  wire       send,
    output reg        tx = 1'b1,
    output wire       ready
);
    reg [15:0] cnt  = 16'd0;
    reg [3:0]  nbit = 4'd0;
    reg [9:0]  sr   = 10'h3FF;         // {stop, data, start}
    reg        busy = 1'b0;
    assign ready = !busy;

    always @(posedge clk) begin
        if (!busy) begin
            tx <= 1'b1;
            if (send) begin
                sr <= {1'b1, data, 1'b0}; busy <= 1'b1; cnt <= 16'd0; nbit <= 4'd0;
            end
        end else begin
            tx <= sr[0];
            if (cnt == CLKS_PER_BIT - 1) begin
                cnt <= 16'd0;
                sr  <= {1'b1, sr[9:1]};
                if (nbit == 4'd9) busy <= 1'b0; else nbit <= nbit + 4'd1;
            end else cnt <= cnt + 16'd1;
        end
    end
endmodule
