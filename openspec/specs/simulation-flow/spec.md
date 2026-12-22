# simulation-flow Specification

## Purpose

Describes how the host runs the hardware description in a simulator and exchanges data with it, until the design runs on a board.

## Requirements

### Requirement: Simulator location
The host SHALL compile, elaborate and run the design with the Vivado simulator installed in `C:\Xilinx\Vivado\2024.1\bin`, and SHALL stop with an error if it is not there (K3).

#### Scenario: Vivado installed in the expected folder
- **WHEN** the detection runs
- **THEN** the design and its testbench are compiled, elaborated and simulated with Vivado (K3)

#### Scenario: Vivado elsewhere
- **GIVEN** Vivado is not installed in `C:\Xilinx\Vivado\2024.1\bin`
- **WHEN** the detection runs
- **THEN** it stops with an error that asks to change the folder in the script (K3)

### Requirement: Files exchanged with the simulation
The host SHALL write the binary image to `sim/input.hex`, one bit per line in raster order, and read the labels from `sim/output.txt`, one decimal label per line; it SHALL create `sim/` when it does not exist (K7).

#### Scenario: First run
- **GIVEN** there is no `sim/` folder
- **WHEN** the detection runs
- **THEN** `sim/` is created and holds `input.hex` with 16,384 lines (K7)

### Requirement: Output size check
The host SHALL stop with an error unless the simulation returns exactly 16,384 labels.

#### Scenario: Short output
- **WHEN** the simulation writes fewer than 16,384 labels
- **THEN** the host stops with an error that states the expected and the received number

### Requirement: Simulation timeout
The testbench SHALL stop the simulation with an error message if it has not received every label after 1 ms of simulated time.

#### Scenario: Stalled design
- **GIVEN** a design that never outputs the last label
- **WHEN** 1 ms of simulated time has passed
- **THEN** the simulation stops with a timeout message
