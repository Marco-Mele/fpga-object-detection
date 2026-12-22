# Design

## Context

The detector of `fpga-pipeline` is plain Verilog-2001 with AXI4-Stream and AXI4-Lite ports (`doc/design.md` §3), written for 100 MHz. This change brings it to the PYNQ-Z1 board as far as the tools allow without the board: implementation, gate-level simulation, bitstream and a driver (`doc/design.md` §4).

## Goals / Non-Goals

**Goals:**
- Measured resource and timing figures for the detector alone and inside the board design (NFR2, NFR7).
- The same system tests on the routed netlist as on the RTL.
- Overlay files that PYNQ can load, with the block names the driver uses.

**Non-Goals:**
- Any claim about the board: the bitstream and the driver have not run on hardware (NFR7).
- Interrupts and scatter-gather DMA.

## Decisions

- **Out of context first.** The detector is implemented alone with a 10 ns clock and 3 ns input and output delays, standing for the registered AXI blocks around it. This isolates its own timing and resources from the PS and the DMA, and gives a small netlist for simulation.
- **Netlist simulation with the system testbench.** `write_verilog -mode funcsim` gives a netlist of `object_detector_axi` with the same ports as the RTL. The Vivado simulator compiles it in its own library, so the same `tb_object_detector.v` runs on it unchanged. Icarus is not used: it does not model the Xilinx primitives (UNISIM) well enough.
- **Block design built by script.** The Zynq PS takes the settings of the PYNQ-Z1 base overlay (DDR3, MIO, clocks), then everything the design does not use is turned off. FCLK_CLK0 runs at 100 MHz and clocks every block. The AXI DMA works in simple mode: MM2S sends 32-bit pixel words, S2MM receives 64-bit result words, both through HP0. Control goes through GP0. The detector enters the block design as an RTL module, with no packaged IP.
- **Names fixed for the driver.** The cells are `axi_dma_0` and `detector_0`. The address map is written by the script, not typed by hand.
- **No interrupts.** PYNQ handles interrupts only through an AXI interrupt controller. The driver polls the DMA status instead, which is enough for one frame at a time.
- **Driver kept small.** It checks the `ID` register, packs the pixels as `0x00RRGGBB`, starts the receive transfer before the send transfer, waits for both and decodes the closing word. It is marked as not tested on a board.
- **Paths.** Both scripts find the repository from their own location, take the part, clock period and output folder as arguments, and are run from `build/` so that Vivado leaves its logs there (NFR5, K7).

## Risks / Trade-offs

- [The routed netlist misses a reset subtlety of the primitives] → the system testbench holds the reset for 20 cycles, longer than the 100 ns global set/reset.
- [Vivado fails at random on Windows while creating the block design] → the block design is created before the RTL is added and the script keeps its variables inside a procedure.
- [The DMA, the PS settings or the driver are wrong on the real board] → stated as not verified in `doc/verification.md` and in the driver; to be tested on the board (open question Q7).
- [The gate-level simulation is slow] → only the system tests run on the netlist, and the photo test on one photo.
