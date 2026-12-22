# Proposal

## Why

After `fpga-pipeline` the detector is verified in simulation only, as RTL. Nothing says yet that it fits the Zynq-7020, meets 100 MHz (NFR2) or behaves the same once synthesised, and there is no way to load it on the PYNQ-Z1. NFR7 forbids claiming any of this until a tool has measured it.

## What Changes

- A Vivado script that synthesises and implements the detector alone (out of context) for `xc7z020clg400-1` at a chosen clock, writes the utilisation, timing and DRC reports and a post-implementation netlist.
- A pytest option `--netlist` that runs the system tests on that netlist with the Vivado simulator instead of the RTL.
- A Vivado script that builds the complete PYNQ-Z1 design (Zynq PS with the settings of the PYNQ-Z1 base overlay, AXI DMA, detector) up to the bitstream and the hardware handoff file for PYNQ.
- A PYNQ driver, `pynq/object_detector.py`, that sends a picture through the DMA and decodes the result, marked as never run on a board.
- `doc/verification.md` with every measured figure and what is not verified.
- **Out of scope:** running on the board, interrupts, power measurements.

## Capabilities

### New Capabilities
- `fpga-implementation`: out-of-context implementation and its netlist simulation, the PYNQ-Z1 design and its overlay files, the board driver.

### Modified Capabilities
None.

## Impact

- New `scripts/vivado/` (`implement_ooc.tcl`, `ooc.xdc`, `build_pynq_z1.tcl`, `pynq_z1_ps7.tcl`), `pynq/object_detector.py`, `doc/verification.md`.
- Vivado 2024.1 is needed only for these scripts and for `--netlist`; the default test run is unchanged (NFR5).
- The PS settings are taken from the PYNQ project (BSD 3-Clause), with the source named in the file.
