# Spec Delta

## MODIFIED Requirements

### Requirement: Files exchanged with the simulation
The host SHALL exchange the streams with the testbench through text files with one word per line, its hexadecimal value and its `tlast`, and SHALL keep every simulation file in `build/<simulator>/`, the stream files in a temporary folder there, never next to the sources (K7).

#### Scenario: First run
- **GIVEN** there is no `build/` folder
- **WHEN** the detection runs with Icarus Verilog
- **THEN** `build/icarus/` is created and holds the compiled testbench, the stream files are written to a temporary folder inside it and deleted after the run, and no file is written in the source folders (K7)

### Requirement: Simulation timeout
The testbench SHALL stop with a timeout message when the expected frames have not all come out after a number of clock cycles set by the host (10 per input word plus 200,000 per frame), and the host SHALL report it as an error.

#### Scenario: Stalled design
- **GIVEN** a design that never sends the closing word
- **WHEN** the cycle limit is reached
- **THEN** the simulation stops with a timeout message and the host reports an error with exit code 2

## REMOVED Requirements

### Requirement: Simulator location
**Reason**: A path written in the code, and Vivado as the only simulator (K3, NFR5).
**Migration**: Icarus Verilog is the default; Vivado is found through `XILINX_VIVADO`, `VIVADO_DIR` or `--vivado-dir` (see "Simulator choice").

### Requirement: Output size check
**Reason**: The host no longer receives one label per pixel but a stream of result words.
**Migration**: See "Result stream check".

## ADDED Requirements

### Requirement: Simulator choice
The host SHALL simulate the design with Icarus Verilog by default or with the Vivado simulator when asked, each found through `PATH`, `ICARUS_BIN`, `XILINX_VIVADO`, `VIVADO_DIR` or `--vivado-dir`, or run only the reference model with `--sim model`; no path SHALL be written in the code (NFR5, K3).

#### Scenario: Default simulator
- **GIVEN** Icarus Verilog on `PATH` or in `ICARUS_BIN`
- **WHEN** the user runs the detection
- **THEN** the design is simulated with Icarus Verilog (NFR5)

#### Scenario: Vivado on request
- **WHEN** the user runs the detection with `--sim vivado --vivado-dir <folder>`
- **THEN** the design is simulated with the Vivado simulator of that folder (NFR5)

#### Scenario: Model only
- **WHEN** the user runs the detection with `--sim model`
- **THEN** the results come from the reference model and no simulator is needed

#### Scenario: Simulator missing
- **GIVEN** the chosen simulator cannot be found
- **WHEN** the user runs the detection
- **THEN** an error names the missing tool and how to point to it, and the exit code is 2 (NFR5)

### Requirement: Result stream check
The host SHALL decode the result stream strictly and stop with an error when it breaks the format: unknown marker, reserved bits set, missing or extra `tlast`, object numbers out of order, or a count that differs from the objects received (I3, I4).

#### Scenario: Count disagrees
- **WHEN** a closing word gives 3 objects after 2 object words
- **THEN** decoding stops with a format error (I4)

#### Scenario: Stream without closing word
- **WHEN** a stream ends after object words without a closing word
- **THEN** decoding stops with a format error (I3)
