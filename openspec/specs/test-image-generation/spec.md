# test-image-generation Specification

## Purpose

Describes the generator of synthetic test pictures, used to try the detection on pictures whose objects are known.

## Requirements

### Requirement: Random shapes
The generator SHALL draw between 2 and 5 white shapes on a black 128 x 128 picture, each a rectangle with sides of 16 to 28 pixels, a circle with a radius of 8 to 14 pixels or a U shape 36 to 48 pixels wide and 24 to 32 high, at least 8 pixels apart; a shape that does not fit after 100 attempts is left out (UC4).

#### Scenario: Shapes apart
- **WHEN** a picture is generated
- **THEN** it holds 2 to 5 shapes and no two of them are closer than 8 pixels (UC4)

### Requirement: Output file
The generator SHALL save the picture to the path given as the first argument, or to `test_image.png` when none is given, and print the position of every shape (UC4).

#### Scenario: Default name
- **WHEN** the generator runs without arguments
- **THEN** `test_image.png` is written in the working folder and every shape is listed on the console (UC4)

### Requirement: Picture shown on screen
After saving, the generator SHALL open the picture in the system viewer (K4).

#### Scenario: End of generation
- **WHEN** the picture has been saved
- **THEN** a viewer window opens with it (K4)
