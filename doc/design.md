# Hardware design and technical analysis

> Turns the requirements (`requirements.md`) into a hardware structure and technical choices, following `guidelines.md`. Together with the other files in `doc/`, this is the context the OpenSpec specs are written from. Measured results (resources, timing, cycles) are in `verification.md` and in the README, not here.

## 1. Pipeline model

The detector is a chain of five streaming stages. Each stage is one Verilog module with AXI4-Stream valid/ready handshakes on both sides, so any stage can pause the ones before it.

![Block diagram](diagrams/block_diagram.svg)

| Module | Rule | What it does |
|---|---|---|
| `rgb_to_gray` | PR1 | `(19595 R + 38470 G + 7471 B + 32768) >> 16`. Two pipeline stages, three multipliers |
| `box_downscale` | PR2 | Sum of every F x F block, then `(sum + F²/2) / F²`. One 14-bit accumulator per output column, in distributed RAM. F comes from `scale_log2`, sampled once per frame |
| `threshold` | PR3 | `grey >= T`. T sampled once per frame |
| `majority3x3` | PR4 | At least 5 ones in the 3 x 3 window, edges replicated. The last two rows are kept in a 256-bit shift register |
| `ccl_bbox` | PR5–PR10 | Single-pass labelling, merges, boxes, size filter, count (§2) |
| `object_detector` | — | The five stages chained, plus a check of the input `tlast` |
| `object_detector_axi` | — | AXI4-Lite registers around `object_detector` (§3) |

### Glossary (names used in the code)

| Term | Code |
|---|---|
| object pixel / background | `1` / `0` in the binary stream |
| provisional label | `label`, `LW` bits wide (10) |
| parent table, root | `parent[]`; a root has `parent[i] == i` |
| box table | `bbox[]`: `{xmin, xmax, ymin, ymax}` of every label |
| object word / closing word | 64-bit result words, marker `0x00` / `0xFF` |
| input size | `scale_log2` (register `SCALE`): side = 128 << `scale_log2` |
| overflow | provisional labels ran out (PR10) |
| frame error | input `tlast` not on the last pixel of a frame |

### Invariants

They hold after every clock cycle and are the basis of the tests.

| ID | Invariant | Rule |
|---|---|---|
| I1 | `parent[i] <= i` for every allocated label: a merge points the larger root at the smaller | PR5, PR8 |
| I2 | After the resolve pass, the box of every root contains every pixel of its object | PR6 |
| I3 | Exactly one closing word per frame: always the last word of the frame and the only one with `tlast` | PR9 |
| I4 | The count in the closing word equals the number of object words before it; object numbers go 1, 2, 3, ... | PR8, PR9 |
| I5 | Every stage passes each pixel exactly once, in order, whatever the pauses on its input and output | NFR3 |
| I6 | A frame is processed with the settings sampled at its first pixel | §5 of the requirements |

### Flags instead of errors

The detector cannot raise an exception; it reports two conditions:

- **overflow** (PR10): bit 55 of the closing word and bit 1 of `STATUS`. The boxes of that frame are not valid.
- **frame error**: input `tlast` missing or misplaced. Sticky bit 0 of `STATUS`, cleared by writing 1. The datapath counts pixels, so the results stay correct.

## 2. The labeller

The labeller is the heart of the design. The obvious hardware approach, a first pass that gives provisional labels and a second pass over a stored label image, needs a 128 x 128 label memory and a second pass; the university version avoided it by sending the provisional labels to Python (K2). Here everything happens in one pass, without storing the image:

1. **Labelling.** Every object pixel takes the label of a labelled neighbour (north, then north-east, then west, then north-west) or a new label. Only the previous row of labels is stored.
2. **Merge.** With 8-connectivity at most one merge per pixel is ever needed. When it is, the input pauses, both roots are found, and the larger root is pointed at the smaller (I1).
3. **Boxes.** Every labelled pixel extends the box of its provisional label, one cycle later, in parallel with the stream.
4. **Resolve.** At the end of the frame, labels are visited from the highest to the lowest and every box is merged into its parent's box. By I1 every box has collected its whole subtree before it is pushed up (I2).
5. **Output.** The roots whose box passes the size filter are sent in label order, which is raster order of their first pixel (PR8), then the closing word (I3, I4).

The reasoning behind steps 2 and 4, with examples, is in `ccl-algorithm.md`.

The two tables are in distributed RAM: 1024 parents of 10 bits (three read ports) and 1024 boxes of 32 bits. The line buffer is one row of 128 labels. Every memory read starts from a register, and the box update is its own pipeline stage, so no path crosses a memory read and a comparison in the same cycle.

## 3. Interfaces

### Streams

Input: one 32-bit word per pixel, `0x00RRGGBB`, raster order. A frame is `(128 << SCALE)²` pixels; the detector counts them. `tlast` on the last pixel is checked but not needed.

Output: one 64-bit word per object, then a closing word with `tlast`.

| Word | Bits |
|---|---|
| Object | [63:56] `0x00`, [47:32] object number, [31:24] xmin, [23:16] xmax, [15:8] ymin, [7:0] ymax (128 x 128 coordinates) |
| Closing | [63:56] `0xFF`, [55] overflow, [47:32] provisional labels used, [15:0] object count |

All other bits are 0.

### Registers (AXI4-Lite)

| Offset | Name | Access | Content |
|---|---|---|---|
| 0x00 | CONTROL | W | bit 0: reset the pipeline (self-clearing) |
| 0x04 | THRESHOLD | RW | [7:0] grey threshold, default 128 |
| 0x08 | SCALE | RW | [1:0] input side = 128 << SCALE, default 3 (1024) |
| 0x0C | MIN_SIZE | RW | [7:0] minimum width, [15:8] minimum height, default 5 x 5 |
| 0x10 | STATUS | R | [0] frame error (sticky, write 1 to clear), [1] overflow in the last frame, [31:16] objects in the last frame |
| 0x14 | FRAMES | R | frames completed since reset |
| 0x18 | CYCLES | R | clock cycles of the last frame, from its first pixel to its closing word |
| 0x1C | ID | R | `0x4F424A44` ("OBJD") |
| 0x20 | VERSION | R | `0x00000100` (0.1.0) |
| 0x24 | LABELS | R | provisional labels used in the last frame |

New settings take effect from the next frame (I6).

## 4. Technical architecture

### On the board

```mermaid
flowchart LR
    PS["Zynq PS<br/>ARM + DDR"] -->|"M_AXI_GP0<br/>AXI4-Lite"| DET["detector_0<br/>object_detector_axi"]
    PS -->|"M_AXI_GP0"| DMA["axi_dma_0"]
    DMA -->|"MM2S, 32-bit pixels"| DET
    DET -->|"S2MM, 64-bit results"| DMA
    DMA <-->|"S_AXI_HP0"| PS
```

- The Zynq settings are those of the official PYNQ-Z1 base overlay (`scripts/vivado/pynq_z1_ps7.tcl`), with one 100 MHz fabric clock.
- The AXI DMA reads the pixels from DDR and writes the result words back. Its interrupts are not connected: the PYNQ driver polls.
- Address map: `axi_dma_0` at `0x4000_0000`, `detector_0` at `0x4001_0000`.
- The driver (`pynq/object_detector.py`) checks the `ID` register, writes the settings, starts both DMA channels and decodes the result words.

### On a PC

`scripts/run.py` replaces the board with a simulation: it packs the pixels as the DMA would, runs the system testbench through `model/hwsim.py` and decodes the result words. Testbenches read their input from a text file (`<hex> <tlast>` per line) and write the output stream in the same format, with optional random pauses on both sides. Build files go to `build/<simulator>/`.

## 5. Test strategy

| Level | What is checked | Tools |
|---|---|---|
| Reference model | PR1, PR2, PR4, PR8 and PR10 against Pillow, SciPy and plain re-implementations; stream format round trip | `pytest`, no simulator |
| Each stage | Every stage against the model, with random pauses on both streams (I5), `tlast` on the last pixel | `pytest` + Icarus or xsim |
| Labeller | Corner cases (empty, full, borders, spiral, combs, 1023 and 1024 labels), 400 random images, settings changed between frames, cycle budget (I1–I4, PR10) | same |
| Whole design | The 8 photos with their expected counts, all input sizes, back-to-back frames, misplaced `tlast`, register values | same |
| Implemented design | The post-implementation netlist through the system tests | xsim |

A test that would pass on a broken design proves nothing: deliberate bugs are put into copies of the RTL to check that the tests catch them (`verification.md`).

## 6. Decisions

| Topic | Decision |
|---|---|
| Language | Verilog-2001, no vendor IP in the detector (NFR1) |
| Grey | Pillow's integer formula, three multipliers (PR1) |
| Downscale | Block mean with rounding, run-time factor 1, 2, 4 or 8 (PR2, Q2) |
| Median | Threshold then 3 x 3 majority (PR4, Q3) |
| Labelling | Single pass, at most one merge per pixel, union-find with `parent[i] <= i` (Q1) |
| Label width | 10 bits, 1023 provisional labels (PR10, Q5) |
| Frames | Counted by pixels; `tlast` checked, not needed |
| Clock | 100 MHz, the PYNQ-Z1 fabric clock (NFR2) |
| Simulators | Icarus Verilog by default, Vivado xsim optional (NFR5) |
| Board | Zynq PS + AXI DMA + detector; driver polls the DMA |
