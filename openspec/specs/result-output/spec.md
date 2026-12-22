# result-output Specification

## Purpose

Describes how the result of a detection is shown and saved for the user.

## Requirements

### Requirement: Console report
For every reported object the host SHALL print its number, its label, its top-left and bottom-right corners and its size, then the count (UC1).

#### Scenario: Report of one object
- **GIVEN** one object with box x 20–29, y 30–39
- **WHEN** the detection ends
- **THEN** a line gives its number, its corners [20, 30] and [29, 39] and its size 10x10, followed by the count (UC1)

### Requirement: Picture with boxes
The host SHALL draw every reported box in red, with its number in green above it, on the grey 128 x 128 picture, and save it in the working folder as `validated_<name>.png`, or `validated_image.png` for the default picture (UC1, K7).

#### Scenario: Saved picture
- **WHEN** `lemons.png` is processed
- **THEN** `validated_lemons.png` is written in the working folder, 128 x 128 pixels, with one red box per object (UC1)

### Requirement: Pictures shown on screen
At the end of the run the host SHALL open the input picture and the picture with the boxes in the system viewer (K4).

#### Scenario: End of a run
- **WHEN** the detection ends
- **THEN** two viewer windows open: the input picture and the picture with the boxes (K4)
