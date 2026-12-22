# Analysis of the university version

> The starting point of this project (brownfield). It describes the version delivered for the university course, what it does, the problems found in it and what is kept. Its behaviour is the baseline in `openspec/specs/`; the changes in `openspec/changes/` start from here.

## 1. What was delivered

The delivered version is four files and a folder of photos:

| File | What it does |
|---|---|
| `rtl/ccl_core.v` | Verilog: gives every pixel of a 128 x 128 binary image a provisional label |
| `tb/ccl_tb.v` | Verilog testbench: reads `input.hex`, drives the core, writes `output.txt` |
| `run_pipeline.py` | Python: prepares the image, runs the Vivado simulator, merges the labels, draws the boxes |
| `generate_image.py` | Python: random test image with 2 to 5 white shapes |
| `lavori/*.png` | Eight 1024 x 1024 photos of objects on a dark background |

```mermaid
flowchart TD
    IMG(["photo"]) --> GRAY["Python: grey (Pillow)"]
    GRAY --> RES["Python: resize to 128 x 128 (Lanczos)"]
    RES --> MED["Python: 3 x 3 median"]
    MED --> THR["Python: threshold 128"]
    THR --> HEX["Python: write sim/input.hex"]
    HEX --> SIM["Vivado xsim: ccl_core gives every pixel a provisional label"]
    SIM --> TXT["sim/output.txt: 16,384 labels"]
    TXT --> UF["Python: merge the labels of touching pixels (union-find)"]
    UF --> BOX["Python: boxes, 5 x 5 filter, count"]
    BOX --> OUT(["validated_&lt;name&gt;.png, opened on screen"])
```

## 2. What runs where

| Step | Where |
|---|---|
| Read the picture | Python |
| Grey conversion | Python (Pillow `convert("L")`) |
| Resize to 128 x 128 | Python (Lanczos) |
| 3 x 3 median filter | Python (Pillow `MedianFilter(3)`) |
| Threshold at 128 | Python |
| Provisional labels | **FPGA** (simulated) |
| Merge equivalent labels | Python |
| Bounding boxes, 5 x 5 filter, count | Python |
| Draw and show the result | Python |

The FPGA does one step out of nine.

## 3. The labelling core

`ccl_core` receives one bit per pixel on an AXI4-Stream input (`tuser` on the first pixel of the frame, `tlast` at the end of every row) and returns a 16-bit label per pixel, in the same order, after two register stages. A pixel gets 0 if it is background, otherwise the smallest label among its west, north-west, north and north-east neighbours, or a new label when none of them is labelled. The previous row is kept in a shift register of 126 labels.

When two labelled regions meet (a U shape, for example), the core keeps both labels: it has no table of equivalent labels. The equivalences are resolved later, in Python.

## 4. Problems found

Every problem below was checked by reading the code or by simulating it, as stated.

| ID | Problem | How it was checked | Effect |
|---|---|---|---|
| K1 | The testbench sends the first pixel twice | Core simulated with object pixels at indices 0, 5 and 200: the labels come out at 0, 1, 6 and 201 | The whole label map is shifted by one pixel and the last pixel is lost |
| K2 | The hardware labels are not really used | Read `run_pipeline.py`: it merges every pair of 8-adjacent non-zero labels | The result depends only on the binary image: any labelling, even a wrong one, gives the same boxes. The FPGA does not do the labelling, Python does |
| K3 | The Vivado path is written in the code | `VIVADO_BIN_DIR = r"C:\Xilinx\Vivado\2024.1\bin"` | The flow runs only on a machine with Vivado in that folder; no free simulator |
| K4 | Windows open on their own | `os.startfile` at the end of both scripts | Cannot run unattended (tests, continuous integration) |
| K5 | All the image processing is in Python | Section 2 | The goal of the course (processing in the FPGA) is met only for one step. Lanczos resampling is floating point and hard to build in hardware; threshold and minimum size are fixed (128, 5 x 5) |
| K6 | No automated tests | No test files | Correctness was judged by looking at the pictures, which hid K1 and K2 |
| K7 | Outputs are mixed with the sources | `validated_*.png` in the working folder, Vivado logs in `sim/` | Generated files can end up committed |
| K8 | A "full hardware" core kept as a backup (not delivered) reads the north-east neighbour one cycle late | Simulated on the minimal case below | One object is reported as two. That core is not reused |

The minimal case of K8 (`#` = object pixel), one object:

```
..#
.##
#.#
```

## 5. What is kept

- The **eight photos** and the number of objects a person counts in each (`requirements.md` §4, PR9).
- The **8-connectivity**, the **128 x 128 working resolution**, the **threshold of 128** and the **5 x 5 minimum size**, now as default values.
- The **3 x 3 median before the threshold**, with the same result (PR4), computed in a way that suits hardware.
- The **streaming labeller with AXI4-Stream** and the **union-find with the smaller label as representative**, moved from Python into the FPGA.

The difference between the Lanczos resize and the new 8 x 8 block mean was measured on the eight photos: same number of objects on every photo, boxes that differ by one pixel at most.

## 6. From the analysis to the changes

| Change | Problems solved |
|---|---|
| `reference-model` | K6: reference model and tests before touching the design; K3 and K4 for the test picture generator |
| `fpga-pipeline` | K1, K2, K5: every step in the FPGA; K3, K4, K7 for the detection flow |
| `pynq-z1-build` | Bitstream for the real board, timing checked on the implemented design |

K8 needs no change: the backup core is not used.
