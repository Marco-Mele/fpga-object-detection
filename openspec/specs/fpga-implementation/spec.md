# fpga-implementation Specification

## Purpose

Describes how the detector is brought to the PYNQ-Z1 board: implementation reports, simulation of the routed netlist, the complete board design with its overlay files, and the board driver.

## Requirements

### Requirement: Out-of-context implementation
A Vivado script SHALL synthesise and implement `object_detector_axi` alone for a given part and clock period, default `xc7z020clg400-1` and 10 ns, and write to its output folder, default `build/vivado_ooc/`, the utilisation reports (flat and per module), the timing summary, the worst paths, the DRC report, the routed checkpoint and a post-implementation functional netlist (NFR2, NFR7).

#### Scenario: Default run
- **WHEN** the script runs with no arguments
- **THEN** the reports and the netlist are written to `build/vivado_ooc/` and the last line gives the part, the period and the worst setup slack (NFR7)

#### Scenario: Timing at 100 MHz
- **WHEN** the detector is implemented with a 10 ns clock
- **THEN** the worst setup slack and the worst hold slack are not negative (NFR2)

### Requirement: Netlist simulation
The test suite SHALL run the system tests on the post-implementation netlist instead of the RTL when given `--netlist <file>` together with `--sim vivado`; `--netlist` with any other simulator SHALL stop the run with an error (NFR4).

#### Scenario: Netlist of the detector
- **GIVEN** the netlist written by the out-of-context implementation
- **WHEN** `pytest tests/test_system.py --sim vivado --netlist <file>` runs
- **THEN** the system testbench drives the netlist and its results equal the reference model, as with the RTL (NFR4)

#### Scenario: Wrong simulator
- **WHEN** `pytest --netlist <file>` runs with Icarus Verilog
- **THEN** pytest stops at once with exit code 4 and a message that `--netlist` needs `--sim vivado`

### Requirement: PYNQ-Z1 design
A Vivado script SHALL build a block design with the Zynq PS set up as in the PYNQ-Z1 base overlay, an AXI DMA in simple mode and the detector taken from the RTL, all clocked by FCLK_CLK0 at 100 MHz, and implement it to a bitstream (NFR1, NFR2).

#### Scenario: Blocks and addresses
- **WHEN** the design is built
- **THEN** the DMA is named `axi_dma_0` at `0x4000_0000`, the detector `detector_0` at `0x4001_0000`, and the address map is written to `address_map.txt` (NFR2)

#### Scenario: Timing of the board design
- **WHEN** the design is implemented
- **THEN** the worst setup slack and the worst hold slack of the routed design are not negative (NFR2)

### Requirement: Overlay files
The PYNQ-Z1 script SHALL write to its output folder, default `build/pynq_z1/`, the bitstream `object_detector.bit`, the hardware handoff `object_detector.hwh`, and the utilisation and timing reports of the routed design (NFR7).

#### Scenario: Files for PYNQ
- **WHEN** the design has been built
- **THEN** `build/pynq_z1/` holds `object_detector.bit` and `object_detector.hwh`, and the handoff file names the blocks `axi_dma_0` and `detector_0`

### Requirement: Board driver
The project SHALL provide a PYNQ driver that loads the overlay, checks the `ID` register, sends a square RGB picture of 128, 256, 512 or 1024 pixels through the DMA with the matching `SCALE`, and returns the count, the boxes, the overflow flag, the cycles and the frame error; the driver SHALL state that it has not run on a board (NFR7).

#### Scenario: Overlay without the detector
- **GIVEN** an overlay whose `ID` register does not read `0x4F424A44`
- **WHEN** the driver is created
- **THEN** it stops with an error that the detector was not found

#### Scenario: Unsupported picture
- **WHEN** the driver is given a 100 x 100 picture
- **THEN** it stops with an error that names the supported sizes

### Requirement: Vivado scripts without machine paths
The Vivado scripts SHALL find the repository from their own location, take Vivado from the command line that runs them, and write only to their output folder and to the folder they are run from, `build/` by convention (NFR5, K7).

#### Scenario: Run from build
- **WHEN** a script runs from `build/` on a machine with Vivado in another folder than the author's
- **THEN** it finds the sources, and no file is written next to the sources (NFR5, K7)
