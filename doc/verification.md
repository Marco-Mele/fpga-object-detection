# Verification

What was checked, how and with which tool. Everything here was done in
simulation or with Vivado reports: **nothing has been run on a board.**

Tools: Icarus Verilog 12.0, Vivado 2024.1 (xsim, synthesis, implementation),
Python 3 with NumPy, Pillow and SciPy.

## 1. Facts taken over from the university version

The university version (`original-analysis.md`) was re-checked before anything
was reused.

| Claim | How it was checked | Result |
|---|---|---|
| K1: the old testbench sends the first pixel twice | Old core simulated with object pixels at indices 0, 5 and 200 | Confirmed: the labels came out at 0, 1, 6 and 201, so the map is shifted by one pixel |
| K2: the old Python flow makes the hardware labels useless | Read `run_pipeline.py` | Confirmed: it merges every pair of 8-adjacent non-zero labels, so the result depends only on the mask |
| K8: the old "full hardware" core reads the north-east neighbour one cycle late | Old core simulated on the 3 x 3 case below | Confirmed: one object is reported as two. The old core was not reused |
| PR4: median 3 x 3 then threshold = threshold then 3 x 3 majority | 200 random images against Pillow `MedianFilter(3)`, edges included; also a test in the suite | Confirmed, bit for bit |
| PR1: Pillow grey formula `(19595 R + 38470 G + 7471 B + 32768) >> 16` | All 2^24 colours against `Image.convert("L")` | Exact, 0 differences |
| PR2: Pillow `reduce(F)` is the block mean rounded half up | F = 2, 4, 8 on random images | Exact: `(sum + F*F/2) // (F*F)` |
| PR8: `scipy.ndimage.label` numbers objects in raster order of their first pixel | Random images | Confirmed: the hardware uses the same order |
| Q2: an 8 x 8 mean gives the same results as the old Lanczos resize | The 8 photos in `images/` | Same object count on every photo; boxes differ by one pixel at most |

```
..#
.##
#.#
```

## 2. Automated tests (`pytest`)

Every RTL test compares the simulator output with the Python reference model
(`model/reference.py`), word for word. The reference uses Pillow and SciPy,
not a copy of the hardware algorithm.

| File | Tests | What it covers |
|---|---|---|
| `test_model.py` | 8 | The reference model itself: grey formula, block mean, median/majority equivalence, SciPy order, label counting, stream encoding |
| `test_units.py` | 14 | Each stage on its own (grey, downscale at all 4 factors, threshold, majority), with and without random pauses on input and output |
| `test_ccl.py` | 13 | Labeller: 24 corner cases (empty, full, single pixels in every corner, borders, the minimal north-east case, spiral, combs, checkerboards, staircase, nested shapes, 1023 and 1024 labels, 4096-label overflow) with two size filters; 400 random images (300 with shapes, 100 with blobs) in batches of 100 frames without reset; random pauses; size filter changed between frames; cycle budget on noise |
| `test_system.py` | 6 | Whole design with AXI4-Lite registers: the 8 photos (expected counts and register values), all input sizes with different settings and random pauses, back-to-back frames, misplaced `tlast` |

Result on the final sources: 41 of 41 tests pass with Icarus Verilog 12
(about 12 minutes) and 41 of 41 with Vivado 2024.1 xsim (about 8 minutes).

Run with Icarus (default) or with Vivado's simulator:

```
pytest
pytest --sim vivado --vivado-dir=C:/Xilinx/Vivado/2024.1
```

`tlast` is checked on every result stream: exactly one closing word per
frame, always last, also for an empty picture.

### Mutation checks

To make sure the tests can fail, deliberate bugs were put into copies of the
RTL, one at a time. Each one was caught:

- majority filter without top-edge replication;
- downscale without rounding;
- threshold read on every pixel instead of once per frame;
- labeller that never merges;
- labeller that treats every label as a root while merging;
- labeller that ignores the north-west neighbour.

### Specs

`npx openspec validate --all --strict` checks the specs in `openspec/specs/`
and any change still open, `npx openspec validate --archived --strict` the
archived changes; the GitHub Actions workflow runs the first next to the
tests. Each task in a change names the test or command that verified it.

## 3. Vivado

Vivado 2024.1, `xc7z020clg400-1`, 100 MHz clock. The numbers in the README
are copied from the reports written by the scripts in `scripts/vivado/`.

- `implement_ooc.tcl`: synthesis and implementation of `object_detector_axi`
  alone (out of context), then utilisation, timing and DRC reports and a
  post-implementation functional netlist. Timing met (WNS +0.490 ns,
  WHS +0.080 ns). The DRC report only has advisories about the pipelining of
  the three grey-conversion multipliers (DPIP-1, DPOP-1).
- Resources inside the detector, from the hierarchical utilisation report of
  the same run:

  | Module | LUTs | of which RAM / shift registers | Flip-flops | Other |
  |---|---|---|---|---|
  | `ccl_bbox` | 2,651 | 1,920 | 361 | 1 x 18 Kb block RAM (line buffer) |
  | `box_downscale` | 109 | 28 | 46 | |
  | `majority3x3` | 46 | 8 | 28 | |
  | `threshold` | 12 | | 11 | |
  | `rgb_to_gray` | 3 | | 10 | 3 DSP slices |
  | registers, counters, `tlast` check | 110 | | 216 | |

- Post-implementation netlist in xsim, with the system testbench: the five
  system tests other than the photo test pass (31 minutes: a gate-level
  netlist runs at a few thousand cycles per second), and one photo,
  `fifteen_circles.png`, gives the same 15 boxes as the reference model in
  1,048,774 cycles, exactly as the RTL.
- `build_pynq_z1.tcl`: complete PYNQ-Z1 design (Zynq PS with the settings of
  the PYNQ-Z1 base overlay, AXI DMA, detector) up to the bitstream. Timing met
  (WNS +0.454 ns, WHS +0.019 ns). In this design the detector takes 2,926
  LUTs and 672 flip-flops; the rest is the AXI DMA (1,615 LUTs) and the AXI
  interconnects. The remaining warnings come from the Xilinx IP (AXI DMA
  constraints, AXI interconnect FIFOs), not from the detector.
  The hardware handoff file names the blocks `axi_dma_0` and `detector_0`, as
  the PYNQ driver expects.

Problems found on the way and fixed:

- The first implementation missed 100 MHz by 2 ns. The labeller was
  restructured (memory reads start from registers, the box update is its own
  pipeline stage, merges and the final scans take two cycles per step) and the
  grey conversion got a second pipeline stage.
- Synthesis built the labeller's line buffer from 1,280 flip-flops because it
  was also read at a constant address; that value is now kept in a register,
  and the buffer became one block RAM.
- The netlist needs the reset held longer than the 100 ns global set/reset of
  the Xilinx primitives, otherwise the first AXI4-Lite read is lost: the system
  testbench now holds it for 20 cycles.
- On Windows, creating the block design right after adding the RTL sources
  made Vivado fail at random while reading its own scripts. The script now
  creates the block design first and keeps all its variables inside a
  procedure.

## 4. Not verified

- Anything on a real board: the PYNQ-Z1 bitstream, the DMA transfers and the
  driver in `pynq/` have never run on hardware.
- Power consumption.
- Real throughput with the DMA: the cycle counts are from simulation.
