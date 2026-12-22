# binary-image Specification

## Purpose

Describes how a picture becomes the binary image of object and background pixels on which the objects are searched.

## Requirements

### Requirement: Grey conversion
The detector SHALL convert every received pixel to grey with `L = (19595 R + 38470 G + 7471 B + 32768) >> 16`, the integer formula of Pillow's `convert("L")`, before the downscale (PR1, FR1).

#### Scenario: Primary colours
- **WHEN** the pixels (255, 0, 0), (0, 255, 0), (0, 0, 255) and (255, 255, 255) are converted
- **THEN** their grey levels are 76, 150, 29 and 255 (PR1)

#### Scenario: Grey pixels unchanged
- **WHEN** a pixel with R = G = B = v is converted
- **THEN** its grey level is v (PR1)

### Requirement: Noise filter
The detector SHALL give the result of a 3 x 3 median filter applied before the threshold with the edges replicated, computed as a 3 x 3 majority of the thresholded image: a pixel is an object pixel when at least 5 of the 9 pixels around it, itself included and edges replicated, are object pixels (PR4, Q3).

#### Scenario: Isolated bright pixel removed
- **GIVEN** a dark picture with one bright pixel
- **WHEN** the filter is applied
- **THEN** the pixel becomes background and no object is found there (PR4)

#### Scenario: Hole filled
- **GIVEN** a bright square with one dark pixel inside
- **WHEN** the filter is applied
- **THEN** the dark pixel becomes an object pixel (PR4)

#### Scenario: Line along the top edge
- **GIVEN** a one-pixel line along the top edge and the same line in the middle of the picture
- **WHEN** the filter is applied
- **THEN** the line on the edge is kept, because the edge row counts twice, and the line in the middle is removed (PR4)

### Requirement: Threshold
After the downscale, a pixel SHALL be an object pixel when its grey level is at least the threshold and background otherwise; the threshold is a setting from 0 to 255, default 128, read once at the first pixel of each frame (PR3, I6).

#### Scenario: Level 128
- **GIVEN** the default threshold
- **WHEN** a pixel has grey level 128 after the downscale
- **THEN** it is an object pixel (PR3)

#### Scenario: Level 127
- **GIVEN** the default threshold
- **WHEN** a pixel has grey level 127 after the downscale
- **THEN** it is background (PR3)

#### Scenario: Threshold changed between frames
- **GIVEN** five frames with thresholds 128, 0, 1, 255 and 77, each new value set as soon as the last pixel of the previous frame is accepted
- **WHEN** they are processed
- **THEN** each frame is thresholded with its own value, as in the reference model (PR3, I6)

### Requirement: Working resolution in the detector
The detector SHALL bring a square picture with a side of 128 x F pixels, F = 1, 2, 4 or 8 given by the input size setting, to 128 x 128 by replacing every F x F block with its mean rounded half up (PR2, Q2).

#### Scenario: Half rounds up
- **GIVEN** an input size of 256 pixels and a 2 x 2 block with grey levels 1, 1, 2 and 2
- **WHEN** the block is reduced
- **THEN** the pixel is 2 (PR2)

#### Scenario: Photo of 1024 pixels
- **GIVEN** a 1024 x 1024 photo and the input size 1024
- **WHEN** it is processed
- **THEN** every 8 x 8 block becomes one pixel of the 128 x 128 image (PR2)

#### Scenario: Picture of 128 pixels
- **GIVEN** a 128 x 128 picture and the input size 128
- **WHEN** it is processed
- **THEN** every grey level passes unchanged (PR2)

#### Scenario: Size changed between frames
- **GIVEN** frames of 128, 1024, 256, 512 and 128 pixels sent in a row, each with its input size
- **WHEN** they are processed
- **THEN** each frame gives the 128 x 128 image of the reference model (PR2, I6)
