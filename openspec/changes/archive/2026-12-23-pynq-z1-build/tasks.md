# Tasks

## 1. Out-of-context implementation

- [x] 1.1 Create `scripts/vivado/ooc.xdc` and `scripts/vivado/implement_ooc.tcl`; verify by running it from `build/` with Vivado 2024.1: reports and netlist in `build/vivado_ooc/`, worst setup and hold slack not negative at 10 ns (`fpga-implementation`: Out-of-context implementation)
- [x] 1.2 Verify with `pytest tests/test_system.py --sim vivado --netlist build/vivado_ooc/object_detector_axi_funcsim.v`, and that `--netlist` with Icarus Verilog stops with exit code 4 (`fpga-implementation`: Netlist simulation)

## 2. PYNQ-Z1 design

- [x] 2.1 Create `scripts/vivado/pynq_z1_ps7.tcl` (PS settings from the PYNQ-Z1 base overlay, source named) and `scripts/vivado/build_pynq_z1.tcl`; verify by running it from `build/`: `object_detector.bit`, `object_detector.hwh` and `address_map.txt` in `build/pynq_z1/`, timing met, `axi_dma_0` and `detector_0` named in the handoff file (`fpga-implementation`: PYNQ-Z1 design, Overlay files, Vivado scripts without machine paths)

## 3. Driver and documentation

- [x] 3.1 Create `pynq/object_detector.py`; verify that it compiles (`python -m py_compile`) and that `decode` reads a result stream encoded with `reference.encode_result`; state in the file that it has not run on a board (`fpga-implementation`: Board driver)
- [x] 3.2 Write `doc/verification.md` with the facts taken over from the university version, the tests, every Vivado figure with its report and what is not verified; verify that every number in it comes from a report in `build/` or from a test (NFR7)
