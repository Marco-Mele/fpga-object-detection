# Spec Delta

## MODIFIED Requirements

### Requirement: Picture selection
The host SHALL process every picture given on the command line, one or more, in the order given, each as one frame; at least one picture is required (UC1).

#### Scenario: Picture given on the command line
- **WHEN** the user runs the detection with `lemons.png`
- **THEN** `lemons.png` is processed (UC1)

#### Scenario: No picture given
- **WHEN** the user runs the detection without arguments
- **THEN** it stops with a usage error and nothing is processed

#### Scenario: Several pictures
- **WHEN** the user runs the detection with the eight photos
- **THEN** they are sent to the detector as eight frames in a row and each gets its own result (UC1)

## REMOVED Requirements

### Requirement: Missing picture
**Reason**: There is no default picture any more, and every missing picture must be reported, not only the first one.
**Migration**: See "Pictures checked before the run": the host names every missing picture and exits with code 2 before any simulation.

### Requirement: Working resolution
**Reason**: The scaling to 128 x 128 moved into the detector, as a block mean instead of a Lanczos resize (FR1, Q2).
**Migration**: Send square pictures with a side of 128, 256, 512 or 1024 pixels; the host stretches any other picture (see "Supported sizes" and `binary-image`).

## ADDED Requirements

### Requirement: Pictures checked before the run
If any picture given on the command line does not exist, the host SHALL stop with an error that names the missing pictures and exit code 2, before any simulation.

#### Scenario: Missing file
- **GIVEN** there is no file `missing.png`
- **WHEN** the user runs the detection with `missing.png` and `lemons.png`
- **THEN** an error names `missing.png`, no simulation starts and the exit code is 2

### Requirement: Supported sizes
The host SHALL send square pictures with a side of 128, 256, 512 or 1024 pixels unchanged; any other picture SHALL be stretched with Lanczos resampling to the smallest of those sides that is not shorter than its longer side, or to 1024 when it is larger, and the host SHALL print the new size (FR1, PR2).

#### Scenario: Photo of a supported size
- **GIVEN** a 1024 x 1024 photo
- **WHEN** it is processed
- **THEN** its pixels are sent unchanged and no message about the size is printed (PR2)

#### Scenario: Smaller picture
- **GIVEN** a 100 x 80 picture
- **WHEN** it is processed
- **THEN** it is stretched to 128 x 128 before it is sent (FR1)

#### Scenario: Picture between two sizes
- **GIVEN** a 640 x 480 picture
- **WHEN** it is processed
- **THEN** a message reports the stretch to 1024 x 1024 (FR1)

#### Scenario: Larger picture
- **GIVEN** a 2000 x 1500 picture
- **WHEN** it is processed
- **THEN** it is stretched to 1024 x 1024 (FR1)

### Requirement: Pixels sent unprocessed
The host SHALL send each picture to the detector as one 32-bit word `0x00RRGGBB` per pixel, in raster order, together with the settings of the frame, and SHALL not convert, scale, filter or threshold it (FR1).

#### Scenario: Words of a frame
- **WHEN** a 1024 x 1024 photo is processed
- **THEN** the detector receives 1,048,576 words, each holding the red, green and blue value of one pixel (FR1)
