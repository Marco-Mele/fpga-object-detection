# Spec Delta

## ADDED Requirements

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
