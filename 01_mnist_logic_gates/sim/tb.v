// Testbench: runs the 10,000 MNIST test images through the combinational classifier.
// Checks that every output equals the trained model's output, and reports accuracy against the true labels.
// Run from this folder (sim/), so the relative data paths resolve.
`timescale 1ns / 1ps
module tb;
    localparam N = 10000;
    reg  [783:0] images   [0:N-1];
    reg  [3:0]   labels   [0:N-1];
    reg  [3:0]   expected [0:N-1];
    reg  [783:0] x;
    wire [3:0]   digit;
    integer i, agree, correct;
    mnist_gates dut (.x(x), .digit(digit));
    initial begin
        $readmemh("../../data/mnist_test_images.hex", images);
        $readmemh("../../data/mnist_test_labels.hex", labels);
        $readmemh("expected_classes.hex", expected);
        agree = 0; correct = 0;
        for (i = 0; i < N; i = i + 1) begin
            x = images[i];
            #1;
            if (digit === expected[i]) agree = agree + 1;
            else if (i - agree < 5) $display("  image %0d: model %0d, circuit %0d", i, expected[i], digit);
            if (digit === labels[i]) correct = correct + 1;
        end
        $display("same output as the trained model: %0d / %0d", agree, N);
        $display("accuracy on the MNIST test set:   %0d / %0d", correct, N);
        if (agree == N) $display("PASS"); else $display("FAIL");
        $finish;
    end
endmodule
