# Design

## Context

The repository holds only the university version (`doc/original-analysis.md`): no tests, no model, a generator that opens a window. This change adds the verification layer described in `doc/design.md` §5 and `doc/guidelines.md` §3 and §6. Motivation is in `proposal.md`.

## Goals / Non-Goals

**Goals:**
- One function per processing rule, each built on an independent implementation, so that a hardware bug cannot be copied into the expected result.
- The same runner and the same file format for every future testbench.

**Non-Goals:**
- Any hardware module, testbench or change to the detection flow (`fpga-pipeline`).

## Decisions

- **Independent libraries, not a re-implementation.** Grey: Pillow `convert("L")`; downscale: Pillow `reduce(F)`; components and boxes: `scipy.ndimage.label` and `find_objects` with an 8-connected structure. A hand-written labeller would share the mistakes of the hardware one. Alternative rejected: a Python copy of the single-pass algorithm, which would only prove that two copies agree.
- **Majority in the model, median as its check.** The model filters with a 3 x 3 majority after the threshold, as the hardware will (Q3), and a test proves it equal to Pillow's `MedianFilter(3)` before the threshold on 200 pictures, so the median of the university version stays the reference meaning of PR4.
- **The one hardware detail in the model is the label count.** Overflow (PR10) depends on how many provisional labels a raster-scan labeller opens, which no library computes. `provisional_labels` counts the object pixels with no object pixel among W, NW, N, NE, and a test checks it against a plain loop.
- **Strict decoder.** `decode_results` rejects unknown markers, reserved bits, a closing word without `tlast`, `tlast` on an object word, numbers out of order and a count that disagrees with the words received. Every RTL test will decode through it, so the format (I3, I4) is checked on every frame.
- **Runner with text files.** Testbenches read `<hex> <tlast>` lines and write the same format, plus register dumps on the console; `hwsim.simulate` hides Icarus and xsim behind one call. Tools come from `PATH`/`ICARUS_BIN` and `XILINX_VIVADO`/`VIVADO_DIR`/`--vivado-dir` (NFR5). Build files go to `build/<simulator>/` (K7).
- **Generator on top of the model.** `scripts/generate_image.py` draws masks with `model/images.py`, repeats every pixel to reach the requested size so that the downscale gives back the mask, and prints `reference.detect(...).count`.

## Risks / Trade-offs

- [Pillow could change its formulas in a future release] → `test_model.py` pins the formulas (PR1, PR2) with explicit arithmetic, so a change would fail a test instead of moving the reference silently.
- [The runner knows about testbenches that do not exist yet] → it only compiles a testbench when a test asks for it; until `fpga-pipeline` no test does.
