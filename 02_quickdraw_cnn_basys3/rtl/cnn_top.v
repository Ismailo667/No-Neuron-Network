// Basys3 top: doodle recognition (house, tree, sun, car, fish) with a learned logic-gate CNN.
//
// UART protocol (115200 baud, 8N1), PC -> board:
//     0xA5, then 98 bytes = 784 binary pixels (pixel i = bit (i mod 8) of byte i / 8 ; pixel 0 = top-left)
// Reply board -> PC (13 bytes):
//     0x5A, class (0..4), the 5 vote scores on 16 bits (low byte first), compute time in cycles
//
// Without a PC: sw[2:0] picks a category (0..4), btnU classifies the embedded test doodle of that category.
// Display: category name on the 4 digits (HoUS, Arbr, SoLE, Auto, PoiS) ; "----" before the first result.
//          led[4:0] = class (one LED on) ; led[13] = computing ; led[14] = receiving ;
//          led[15] toggles on every image received over UART.
// btnC: reset.
//
// The CNN is FOLDED: 1 load cycle, 14 cycles (conv block 1), 7 cycles (conv block 2), then WAIT_CYCLES cycles
// for the dense layers + vote head (multicycle path declared in the XDC).
module cnn_top #(
    parameter CLKS_PER_BIT = 868,            // 100 MHz / 115200 baud
    parameter WAIT_CYCLES  = 8,              // cycles given to the dense layers (must match the XDC)
    parameter TIMEOUT      = 5000000         // 50 ms without a byte in the middle of an image -> wait for a new header
) (
    input  wire        clk,
    input  wire        btnC,
    input  wire        btnU,
    input  wire [2:0]  sw,
    input  wire        RsRx,
    output wire        RsTx,
    output reg  [15:0] led = 16'd0,
    output reg  [6:0]  seg = 7'b0111111,
    output wire        dp,
    output reg  [3:0]  an = 4'b1111
);
    // ------------------------------------------------------------------ asynchronous inputs
    reg [2:0] rst_s = 3'b111, btn_s = 3'b000;
    reg [2:0] sw_s1 = 3'd0, sw_s2 = 3'd0;
    always @(posedge clk) begin
        rst_s <= {rst_s[1:0], btnC};
        btn_s <= {btn_s[1:0], btnU};
        sw_s1 <= sw; sw_s2 <= sw_s1;
    end
    wire rst       = rst_s[2];
    wire btn_press = btn_s[1] & ~btn_s[2];

    // ------------------------------------------------------------------ image reception
    wire [7:0] rx_data;
    wire       rx_valid;
    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (.clk(clk), .rx(RsRx), .data(rx_data), .valid(rx_valid));

    reg [783:0] rx_buf = 784'd0;
    reg [6:0]   n_bytes = 7'd0;
    reg         receiving = 1'b0, uart_image = 1'b0;
    reg [22:0]  idle = 23'd0;
    always @(posedge clk) begin
        uart_image <= 1'b0;
        if (rst) begin
            receiving <= 1'b0;
        end else if (!receiving) begin
            if (rx_valid && rx_data == 8'hA5) begin receiving <= 1'b1; n_bytes <= 7'd0; idle <= 23'd0; end
        end else if (rx_valid) begin
            rx_buf  <= {rx_data, rx_buf[783:8]};        // after 98 bytes, byte 0 is in rx_buf[7:0]
            idle    <= 23'd0;
            n_bytes <= n_bytes + 7'd1;
            if (n_bytes == 7'd97) begin receiving <= 1'b0; uart_image <= 1'b1; end
        end else if (idle == TIMEOUT - 1) begin
            receiving <= 1'b0;                          // incomplete image: drop it
        end else idle <= idle + 23'd1;
    end

    // ------------------------------------------------------------------ embedded test doodles
    wire [783:0] test_image;
    test_images u_img (.category(sw_s2), .image(test_image));

    // ------------------------------------------------------------------ logic-gate CNN (folded)
    reg  [783:0] image_q = 784'd0;
    reg          start_cnn = 1'b0;
    wire [2:0]   class_id;
    wire [79:0]  scores;
    wire         cnn_done;
    cnn_gates #(.WAIT_CYCLES(WAIT_CYCLES)) u_cnn (.clk(clk), .rst(rst), .start(start_cnn), .x(image_q),
                                                .classe(class_id), .scores(scores), .done(cnn_done));

    reg  [2:0]   res_class = 3'd0;
    reg  [79:0]  res_scores = 80'd0;
    reg  [7:0]   res_cycles = 8'd0;
    reg          res_valid = 1'b0;
    reg          busy = 1'b0, from_uart = 1'b0, send_reply = 1'b0;
    reg  [7:0]   cycles = 8'd0;
    always @(posedge clk) begin
        start_cnn  <= 1'b0;
        send_reply <= 1'b0;
        if (rst) begin
            busy <= 1'b0; res_valid <= 1'b0;
        end else if (!busy && (uart_image || btn_press)) begin
            image_q   <= uart_image ? rx_buf : test_image;
            from_uart <= uart_image;
            start_cnn <= 1'b1;                          // the CNN loads image_q on the next cycle
            busy      <= 1'b1;
            cycles    <= 8'd0;
        end else if (busy) begin
            if (!start_cnn) cycles <= cycles + 8'd1;
            if (cnn_done) begin
                res_class  <= class_id;
                res_scores <= scores;
                res_cycles <= cycles + 8'd1;            // from start (included) to done
                res_valid  <= 1'b1;
                busy       <= 1'b0;
                send_reply <= from_uart;
            end
        end
    end

    // ------------------------------------------------------------------ UART reply (13 bytes)
    reg  [3:0] index = 4'd0;
    reg        sending = 1'b0, tx_go = 1'b0;
    wire       tx_ready;
    reg  [7:0] tx_byte;
    always @* begin
        if (index == 4'd0)       tx_byte = 8'h5A;
        else if (index == 4'd1)  tx_byte = {5'd0, res_class};
        else if (index == 4'd12) tx_byte = res_cycles;
        else                     tx_byte = res_scores[8 * (index - 2) +: 8];
    end
    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (.clk(clk), .data(tx_byte), .send(tx_go), .tx(RsTx), .ready(tx_ready));
    always @(posedge clk) begin
        tx_go <= 1'b0;
        if (rst) begin
            sending <= 1'b0;
        end else if (send_reply) begin
            sending <= 1'b1; index <= 4'd0;
        end else if (sending) begin
            if (tx_go) begin
                if (index == 4'd12) sending <= 1'b0; else index <= index + 4'd1;
            end else if (tx_ready) tx_go <= 1'b1;
        end
    end

    // ------------------------------------------------------------------ display: category name
    // segments active-high here, inverted at the output: {g, f, e, d, c, b, a}
    localparam [6:0] L_A = 7'b1110111, L_b = 7'b1111100, L_E = 7'b1111001, L_H = 7'b1110110,
                     L_i = 7'b0000100, L_L = 7'b0111000, L_o = 7'b1011100, L_P = 7'b1110011,
                     L_r = 7'b1010000, L_S = 7'b1101101, L_t = 7'b1111000, L_U = 7'b0111110,
                     L_u = 7'b0011100, L_DASH = 7'b1000000;
    reg [27:0] word;                                 // 4 letters, leftmost first
    always @* begin
        if (!res_valid) word = {4{L_DASH}};
        else case (res_class)
            3'd0: word = {L_H, L_o, L_U, L_S};       // house : HoUS
            3'd1: word = {L_A, L_r, L_b, L_r};       // tree  : Arbr
            3'd2: word = {L_S, L_o, L_L, L_E};       // sun   : SoLE
            3'd3: word = {L_A, L_u, L_t, L_o};       // car   : Auto
            3'd4: word = {L_P, L_o, L_i, L_S};       // fish  : PoiS
            default: word = {4{L_DASH}};
        endcase
    end
    reg [17:0] scan = 18'd0;                         // 4 digits, ~2.6 ms per round
    always @(posedge clk) begin
        scan <= scan + 18'd1;
        case (scan[17:16])
            2'd0: begin an <= 4'b0111; seg <= ~word[27:21]; end
            2'd1: begin an <= 4'b1011; seg <= ~word[20:14]; end
            2'd2: begin an <= 4'b1101; seg <= ~word[13:7];  end
            2'd3: begin an <= 4'b1110; seg <= ~word[6:0];   end
        endcase
        led[4:0] <= res_valid ? (5'd1 << res_class) : 5'd0;
        led[13]  <= busy;
        led[14]  <= receiving;
        if (uart_image) led[15] <= ~led[15];
    end
    assign dp = 1'b1;
endmodule
