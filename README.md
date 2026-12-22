# FPGA Object Detection

A Verilog design for the PYNQ-Z1 board (Zynq-7020) that finds the bright objects on a dark background in a photo, draws a box around each one and counts them. Grey conversion, downscaling, filtering, threshold, connected component labelling, boxes, size filter and count all run in the FPGA; Python only reads the picture, sends the pixels and draws the boxes it gets back.

![Photos before and after detection](doc/images/before_after.png)

> **Status:** verified in simulation only. Every module and the whole design are checked against a reference model built on Pillow and SciPy, with Icarus Verilog and with the Vivado simulator; the design meets timing at 100 MHz after implementation in Vivado 2024.1. A complete PYNQ-Z1 bitstream is built by a script, but **nothing has run on a real board yet** ([verification](doc/verification.md)).

The project started as a university assignment, where the FPGA only labelled the pixels and Python did the rest ([analysis](doc/original-analysis.md)). It was rewritten from there with OpenSpec: the specs of the university version and the changes that turned it into this design are in [`openspec/`](openspec/).

## Requirements

- **Python 3.12** or later: `pip install -r requirements.txt` (NumPy, Pillow, SciPy, pytest).
- **[Icarus Verilog](https://steveicarus.github.io/iverilog/) 12**, on `PATH` or in the folder given by `ICARUS_BIN`. On Ubuntu: `sudo apt install iverilog`.
- Optional: **Vivado 2024.1** for its simulator, the implementation and the bitstream (the free edition supports the Zynq-7020). It is found through `XILINX_VIVADO`, `VIVADO_DIR` or `--vivado-dir`.
- Optional: **Node.js**, only to check the specs: `npm install`, then `npx openspec validate --all --strict`.

## Run

```
python scripts/run.py images/lemons.png
python scripts/run.py images/*.png --check
python scripts/run.py my_photo.jpg --threshold 100 --min-size 8 8 --show
python scripts/run.py images/eggs.png --sim vivado --vivado-dir C:/Xilinx/Vivado/2024.1
```

The script sends the pixels to the simulated design, prints the boxes and the count, and writes the pictures with the boxes to `results/`. `--check` compares every result with the reference model, `--sim model` runs only the model, `--show` opens the pictures (nothing opens without it). Square pictures of 128, 256, 512 or 1024 pixels are sent as they are; other sizes are stretched first. New test pictures: `python scripts/generate_image.py test.png`.

## Test

```
pytest
pytest --sim vivado --vivado-dir=C:/Xilinx/Vivado/2024.1
```

41 tests, about ten minutes with Icarus. Write `--vivado-dir=` with the equals sign: with a space, pytest takes the folder for a test path. GitHub Actions runs the tests and validates the specs on every push to `main`.

## Vivado and PYNQ-Z1

```
mkdir build
cd build
vivado -mode batch -nojournal -nolog -source ../scripts/vivado/implement_ooc.tcl
vivado -mode batch -nojournal -nolog -source ../scripts/vivado/build_pynq_z1.tcl
```

The first script implements the detector alone and writes the reports and a post-implementation netlist to `build/vivado_ooc/`; the netlist can go through the system tests:

```
pytest tests/test_system.py --sim vivado --netlist=build/vivado_ooc/object_detector_axi_funcsim.v -k "not photos"
```

The second builds the complete board design (Zynq PS, AXI DMA, detector) and writes `object_detector.bit` and `object_detector.hwh` to `build/pynq_z1/`. [`pynq/object_detector.py`](pynq/object_detector.py) is the driver for the board; like the bitstream, it has not been tried on hardware.

## Results

The eight photos in [`images/`](images/) (1024 x 1024, default settings, complete design simulated with Icarus Verilog 12):

| Photo | Objects found | Expected | Provisional labels | Clock cycles |
|---|---|---|---|---|
| `banana_and_squares.png` | 3 | 3 | 7 | 1,048,742 |
| `circles.png` | 3 | 3 | 12 | 1,048,762 |
| `eggs.png` | 3 | 3 | 8 | 1,048,746 |
| `fifteen_circles.png` | 15 | 15 | 15 | 1,048,774 |
| `garlic_and_banana.png` | 4 | 4 | 7 | 1,048,742 |
| `lemons.png` | 3 | 3 | 11 | 1,048,758 |
| `mixed_shapes.png` | 4 | 4 | 7 | 1,048,742 |
| `toys.png` | 3 | 3 | 3 | 1,048,726 |

Every box is identical to the reference model. One pixel enters per clock cycle, so a 1024 x 1024 photo takes 1,048,576 cycles plus a short tail: 10.5 ms at 100 MHz.

Vivado 2024.1, `xc7z020clg400-1`, 100 MHz, after place and route:

| | Detector alone | Complete PYNQ-Z1 design | Available |
|---|---|---|---|
| LUTs | 2,929 (5.5%) | 5,684 (10.7%) | 53,200 |
| of which distributed RAM | 1,948 | 1,966 | 17,400 |
| Flip-flops | 672 (0.6%) | 4,413 (4.1%) | 106,400 |
| Block RAM (36 Kb tiles) | 0.5 | 3.5 | 140 |
| DSP slices | 3 | 3 | 220 |
| Worst setup slack | +0.490 ns | +0.454 ns | |
| Worst hold slack | +0.080 ns | +0.019 ns | |

Both runs report *All user specified timing constraints are met*. Most of the detector is the labeller's two tables in distributed RAM. Per-module numbers and how every result was obtained: [doc/verification.md](doc/verification.md).

## Limits

Objects must be brighter than the background, with one threshold for the whole picture; touching objects count as one; boxes are accurate to one block of the input (8 pixels on a 1024 x 1024 photo); at most 1023 provisional labels per frame, beyond which the frame is flagged as not valid. Details in [doc/requirements.md](doc/requirements.md) §7.

## Where to find things

- `doc/`: requirements, design, labelling algorithm, guidelines, analysis of the university version, verification (**read before changing the code**)
- `openspec/`: specifications: the current behaviour in `specs/`, the changes in `changes/archive/`
- `rtl/`: Verilog design, one module per file
- `tb/`: testbenches and stream drivers
- `model/`: reference model, test pictures, simulator runner
- `tests/`: pytest suite
- `scripts/`: `run.py`, `generate_image.py`, Vivado scripts
- `pynq/`: board driver (not tested on a board)
- `images/`: test photos

## Authors and license

Alessia Lodi and Marco Melegatti. Released under the [MIT License](LICENSE). [`scripts/vivado/pynq_z1_ps7.tcl`](scripts/vivado/pynq_z1_ps7.tcl) contains the Zynq settings of the PYNQ-Z1 base overlay from [Xilinx/PYNQ](https://github.com/Xilinx/PYNQ), under the BSD 3-Clause License stated in that file.
