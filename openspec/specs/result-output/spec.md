# result-output Specification

## Purpose

Describes how the result of a detection is shown and saved for the user.

## Requirements

### Requirement: Console report
For every picture the host SHALL print the count and, for every object, its number, x and y ranges and size; with a simulated design also the clock cycles, the time at 100 MHz and the provisional labels used; and a warning when the frame overflowed (UC1, PR10).

#### Scenario: Report of one object
- **GIVEN** one object with box x 20–29, y 30–39
- **WHEN** the detection ends
- **THEN** after the count a line gives its number, x 20–29, y 30–39 and its size 10x10 (UC1)

#### Scenario: Overflow warning
- **GIVEN** a frame flagged as overflow
- **WHEN** the detection ends
- **THEN** a warning says that the result of that frame is not valid (PR10)

### Requirement: Picture with boxes
The host SHALL draw every reported box in red with its number in green, scaled to the original picture, and save it as `<name>_detected.png` in the output folder, `results/` unless `--out` names another (UC1, K7).

#### Scenario: Saved picture
- **WHEN** `lemons.png` (1024 x 1024) is processed
- **THEN** `results/lemons_detected.png` is written, 1024 x 1024 pixels, with one red box per object (UC1, K7)

### Requirement: Pictures shown on screen
The host SHALL open the pictures with the boxes in the system viewer only when the user asks for it with `--show` (NFR6, K4).

#### Scenario: End of a run
- **WHEN** the detection ends and `--show` was not given
- **THEN** no window opens (NFR6)

#### Scenario: Asked to show
- **WHEN** the detection ends and `--show` was given
- **THEN** every picture with the boxes opens in the system viewer (K4)

### Requirement: Check against the reference model
With `--check` the host SHALL compare the boxes and the overflow flag of every result with the reference model, print the outcome for each picture, and exit with code 1 if any result differs (UC5, NFR4).

#### Scenario: Photos checked
- **WHEN** the eight photos are processed with `--check`
- **THEN** every picture is reported as matching and the exit code is 0 (NFR4)

#### Scenario: Mismatch
- **GIVEN** a result that differs from the reference model
- **WHEN** it is checked
- **THEN** the picture is reported as a mismatch and the exit code is 1 (NFR4)
