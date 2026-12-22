# object-boxes Specification

## Purpose

Describes how every object becomes a reported result: its bounding box, the size filter, its number and the count.

## Requirements

### Requirement: Bounding box
For every object the detector SHALL compute the smallest rectangle that contains all its pixels, limits included, in 128 x 128 coordinates (PR6, I2).

#### Scenario: Square object
- **GIVEN** a 10 x 10 square object whose top-left pixel is at x = 20, y = 30
- **WHEN** its box is computed
- **THEN** the box goes from x 20 to 29 and from y 30 to 39 (PR6)

### Requirement: Size filter
The detector SHALL report an object only if its box is at least W pixels wide and at least H pixels high; W and H are settings from 0 to 255, default 5 and 5, read once at the first pixel of each frame (PR7, I6).

#### Scenario: Narrow object dropped
- **GIVEN** the default minimum size and an object whose box is 4 x 20 pixels
- **WHEN** the objects are reported
- **THEN** it is not reported (PR7)

#### Scenario: Smallest reported object
- **GIVEN** the default minimum size and an object whose box is 5 x 5 pixels
- **WHEN** the objects are reported
- **THEN** it is reported (PR7)

#### Scenario: Minimum size changed between frames
- **GIVEN** eight frames sent with minimum sizes 5 x 5, 1 x 1, 20 x 1, 1 x 20, 0 x 0, 255 x 255, 10 x 10 and 5 x 5
- **WHEN** they are processed
- **THEN** each frame reports exactly the objects the reference model keeps with its own minimum size (PR7, I6)

### Requirement: Numbering
The detector SHALL number the reported objects from 1 in raster order of their first (top-left-most) pixel and send them in that order (PR8, I4).

#### Scenario: Two objects
- **GIVEN** two objects, the first pixel of A in row 10 and the first pixel of B in row 40
- **WHEN** the objects are reported
- **THEN** A is object 1 and B is object 2 (PR8)

### Requirement: Count
The detector SHALL end the results of every frame with a closing word that holds the number of reported objects, also when it is 0 (PR9, I3, I4).

#### Scenario: Photo with objects
- **WHEN** `fifteen_circles.png` is processed with the default settings
- **THEN** the closing word gives 15 objects (PR9)

#### Scenario: Empty picture
- **WHEN** a black picture is processed
- **THEN** the closing word is the only word of the frame and gives 0 objects (PR9, I3)

#### Scenario: All photos
- **WHEN** the eight test photos are processed with the default settings
- **THEN** each count equals the number a person counts in the photo (PR9)
