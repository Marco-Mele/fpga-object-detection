# Proposal

## Why

The university version has no automated tests: correctness was judged by looking at the pictures with the boxes, and that hid two serious problems, the testbench that sends the first pixel twice (K1) and the hardware labels that Python makes useless (K2). Before any processing step moves into the FPGA there must be a bit-exact expected result for every rule (PR1–PR10) and a way to run testbenches from pytest with a free simulator (K6, NFR4, NFR5). The test picture generator is rebuilt on the same model, so that every generated picture comes with the number of objects it should give.

## What Changes

- New reference model of the whole target pipeline (PR1–PR10), built step by step on Pillow and SciPy instead of a copy of the hardware algorithm, including the decisions Q2 (block mean) and Q3 (majority instead of a sorted median).
- Encoding and strict decoding of the result stream of `design.md` §3.
- Simulator runner for the future testbenches: Icarus Verilog by default, Vivado xsim on request, both found without paths in the code.
- pytest suite for the model, which needs no simulator.
- The eight photos move to `images/` with English names; their expected counts become test data.
- **BREAKING** for the generator: new kinds of pictures (shapes, blobs, coloured noise), sizes from 128 to 1024, a seed, the expected count printed, the output path required, and no window unless `--show` (K4).
- **Out of scope:** any change to the detection flow (`run_pipeline.py`, `ccl_core.v`): it keeps working as before. The hardware modules come with `fpga-pipeline`.

## Capabilities

### New Capabilities
- `design-verification`: reference model, its own checks, test photos with expected counts and the choice of simulator for the RTL tests (NFR4, NFR5, K6).

### Modified Capabilities
- `test-image-generation`: new kinds of pictures, sizes, seed, expected count, required output path, no window unless asked (UC4, K4).

## Impact

- New `model/` (`reference.py`, `images.py`, `hwsim.py`), `tests/` (`conftest.py`, `test_model.py`), `requirements.txt`, `pytest.ini`.
- `lavori/*.png` renamed to `images/*.png` (same files).
- `generate_image.py` replaced by `scripts/generate_image.py`.
- New dependencies: NumPy, Pillow, SciPy, pytest (already used by the university scripts, except SciPy and pytest).
