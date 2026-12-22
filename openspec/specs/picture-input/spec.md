# picture-input Specification

## Purpose

Describes which pictures the host program accepts and how it brings them to the form the detection works on.

## Requirements

### Requirement: Picture selection
The host SHALL process the picture whose path is the first command-line argument, or `test_image.png` in the working folder when no argument is given (UC1).

#### Scenario: Picture given on the command line
- **WHEN** the user runs the detection with `lemons.png`
- **THEN** `lemons.png` is processed (UC1)

#### Scenario: No picture given
- **WHEN** the user runs the detection without arguments
- **THEN** `test_image.png` is processed (UC1)

### Requirement: Missing picture
If the picture does not exist, the host SHALL stop with an error message and a non-zero exit code before any simulation; when the missing picture is the default one, the message SHALL suggest running the test picture generator.

#### Scenario: Missing file
- **GIVEN** there is no file `missing.png`
- **WHEN** the user runs the detection with `missing.png`
- **THEN** an error names the file, no simulation starts and the exit code is not 0

#### Scenario: Default picture missing
- **GIVEN** there is no `test_image.png` in the working folder
- **WHEN** the user runs the detection without arguments
- **THEN** the error message suggests running the test picture generator first (UC4)

### Requirement: Working resolution
The host SHALL bring every picture to 128 x 128 pixels before the detection: a picture of any other size SHALL be resized with Lanczos resampling, after a warning that states the original size (UC1, K5).

#### Scenario: Photo larger than 128 x 128
- **GIVEN** a 1024 x 1024 photo
- **WHEN** it is processed
- **THEN** a warning reports the resize from 1024x1024 to 128x128 and the detection works on 128 x 128 pixels (K5)

#### Scenario: Picture already 128 x 128
- **GIVEN** a 128 x 128 picture
- **WHEN** it is processed
- **THEN** it is not resized and no warning is printed
