# Design

## Context

After `reference-model` the repository has the reference model, the simulator runner and the test photos, next to the unchanged university flow. This change builds the detector of `doc/design.md` §1–§3 and replaces the university flow with it. Motivation is in `proposal.md`; the requirements are in the delta specs.

## Goals / Non-Goals

**Goals:**
- Every module is checked on its own against the model before it is chained to the others.
- The labeller needs no frame memory and no second pass.
- The host is reduced to FR1: read, stretch if needed, send, receive, draw.

**Non-Goals:**
- Synthesis, implementation and the board (`pynq-z1-build`). The RTL is written for 100 MHz on the Zynq-7020, but no number is claimed until a tool has measured it (NFR7).

## Decisions

- **Majority instead of a median sorting network (Q3).** On a binary image the 3 x 3 median before the threshold equals the 3 x 3 majority after it, so the filter needs two rows of 1-bit pixels instead of two rows of bytes and a sorting network. The equivalence is proven by `test_majority_equals_median_then_threshold`.
- **Block mean with one accumulator per column (Q2).** For F x F blocks the downscale adds each input pixel to the accumulator of its output column and emits `(sum + F²/2) / F²` on the last row of the block. 14 bits are enough (64 x 255 = 16,320). The division is a shift. Alternative rejected: Lanczos, which needs floating point or wide multipliers.
- **Single-pass labelling with at most one merge per pixel (Q1).** Neighbour priority N, NE, W, NW; a merge only when N is clear, NE is set and W or NW is set with a different label (`doc/ccl-algorithm.md` §3). The input pauses during a merge. Alternative rejected: two passes over a stored 128 x 128 label image, which doubles the time and needs a frame memory.
- **Union-find with `parent[i] <= i` and a backward resolve pass (I1, I2).** Linking the larger root to the smaller keeps I1, so one pass from the highest label to the lowest folds every box into its root, and listing roots by label gives the raster order of PR8 for free.
- **Ten-bit labels (Q5).** 1023 provisional labels: the parent and box tables fit in distributed RAM; the photos need at most 15. Running out sets the overflow flag; the frame still ends with its closing word (PR10).
- **Timing built into the structure.** Every memory read starts from a register, the north-east label is read one pixel in advance, the box update is its own pipeline stage, and merges and the end-of-frame scans take two cycles per step, so no path crosses a memory read and a comparison in the same cycle.
- **Frames counted, not marked.** Each stage counts pixels; input `tlast` is only checked, and a misplaced one sets a sticky status bit. A host that forgets `tlast` still gets correct results.
- **Settings sampled once per frame (I6).** Threshold, scale and minimum size are copied at the first pixel of a frame by the stage that uses them, so register writes during a frame never mix settings.
- **Result words of 64 bits.** One word per object and a closing word with marker `0xFF`, overflow, labels used and count: a DMA can receive a whole frame in one transfer and the host can check the stream strictly (I3, I4).
- **Host as a thin layer.** `scripts/run.py` packs pixels as `0x00RRGGBB` words, writes one settings line per frame, runs `tb_object_detector` through `model/hwsim.py`, decodes with `reference.decode_results` and draws. The stretch of unsupported sizes uses Lanczos: it happens before the detector and is not one of its rules.

## Risks / Trade-offs

- [Block mean instead of Lanczos changes the boxes] → measured on the eight photos: same counts, boxes differ by one pixel at most; recorded in `doc/original-analysis.md` §5.
- [Pictures with more than 1023 provisional labels] → flagged as overflow, never silently wrong; the host prints a warning.
- [The pipeline reset bit of `CONTROL` is not exercised by the tests] → it is combined with `aresetn` into the pipeline reset and does not touch the registers; to be tested before the board is used.
- [Gate-level behaviour can differ from the RTL] → checked on the post-implementation netlist in `pynq-z1-build`.
