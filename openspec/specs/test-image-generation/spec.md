# test-image-generation Specification

## Purpose

Describes the generator of synthetic test pictures, used to try the detection on pictures whose objects are known.

## Requirements

### Requirement: Random shapes
The generator SHALL draw on a black picture from 1 to 8 white shapes, each a rectangle, disc, ring, U shape or line with sides of 3 to 39 pixels on a 128 x 128 grid, with at least 2 background pixels between the boxes of any two shapes; shapes may touch the picture edges, and a shape that does not fit after 50 attempts is left out (UC4).

#### Scenario: Shapes apart
- **WHEN** a picture of shapes is generated
- **THEN** it holds 1 to 8 shapes and no two of them touch (UC4)

### Requirement: Output file
The generator SHALL save the picture to the path given as its required argument and print the number of objects the reference model finds in it with the default settings (UC4).

#### Scenario: Expected count printed
- **WHEN** the generator writes `test.png`
- **THEN** the console reports `test.png` and the number of objects expected with threshold 128 and a 5 x 5 minimum size (UC4)

#### Scenario: Default name
- **WHEN** the generator runs without arguments
- **THEN** it stops with a usage error and writes nothing: there is no default name any more

### Requirement: Picture shown on screen
The generator SHALL open the saved picture in the system viewer only when the user asks for it with `--show` (NFR6, K4).

#### Scenario: End of generation
- **WHEN** the picture has been saved and `--show` was not given
- **THEN** no window opens (NFR6)

#### Scenario: Asked to show
- **WHEN** the generator runs with `--show`
- **THEN** the saved picture opens in the system viewer (K4)

### Requirement: Kinds of pictures
Besides shapes, the generator SHALL produce white irregular blobs or a coloured picture (coloured shapes or blobs on a dark background, with noise), with a side of 128, 256, 512 or 1024 pixels and an optional seed that makes the picture repeatable (UC4).

#### Scenario: Blobs at 512 pixels
- **WHEN** the generator runs with `--kind blobs --size 512 --seed 4`
- **THEN** a 512 x 512 picture of white blobs on black is written, identical on every run with the same seed (UC4)

#### Scenario: Coloured picture
- **WHEN** the generator runs with `--kind colour`
- **THEN** a 128 x 128 colour picture with noise is written (UC4)
