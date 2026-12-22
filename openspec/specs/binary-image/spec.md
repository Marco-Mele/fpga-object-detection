# binary-image Specification

## Purpose

Describes how a picture becomes the binary image of object and background pixels on which the objects are searched.

## Requirements

### Requirement: Grey conversion
Every pixel SHALL be converted to grey with `L = (19595 R + 38470 G + 7471 B + 32768) >> 16`, the integer formula of Pillow's `convert("L")`; in this version the host does it, before resizing the picture (PR1, K5).

#### Scenario: Primary colours
- **WHEN** the pixels (255, 0, 0), (0, 255, 0), (0, 0, 255) and (255, 255, 255) are converted
- **THEN** their grey levels are 76, 150, 29 and 255 (PR1)

#### Scenario: Grey pixels unchanged
- **WHEN** a pixel with R = G = B = v is converted
- **THEN** its grey level is v (PR1)

### Requirement: Noise filter
Before the threshold, the host SHALL apply a 3 x 3 median filter to the grey 128 x 128 picture, with the picture edges replicated (PR4, K5).

#### Scenario: Isolated bright pixel removed
- **GIVEN** a dark picture with one bright pixel
- **WHEN** the filter is applied
- **THEN** the pixel becomes dark and no object is found there (PR4)

#### Scenario: Hole filled
- **GIVEN** a bright square with one dark pixel inside
- **WHEN** the filter is applied
- **THEN** the dark pixel becomes bright (PR4)

### Requirement: Threshold
After the filter, a pixel SHALL be an object pixel when its grey level is at least 128 and background otherwise; the value is fixed (PR3, K5).

#### Scenario: Level 128
- **WHEN** a filtered pixel has grey level 128
- **THEN** it is an object pixel (PR3)

#### Scenario: Level 127
- **WHEN** a filtered pixel has grey level 127
- **THEN** it is background (PR3)
