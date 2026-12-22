# detector-interface Specification

## Purpose

Describes how a host talks to the detector: the stream of RGB pixels in, the stream of result words out and the control registers.

## Requirements

### Requirement: Pixel stream
The detector SHALL take one 32-bit word per pixel, `0x00RRGGBB`, in raster order, accept one word per clock cycle when it is not paused, and find the end of a frame by counting `(128 << SCALE)²` pixels (PR2, NFR3).

#### Scenario: Frames of every size
- **GIVEN** frames of 128, 256, 512, 1024, 128 and 256 pixels per side, each sent with its `SCALE` and its own threshold and minimum size
- **WHEN** they are processed
- **THEN** each frame gives the result of the reference model (PR2)

### Requirement: Frame end check
When `tlast` does not arrive exactly with the last pixel of a frame, the detector SHALL set bit 0 of `STATUS`, keep it set until 1 is written to it, and still process the frame by counting its pixels.

#### Scenario: tlast one pixel early
- **GIVEN** three frames, the second with `tlast` one pixel early
- **WHEN** they are processed
- **THEN** every result is still correct, and bit 0 of `STATUS` reads 0 after the first frame and 1 after the second and the third

#### Scenario: Error cleared
- **GIVEN** bit 0 of `STATUS` is set
- **WHEN** the host writes 1 to `STATUS`
- **THEN** bit 0 reads 0

### Requirement: Result stream
After each frame the detector SHALL send one 64-bit word per reported object (marker `0x00`, object number, xmin, xmax, ymin, ymax) and then a closing word (marker `0xFF`, overflow bit, provisional labels used, object count) with `tlast`; every other bit SHALL be 0 (I3, I4).

#### Scenario: Objects and closing word
- **WHEN** a frame with three objects is processed
- **THEN** three object words numbered 1, 2 and 3 are followed by a closing word with count 3, and only the closing word has `tlast` (I3, I4)

#### Scenario: Empty frame
- **WHEN** a black frame is processed
- **THEN** the only word is a closing word with count 0 and `tlast` (I3)

### Requirement: Control registers
The detector SHALL provide AXI4-Lite registers `CONTROL`, `THRESHOLD`, `SCALE`, `MIN_SIZE`, `STATUS`, `FRAMES`, `CYCLES`, `ID`, `VERSION` and `LABELS` at the offsets of `doc/design.md` §3, with threshold 128, input size 1024 and minimum size 5 x 5 after reset, and `ID` reading `0x4F424A44`.

#### Scenario: Identification
- **WHEN** the host reads `ID` after reset
- **THEN** it reads `0x4F424A44` ("OBJD")

#### Scenario: Settings written
- **WHEN** the host writes threshold 200, input size 512 and minimum size 3 x 8 before a frame
- **THEN** that frame is processed with those settings, as in the reference model

### Requirement: Settings apply from the next frame
The detector SHALL process each frame entirely with the settings read at its first pixel; settings written during a frame SHALL apply from the next frame (I6).

#### Scenario: Threshold changed at the end of a frame
- **GIVEN** a new threshold set as soon as the last pixel of a frame is accepted, while that frame is still being processed
- **WHEN** the frame and the next one are processed
- **THEN** the first frame keeps the old threshold and the next one uses the new threshold (I6)

### Requirement: Status after each frame
After each frame, `STATUS` SHALL hold its object count and overflow bit, `FRAMES` SHALL count it, `CYCLES` SHALL hold the clock cycles from its first pixel to its closing word, and `LABELS` the provisional labels it used.

#### Scenario: Photos
- **WHEN** the eight photos are sent one at a time
- **THEN** after photo k `FRAMES` reads k, `STATUS` holds its count with no error and no overflow, `LABELS` equals the reference model, and `CYCLES` is between 1,048,576 and 1,050,575
