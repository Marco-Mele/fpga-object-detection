# Proposal

## Why

In the university version the FPGA does one step out of nine: it gives every pixel a provisional label, and Python does everything else, including the merge of equivalent labels that makes the hardware labels useless (K2, K5). The testbench sends the first pixel twice (K1), the flow needs Vivado at a fixed path (K3) and opens windows (K4). With the reference model of `reference-model` in place, every step can now move into the FPGA and be checked bit for bit (FR1, NFR4).

## What Changes

- New Verilog modules, one per step: grey conversion (PR1), block-mean downscale (PR2), threshold (PR3), 3 x 3 majority (PR4), single-pass labeller with merges, boxes, size filter, count and overflow flag (PR5–PR10), the whole pipeline, and AXI4-Lite registers around it.
- The host sends RGB pixels and receives one word per object plus a closing word; it no longer converts, resizes, filters, thresholds, merges or counts.
- **BREAKING:** the Lanczos resize to 128 x 128 is replaced by an F x F block mean in the detector (Q2): same counts on the photos, boxes may move by one pixel. Inputs must be square with a side of 128, 256, 512 or 1024 pixels; the host stretches other pictures.
- **BREAKING:** `run_pipeline.py`, `rtl/ccl_core.v` and `tb/ccl_tb.v` are removed; `scripts/run.py` replaces them. Results go to `results/<name>_detected.png`, drawn on the original picture.
- Threshold and minimum box size become settings (default 128 and 5 x 5), applied from the next frame.
- Icarus Verilog by default, Vivado optional and found without paths in the code (K3); no window unless `--show` (K4); `--check` compares with the reference model.
- RTL tests for every module and for the whole design, with random pauses on both streams.
- **Out of scope:** implementation, bitstream and board driver (`pynq-z1-build`).

## Capabilities

### New Capabilities
- `detector-interface`: pixel stream in, result stream out, frame end check and control registers of the detector.

### Modified Capabilities
- `picture-input`: one or more pictures, sizes 128 to 1024 sent unchanged, other sizes stretched; the scaling to 128 x 128 leaves the host.
- `binary-image`: grey, downscale, threshold and filter in the detector; block mean instead of Lanczos; threshold as a setting.
- `component-labelling`: whole objects found in the detector in one pass; label capacity and throughput.
- `object-boxes`: boxes, size filter, numbering and count in the detector; minimum size as a setting.
- `result-output`: report, pictures in `results/`, no window unless asked, check against the model.
- `simulation-flow`: simulator choice without paths, build files in `build/`, strict result stream check.
- `design-verification`: word-for-word RTL tests, random pauses, labeller corner cases, whole design on the photos.

## Impact

- New `rtl/` modules (`rgb_to_gray`, `box_downscale`, `threshold`, `majority3x3`, `ccl_bbox`, `object_detector`, `object_detector_axi`), testbenches in `tb/`, `tests/test_units.py`, `tests/test_ccl.py`, `tests/test_system.py`, `scripts/run.py`.
- Removed: `run_pipeline.py`, `rtl/ccl_core.v`, `tb/ccl_tb.v`.
- No new dependencies. A GitHub Actions workflow runs the tests.
