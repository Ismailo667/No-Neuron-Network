// Full-system testbench for cnn_top, acting like the PC:
//   for each category j = 0..4: send 0xA5 + embedded doodle j (98 bytes) over UART,
//   receive the 13-byte reply, compare class and 5 scores with the trained model.
// Then the no-PC path: sw = 2, press btnU, check the class and the displayed word.
// UART sped up for simulation (CLKS_PER_BIT = 16).
`timescale 1ns / 1ps
module tb_top;
    localparam CPB = 16;
    `include "expected.vh"

    reg         clk = 1'b0, btnC = 1'b1, btnU = 1'b0, RsRx = 1'b1;
    reg  [2:0]  sw = 3'd0;
    wire        RsTx, dp;
    wire [15:0] led;
    wire [6:0]  seg;
    wire [3:0]  an;
    cnn_top #(.CLKS_PER_BIT(CPB), .TIMEOUT(100000)) dut (
        .clk(clk), .btnC(btnC), .btnU(btnU), .sw(sw), .RsRx(RsRx), .RsTx(RsTx),
        .led(led), .seg(seg), .dp(dp), .an(an));
    always #5 clk = ~clk;

    reg  [2:0]   j_img = 3'd0;
    wire [783:0] img;
    test_images u_img (.category(j_img), .image(img));

    task send_byte(input [7:0] o);
        integer b;
        begin
            RsRx = 1'b0; repeat (CPB) @(posedge clk);
            for (b = 0; b < 8; b = b + 1) begin RsRx = o[b]; repeat (CPB) @(posedge clk); end
            RsRx = 1'b1; repeat (CPB) @(posedge clk);
        end
    endtask

    task recv_byte(output [7:0] o);
        integer b;
        begin
            @(negedge RsTx);                          // start bit
            repeat (CPB / 2) @(posedge clk);
            for (b = 0; b < 8; b = b + 1) begin repeat (CPB) @(posedge clk); o[b] = RsTx; end
            repeat (CPB) @(posedge clk);              // stop bit
        end
    endtask

    reg [7:0]  reply [0:12];
    reg [79:0] sc;
    integer j, k, m, err;
    initial begin
        err = 0;
        repeat (10) @(posedge clk);
        btnC = 1'b0;
        repeat (10) @(posedge clk);
        for (j = 0; j < 5; j = j + 1) begin
            j_img = j;
            #1;
            fork
                begin
                    send_byte(8'hA5);
                    for (k = 0; k < 98; k = k + 1) send_byte(img[8 * k +: 8]);
                end
                begin
                    for (m = 0; m < 13; m = m + 1) recv_byte(reply[m]);   // m, not k (parallel blocks)
                end
            join
            for (k = 0; k < 5; k = k + 1) sc[16 * k +: 16] = {reply[3 + 2 * k], reply[2 + 2 * k]};
            if (reply[0] !== 8'h5A || reply[1] !== exp_class(j) || sc !== exp_scores(j)) begin
                err = err + 1;
                $display("  ERROR doodle %0d: header %h, class %0d (expected %0d), scores %h (expected %h)",
                         j, reply[0], reply[1], exp_class(j), sc, exp_scores(j));
            end else
                $display("  doodle of category %0d -> class %0d, scores match the trained model, %0d cycles",
                         j, reply[1], reply[12]);
        end
        sw = 3'd2;
        repeat (10) @(posedge clk);
        btnU = 1'b1; repeat (10) @(posedge clk); btnU = 1'b0;
        repeat (200) @(posedge clk);
        if (dut.res_class !== exp_class(2) || led[4:0] !== (5'd1 << exp_class(2))
            || dut.word !== {dut.L_S, dut.L_o, dut.L_L, dut.L_E}) begin
            err = err + 1;
            $display("  ERROR button: class %0d (expected %0d)", dut.res_class, exp_class(2));
        end else
            $display("  button btnU with sw = 2 -> class %0d, display \"SoLE\" (led %b)", dut.res_class, led[4:0]);
        if (err == 0) $display("PASS"); else $display("FAIL: %0d error(s)", err);
        $finish;
    end
endmodule
