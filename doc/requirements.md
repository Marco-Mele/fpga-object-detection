# Requirements and functional analysis

> What the system must do. Rules have IDs (UC, PR, FR, NFR, Q) that the specs in `openspec/` cite. The starting point, the university version, is described in `original-analysis.md`.

## 1. Description

The system finds the bright objects on a dark background in a photo, draws a box around each one and counts them. The whole processing runs in FPGA logic on a PYNQ-Z1 board (Zynq-7020); a Python program only reads the picture, sends its pixels to the FPGA and draws the boxes it gets back. Until the design runs on a board, the FPGA is simulated.

It is *object detection* by connected component labelling: the system finds where the objects are, not what they are.

## 2. Actors

| Actor | Description |
|---|---|
| **User** | Runs the detection on a picture, on a PC (simulated design) or on the board. Chooses the settings. |
| **Developer** | Checks the design against the reference model, generates test pictures, builds the bitstream. |

Two parts of the system appear in the use cases: the **host** (the Python program, on a PC or on the ARM cores of the board) and the **detector** (the FPGA logic).

## 3. Use cases

```mermaid
flowchart LR
    U([User])
    D([Developer])
    U --- UC1[UC1 Detect objects in a picture]
    U --- UC2[UC2 Detect objects on the board]
    U --- UC3[UC3 Change the settings]
    D --- UC4[UC4 Generate a test picture]
    D --- UC5[UC5 Check the design]
    D --- UC6[UC6 Build the bitstream]
```

| ID | Use case | Preconditions | Outcome |
|---|---|---|---|
| UC1 | Detect objects in a picture | Python and a simulator installed | The boxes and the count are printed; the picture with the boxes is saved in `results/` |
| UC2 | Detect objects on the board | Bitstream and driver copied to a PYNQ-Z1 | The driver returns the boxes and the count (not yet tried on a board) |
| UC3 | Change the settings | — | Threshold and minimum box size are set for the next pictures (command line or registers) |
| UC4 | Generate a test picture | Python installed | A PNG file with white shapes, blobs or coloured noise, and the number of objects the reference model expects in it |
| UC5 | Check the design | Python and a simulator installed | Every module and the whole design are compared with the reference model; pass or fail |
| UC6 | Build the bitstream | Vivado installed | Timing and resource reports, a post-implementation netlist, the bitstream and the hardware handoff file |

## 4. Processing rules

The detector applies these rules to every picture (frame), in this order.

- **PR1 – Grey:** each pixel becomes `L = (19595 R + 38470 G + 7471 B + 32768) >> 16`, the integer formula of Pillow's `convert("L")`.
- **PR2 – Working resolution:** the picture is square with a side of 128 · F pixels, F = 1, 2, 4 or 8. Each F x F block becomes one pixel of a 128 x 128 image: the mean of the block, rounded half up (Pillow's `reduce(F)`).
- **PR3 – Threshold:** a pixel is an *object pixel* if its grey level is at least the threshold T (0–255, default 128), otherwise *background*. One value for the whole picture.
- **PR4 – Noise filter:** the result is the one of a 3 x 3 median filter applied before the threshold, with the picture edges replicated. On the binary image this is a 3 x 3 *majority*: a pixel is an object pixel if at least 5 of the 9 pixels around it, itself included, are object pixels.
- **PR5 – Objects:** an object is a set of object pixels connected through their 8 neighbours (sides and corners).
- **PR6 – Bounding box:** the smallest rectangle that contains every pixel of the object, limits included, in 128 x 128 coordinates.
- **PR7 – Size filter:** an object is reported only if its box is at least W pixels wide and H pixels high (each 0–255, default 5 x 5).
- **PR8 – Order:** reported objects are numbered from 1 in raster order of their first (top-left-most) pixel, the order of `scipy.ndimage.label`.
- **PR9 – Count:** the number of reported objects is always given, also when it is 0.
- **PR10 – Capacity:** a frame may need at most 1023 provisional labels. If it needs more, the result of that frame is marked as not valid (overflow); it is never silently wrong.

Test photos and the number of objects a person counts in each (PR9):

| Photo | Objects |
|---|---|
| `banana_and_squares.png` | 3 |
| `circles.png` | 3 |
| `eggs.png` | 3 |
| `fifteen_circles.png` | 15 |
| `garlic_and_banana.png` | 4 |
| `lemons.png` | 3 |
| `mixed_shapes.png` | 4 |
| `toys.png` | 3 |

### Functional requirement FR1 – Division of work

The host only:

1. reads the picture and, if its size is not supported (PR2), stretches it to the smallest supported side not shorter than its longer side (1024 for anything larger);
2. sends the RGB pixels to the detector, with the settings;
3. receives the boxes and the count, and draws them.

Every rule from PR1 to PR10 runs in the detector.

## 5. Frames and settings

A frame is one picture. The detector counts its pixels to know where it ends; the host may also mark the last pixel, and a wrong mark is reported. Settings changed during a frame apply from the next one, so a frame is never processed with mixed settings. After each frame the detector sends one word per object and then a closing word with the count, also when no object is found.

```mermaid
sequenceDiagram
    participant H as Host
    participant D as Detector
    H->>D: settings (threshold, input size, minimum box size)
    H->>D: pixels of frame 1
    D-->>H: object words, closing word with the count
    H->>D: pixels of frame 2 (new settings apply here)
    D-->>H: object words, closing word with the count
```

## 6. Non-functional requirements

- **NFR1 – Portable design:** plain Verilog-2001, no vendor IP inside the detector.
- **NFR2 – Target:** PYNQ-Z1 (`xc7z020clg400-1`) with a 100 MHz clock; timing met after place and route.
- **NFR3 – Throughput:** one input pixel per clock cycle; the input pauses only while two labels are merged and while the results are sent.
- **NFR4 – Bit-exact:** every result equal to the reference model built on Pillow and SciPy.
- **NFR5 – Free tools by default:** the tests run with Icarus Verilog; Vivado is optional and its location comes from an environment variable or an argument, never from the code.
- **NFR6 – Unattended runs:** no window opens unless the user asks for it.
- **NFR7 – Honest numbers:** only measured frequencies, resources and cycle counts are published, with the tool that measured them; nothing is claimed about the board before it has run there.

## 7. Limits

- Objects must be brighter than the background; one threshold for the whole picture.
- Touching objects, or objects that touch after the downscale, are one object.
- Boxes are accurate to one block of the input (8 pixels on a 1024 x 1024 photo).
- Square inputs of 128, 256, 512 or 1024 pixels; other sizes are stretched by the host.

## 8. Open questions and decisions

### Decisions taken

| ID | Question | Decision |
|---|---|---|
| Q1 | Where are equivalent labels merged? | In the FPGA, during the single pass (FR1); the university version did it in Python (K2) |
| Q2 | Lanczos resize, as in the university version, or block mean? | Block mean (PR2): exact in integer arithmetic and cheap in hardware. Same counts on the photos, boxes differ by one pixel at most |
| Q3 | Median filter in hardware: sort 8-bit values or not? | No sorting: 3 x 3 majority after the threshold, which gives the same result (PR4) |
| Q4 | Which input sizes? | Square, 128 to 1024 pixels in powers of two (PR2); the host stretches the others (FR1) |
| Q5 | How many provisional labels? | 1023 (PR10): both tables fit in distributed RAM; the photos need at most 15 |
| Q6 | What happens when the labels run out? | The frame is flagged as overflow (PR10); the closing word is still sent |

### Open questions

| ID | Question | Notes |
|---|---|---|
| Q7 | Does the bitstream work on a real PYNQ-Z1? | Built and simulated only; the driver and the DMA transfers have never run on hardware |
| Q8 | Should the threshold adapt to uneven lighting? | Not required now; it would be a new rule after PR3 |
