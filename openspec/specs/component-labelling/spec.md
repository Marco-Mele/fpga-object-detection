# component-labelling Specification

## Purpose

Describes how the object pixels are grouped into objects: sets of pixels connected through their eight neighbours.

## Requirements

### Requirement: Provisional labels in hardware
The labelling hardware SHALL return one label per pixel of the 128 x 128 binary image, in raster order: 0 for background, otherwise the smallest label among the already labelled west, north-west, north and north-east neighbours, or a new label, one higher than the last one given, when none of them is labelled (K2).

#### Scenario: First object pixel
- **GIVEN** no object pixel has been labelled in the frame
- **WHEN** an object pixel arrives
- **THEN** it gets label 1

#### Scenario: Pixel next to a labelled one
- **GIVEN** the west neighbour has label 3 and the other three neighbours are background
- **WHEN** an object pixel arrives
- **THEN** it gets label 3

#### Scenario: Background
- **WHEN** a background pixel arrives
- **THEN** it gets label 0

### Requirement: Labelling stream
The labelling hardware SHALL take the binary image as an AXI4-Stream of one bit per pixel, with `tuser` on the first pixel of the frame and `tlast` on the last pixel of every row, and SHALL send the 16-bit labels on an AXI4-Stream with the same `tuser` and `tlast` marks.

#### Scenario: Row end
- **WHEN** the last pixel of a row is sent with `tlast`
- **THEN** its label comes out with `tlast`

#### Scenario: New frame
- **WHEN** a pixel arrives with `tuser`
- **THEN** the labels of the new frame start again from 1

### Requirement: Equivalences resolved by the host
The host SHALL merge the labels of every pair of 8-adjacent object pixels, keeping the smaller label of each set, so that every set of 8-connected object pixels ends with a single label (PR5, K2).

#### Scenario: U shape
- **GIVEN** a U-shaped object whose two arms received labels 1 and 2
- **WHEN** the labels are merged
- **THEN** every pixel of the U has label 1 (PR5)

#### Scenario: Corner contact
- **GIVEN** two object pixels that touch only at a corner
- **WHEN** the labels are merged
- **THEN** they have the same label (PR5)

#### Scenario: Separate objects
- **GIVEN** two objects with at least one background pixel between them in every direction
- **WHEN** the labels are merged
- **THEN** they keep different labels (PR5)
