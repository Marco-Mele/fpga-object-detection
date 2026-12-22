# Spec Delta

## REMOVED Requirements

### Requirement: Provisional labels in hardware
**Reason**: Provisional labels no longer leave the detector: sent to the host, they made the hardware labelling useless (K2).
**Migration**: Read the objects from the result stream (`detector-interface`).

### Requirement: Labelling stream
**Reason**: The detector has one input stream of RGB pixels and one output stream of result words; the stream of binary pixels and labels is internal.
**Migration**: See "Pixel stream" and "Result stream" in `detector-interface`.

### Requirement: Equivalences resolved by the host
**Reason**: The detector merges equivalent labels during its single pass (Q1, FR1); the host receives whole objects.
**Migration**: None: the host no longer merges labels. See "Objects found in the detector".

## ADDED Requirements

### Requirement: Objects found in the detector
The detector SHALL find every set of 8-connected object pixels of the 128 x 128 binary image in a single pass over the stream, without storing the image, and report each set as one object (PR5, FR1, Q1).

#### Scenario: U shape
- **GIVEN** a U-shaped object whose two arms meet only at the bottom
- **WHEN** it is processed
- **THEN** one object is reported (PR5)

#### Scenario: Corner contact
- **GIVEN** two object pixels that touch only at a corner
- **WHEN** they are processed
- **THEN** they belong to the same object (PR5)

#### Scenario: Separate objects
- **GIVEN** two objects with at least one background pixel between them in every direction
- **WHEN** they are processed
- **THEN** two objects are reported (PR5)

#### Scenario: Minimal north-east case
- **GIVEN** the pixels (2, 0), (1, 1), (2, 1), (0, 2) and (2, 2), shifted to start at (10, 10), and a 1 x 1 minimum size
- **WHEN** they are processed
- **THEN** one object is reported, with box x 10–12 and y 10–12 (PR5, K8)

### Requirement: Label capacity
The detector SHALL use at most 1023 provisional labels per frame; a frame that needs more SHALL be flagged as overflow in its result, and its closing word SHALL still be sent (PR10).

#### Scenario: 1023 labels
- **GIVEN** a frame of 1023 isolated object pixels and a 1 x 1 minimum size
- **WHEN** it is processed
- **THEN** 1023 objects are reported and the overflow flag is clear (PR10)

#### Scenario: 1024 labels
- **GIVEN** a frame of 1024 isolated object pixels
- **WHEN** it is processed
- **THEN** the overflow flag is set and the closing word is sent (PR10)

### Requirement: One pixel per clock
The detector SHALL accept one input pixel per clock cycle, pausing the input only while it merges two labels and while it sends the results of a frame (NFR3).

#### Scenario: Photo
- **WHEN** a 1024 x 1024 photo is processed
- **THEN** the frame takes at least 1,048,576 and fewer than 1,050,576 clock cycles from its first pixel to its closing word (NFR3)

#### Scenario: Dense noise
- **GIVEN** 128 x 128 binary frames of random noise with densities from 10% to 70%
- **WHEN** they are labelled
- **THEN** every frame takes fewer than 32,768 clock cycles, twice its number of pixels (NFR3)
