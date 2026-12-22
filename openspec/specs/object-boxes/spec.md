# object-boxes Specification

## Purpose

Describes how every object becomes a reported result: its bounding box, the size filter, its number and the count.

## Requirements

### Requirement: Bounding box
For every object the host SHALL compute the smallest rectangle that contains all its pixels, limits included, in 128 x 128 coordinates (PR6).

#### Scenario: Square object
- **GIVEN** a 10 x 10 square object whose top-left pixel is at x = 20, y = 30
- **WHEN** its box is computed
- **THEN** the box goes from x 20 to 29 and from y 30 to 39 (PR6)

### Requirement: Size filter
An object SHALL be reported only if its box is at least 5 pixels wide and at least 5 pixels high; the limits are fixed (PR7, K5).

#### Scenario: Narrow object dropped
- **GIVEN** an object whose box is 4 x 20 pixels
- **WHEN** the objects are reported
- **THEN** it is not reported (PR7)

#### Scenario: Smallest reported object
- **GIVEN** an object whose box is 5 x 5 pixels
- **WHEN** the objects are reported
- **THEN** it is reported (PR7)

### Requirement: Numbering
Reported objects SHALL be numbered from 1 in raster order of their first (top-left-most) pixel (PR8).

#### Scenario: Two objects
- **GIVEN** two objects, the first pixel of A in row 10 and the first pixel of B in row 40
- **WHEN** the objects are reported
- **THEN** A is object 1 and B is object 2 (PR8)

### Requirement: Count
The host SHALL give the number of reported objects for every picture, also when it is 0 (PR9).

#### Scenario: Photo with objects
- **WHEN** `fifteen_circles.png` is processed with the default settings
- **THEN** the count is 15 (PR9)

#### Scenario: Empty picture
- **WHEN** a black picture is processed
- **THEN** the count is 0 (PR9)
