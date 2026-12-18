# Neural networks with no neurons

Image classifiers built **only from learned lookup tables (LUTs) and logic gates**, running on an FPGA.
No multiplications, no weights in memory, no DSP, no block RAM. The network *is* the circuit.

| Folder | Task | Accuracy | FPGA cost | Latency | Status |
|---|---|---|---|---|---|
| [`01_mnist_logic_gates`](01_mnist_logic_gates) | Handwritten digits (MNIST) | **95.70 %** | 13.5k LUTs, 0 FF, 0 BRAM, 0 DSP | **1 cycle** (≈32 ns) | Tested on a Basys3 board |
| [`02_quickdraw_cnn_basys3`](02_quickdraw_cnn_basys3) | Doodles, 5 classes (Quick, Draw!) | **95.40 %** | 14.5k LUTs + registers, 0 BRAM, 0 DSP | 30 cycles (300 ns at 100 MHz) | Complete board design, tested on a Basys3 |
| [`03_mnist_lut6`](03_mnist_lut6) | Handwritten digits (MNIST) | **96.15 %** | **1,145 LUTs**, 0 FF, 0 BRAM, 0 DSP | **1 cycle**, 8 LUT levels | RTL verified, Vivado run pending |

For scale: FINN's SFC-max design (Umuroglu et al., 2017) reaches 95.83 % on MNIST with 91,131 LUTs. The closest research design, DWN (ICML 2024), reaches 97.1 % with 692 LUTs.

Board figures (01, 02) come from Vivado on a Basys3 (Artix-7 XC7A35T). The 03 LUT count is exact for the network (1,046 LUTs) plus a hand-built estimate for the vote head (99 LUTs). Every design gives **exactly** the trained model's output on every test image in RTL simulation.

## How it works

1. **Every neuron is a lookup table.** A 2-input logic gate (01, 02) or a 6-input LUT, which is exactly one FPGA LUT6 (03). Its truth table is what the network learns.
2. **Training is "soft".** Each table entry is a probability, and a node outputs the expected value of its table. The network is differentiable and trains by gradient descent (PyTorch). In 03 the wiring is learned too: each LUT input picks one of 16 candidate pixels or nodes.
3. **From soft to hard.** At the end, every table is rounded to 0/1 and every wire is frozen. In 03, node outputs are also sampled as random 0/1 during training, so the network is already used to real bits.
4. **The circuit is the export.** Each node becomes one line of Verilog. Nodes that ended up as plain wires, inverters or constants are removed. The output head counts the 1s for each class and picks the largest.

Logic-gate networks build on Petersen et al., *Deep Differentiable Logic Gate Networks* (NeurIPS 2022). 02 is a convolutional version, folded to process one image row per clock cycle. Training code is not included: this repo is the hardware only.

## Run it

Each `sim/` folder has a self-checking testbench. Run it from that folder. The results below are from ModelSim; the Icarus Verilog commands work the same way.

```sh
# 01 and 03: all 10,000 MNIST test images
cd 03_mnist_lut6/sim
iverilog -o tb ../rtl/mnist_lut6.v tb.v && vvp tb
#   same output as the trained model: 10000 / 10000
#   accuracy on the MNIST test set:   9615 / 10000
#   PASS

# 02: the full board design, driven over UART like the PC would
cd 02_quickdraw_cnn_basys3/sim
iverilog -I . -o tb ../rtl/*.v tb_top.v && vvp tb

# 02 on a Basys3: build the bitstream
vivado -mode batch -source 02_quickdraw_cnn_basys3/vivado/build.tcl -tclargs build
```

The ModelSim equivalent is `vlog <files>` then `vsim -c tb -do "run -all"`. On the board, 02 takes a 28×28 binary image over UART (115200 baud: `0xA5` + 98 bytes) and shows the class on the 7-segment display. It also works without a PC: `sw[2:0]` picks an embedded test doodle and `btnU` classifies it.

```
data/                     MNIST test set, binarized (pixel >= 128 -> 1), and labels
01_mnist_logic_gates/     rtl/mnist_gates.v (41k gates)    sim/tb.v
02_quickdraw_cnn_basys3/  rtl/ (top, CNN, UART)            sim/tb_top.v   constraints/basys3.xdc   vivado/build.tcl
03_mnist_lut6/            rtl/mnist_lut6.v (1,046 LUT6)    sim/tb.v
```

Datasets: MNIST (LeCun et al.); Quick, Draw! (Google, CC BY 4.0).
