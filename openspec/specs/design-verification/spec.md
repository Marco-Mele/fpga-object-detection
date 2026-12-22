# design-verification Specification

## Purpose

Describes how the design is checked: a bit-exact reference model built on independent libraries, test photos with known counts and the simulators the tests run on.

## Requirements

### Requirement: Reference model
The project SHALL provide a reference model that computes, for any square picture of a supported size and any settings, the result the detector must give under PR1–PR10, using an established imaging or scientific library for every step instead of a copy of the hardware algorithm (NFR4).

#### Scenario: Grey formula
- **GIVEN** 65,536 random colours
- **WHEN** the model converts them to grey
- **THEN** every result equals `(19595 R + 38470 G + 7471 B + 32768) >> 16` (PR1)

#### Scenario: Grey pixels
- **WHEN** the model converts the 256 pixels with R = G = B
- **THEN** every grey level equals the input value (PR1)

#### Scenario: Block mean
- **GIVEN** random grey pictures with a side of 128, 256, 512 and 1024 pixels
- **WHEN** the model brings them to 128 x 128
- **THEN** every pixel equals the sum of its F x F block plus F²/2, divided by F² (PR2)

#### Scenario: Median and majority agree
- **GIVEN** 200 grey pictures (random, two-level and gradient) and a random threshold for each
- **WHEN** a 3 x 3 median followed by the threshold and the threshold followed by a 3 x 3 majority are computed, edges replicated
- **THEN** the two binary images are identical (PR4, Q3)

#### Scenario: Raster order
- **GIVEN** random binary pictures
- **WHEN** the model numbers the objects
- **THEN** their first pixels come in increasing raster order (PR8)

### Requirement: Provisional label count
The reference model SHALL compute how many provisional labels a raster-scan labeller opens for a binary image, and SHALL flag overflow when more than 1023 are needed (PR10).

#### Scenario: Count checked
- **GIVEN** random binary pictures with densities from 5% to 60%
- **WHEN** the model counts the provisional labels
- **THEN** the count equals that of a plain loop over the pixels that opens a label for every object pixel with no object pixel among its west, north-west, north and north-east neighbours (PR10)

### Requirement: Result stream format
The reference model SHALL encode an expected result as the result words of the detector and decode a received stream, rejecting any stream that breaks the format (I3, I4).

#### Scenario: Round trip
- **GIVEN** a result with two boxes and 17 provisional labels
- **WHEN** it is encoded twice in a row and decoded
- **THEN** two frames come back, each with the same boxes and 17 labels (I3)

#### Scenario: Closing word without tlast
- **WHEN** a stream ends with a closing word whose `tlast` is 0
- **THEN** decoding fails with a format error (I3)

### Requirement: Same result as the university order of operations
On every test photo the reference model SHALL give the same binary image as the university order of operations (grey, 8 x 8 mean, 3 x 3 median, threshold 128), so that the resampling filter is the only difference from the university version (Q2, K5).

#### Scenario: Photos
- **WHEN** the eight test photos are processed with the default settings
- **THEN** each binary image equals the one of the university order of operations with an 8 x 8 mean (Q2)

### Requirement: Test photos
The project SHALL keep the eight photos of the university version, 1024 x 1024 RGB, with the number of objects a person counts in each, as test data (PR9).

#### Scenario: Photos and counts
- **WHEN** the tests load the photos
- **THEN** `banana_and_squares`, `circles`, `eggs`, `lemons` and `toys` expect 3 objects, `garlic_and_banana` and `mixed_shapes` 4, and `fifteen_circles` 15 (PR9)

### Requirement: Simulator for the tests
The RTL tests SHALL run with Icarus Verilog by default and with the Vivado simulator on request, each found through `PATH`, an environment variable or a command-line option, never a path in the code; without the chosen simulator the RTL tests SHALL be skipped with a message and the model tests SHALL still run (NFR5, K3).

#### Scenario: Default simulator
- **GIVEN** Icarus Verilog on `PATH` or in `ICARUS_BIN`
- **WHEN** `pytest` runs
- **THEN** the RTL tests use Icarus Verilog (NFR5)

#### Scenario: Vivado on request
- **WHEN** `pytest --sim vivado --vivado-dir=<folder>` runs, or `--sim vivado` with `XILINX_VIVADO` set
- **THEN** the RTL tests use the Vivado simulator in that folder (NFR5)

#### Scenario: No simulator
- **GIVEN** the chosen simulator cannot be found
- **WHEN** `pytest` runs
- **THEN** the RTL tests are skipped with a message naming the missing tool, and the model tests run (NFR5)

### Requirement: Word-for-word comparison
Every RTL test SHALL compare the output stream of the simulated module, `tlast` included, with the reference model word for word, and SHALL decode result streams through the strict decoder (NFR4, I3).

#### Scenario: Each stage
- **WHEN** the grey, downscale, threshold and majority stages are simulated on random pictures
- **THEN** every output word equals the reference model and `tlast` marks exactly the last pixel of each frame (NFR4)

#### Scenario: Labeller on random pictures
- **WHEN** 400 random binary pictures (300 with shapes, 100 with blobs) are sent to the labeller in batches of 100 frames without reset
- **THEN** boxes, overflow flags and label counts equal the reference model (NFR4)

### Requirement: Random pauses
Every stream test SHALL also run with random pauses on the input and on the output, and the results SHALL not change (I5).

#### Scenario: Pauses on both sides
- **GIVEN** random pauses of up to 80% of the cycles on the input and on the output
- **WHEN** the stages, the labeller and the whole design are simulated
- **THEN** every result equals the one without pauses (I5)

### Requirement: Labeller corner cases
The labeller SHALL be tested on the corner cases: empty, full, single pixels in every corner, borders, the minimal north-east case, spiral, combs, checkerboards, staircase, nested shapes, 1023 and 1024 labels and a 4096-label grid, with minimum sizes 1 x 1 and 5 x 5 (PR5–PR10, K8).

#### Scenario: Corner cases
- **WHEN** the corner cases are labelled with a 1 x 1 and a 5 x 5 minimum size
- **THEN** every result equals the reference model; the empty frame gives 0 objects, the full frame one box x 0–127, y 0–127, and the 4096-label grid is flagged as overflow (PR5–PR10)

### Requirement: Whole design
The complete design, with its registers, SHALL be tested on the eight photos, on every input size with different settings, on frames sent back to back and on a misplaced `tlast` (PR1–PR10, I6).

#### Scenario: Photos through the registers
- **WHEN** the eight photos are sent one at a time with the default settings
- **THEN** each result equals the reference model and the expected count, and the status, frame, label and cycle registers agree with it (PR9)

#### Scenario: Back to back
- **GIVEN** 12 frames sent without waiting for the results, with random pauses
- **WHEN** they are processed
- **THEN** every result equals the reference model (I5)
