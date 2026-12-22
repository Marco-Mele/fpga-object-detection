# Changelog

All notable changes to this project are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the project follows [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.1.0] - 2026-12-23

First public version. The whole image processing now runs in the FPGA design;
Python only loads the picture, sends the pixels and draws the boxes.

### Added
- `rgb_to_gray`: RGB to grey with Pillow's integer formula.
- `box_downscale`: F x F block mean (F = 1, 2, 4, 8) to 128 x 128, chosen at run time.
- `threshold`: configurable threshold, sampled once per frame.
- `majority3x3`: 3x3 majority filter with edge replication, equal to a 3x3
  median followed by the threshold.
- `ccl_bbox`: single-pass 8-connected labelling with merges, bounding boxes,
  minimum-size filter, object count, overflow flag and a closing word that is
  always sent.
- `object_detector` (whole pipeline) and `object_detector_axi` (AXI4-Lite
  registers, AXI4-Stream in and out).
- Python reference model built on Pillow and SciPy, simulator runner for
  Icarus Verilog and Vivado xsim, pytest suite, GitHub Actions workflow.
- Vivado scripts: out-of-context implementation with reports and a
  post-implementation netlist, and a complete PYNQ-Z1 design (Zynq PS + AXI DMA)
  up to the bitstream, with a PYNQ driver (not tested on a board).
- Documentation in `doc/`: requirements, design, labelling algorithm,
  guidelines, analysis of the university version and verification notes.
- OpenSpec specifications: the behaviour of the university version as the
  baseline, and the changes `reference-model`, `fpga-pipeline` and
  `pynq-z1-build` that led to this version.

### Changed (compared with the university version)
- Grey conversion, downscaling, median filter, threshold, label merging,
  boxes, size filter and counting moved from Python to the FPGA.
- Lanczos resampling replaced by an 8 x 8 block mean: same object counts on
  the photos, boxes differ by at most one pixel.
- Icarus Verilog is the default simulator; Vivado is optional and found
  through environment variables or arguments, no longer at a fixed path.
- Results go to `results/`, and no window opens unless `--show` is given.

### Fixed (compared with the university version)
- The testbench sent the first pixel twice, shifting the whole label map by
  one pixel and losing the last pixel.
- The labeller no longer depends on Python: the old flow merged every pair of
  touching labels in Python, so the hardware labels were not really used.
