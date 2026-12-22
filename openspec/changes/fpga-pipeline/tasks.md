# Tasks

## 1. Pixel stages

- [x] 1.1 Create the stream drivers `tb/axis_source.v` and `tb/axis_sink.v` (input and output files, random pauses, timeout); verify that they compile with `iverilog -g2005 -Wall` (`detector-interface`, `simulation-flow`: Simulation timeout)
- [x] 1.2 Create `rtl/rgb_to_gray.v` and its testbench; verify with `test_rgb_to_gray` at three pause settings, primary colours and grey levels included (`binary-image`: Grey conversion)
- [x] 1.3 Create `rtl/box_downscale.v` and its testbench; verify with `test_box_downscale_all_scales` on frames of 128, 1024, 256, 512 and 128 pixels in one run (`binary-image`: Working resolution in the detector)
- [x] 1.4 Create `rtl/threshold.v` and its testbench; verify with `test_threshold`, thresholds changed as soon as a frame ends (`binary-image`: Threshold; `detector-interface`: Settings apply from the next frame)
- [x] 1.5 Create `rtl/majority3x3.v` and its testbench; verify with `test_majority3x3`, edges included (`binary-image`: Noise filter)

## 2. Labeller

- [ ] 2.1 Create `rtl/ccl_bbox.v` (labelling, merges, boxes, resolve, output, overflow) and its testbench; verify with `test_corner_cases` and `test_minimal_ne_case_box` (`component-labelling`: Objects found in the detector, Label capacity; `design-verification`: Labeller corner cases)
- [ ] 2.2 Verify with `test_random_images` (400 pictures) and `test_random_pauses` (`design-verification`: Word-for-word comparison, Random pauses)
- [ ] 2.3 Verify with `test_size_filter_changes_between_frames` and `test_noise_and_performance` (`object-boxes`: Size filter; `component-labelling`: One pixel per clock)

## 3. Whole design

- [ ] 3.1 Create `rtl/object_detector.v` (the five stages, `tlast` check) and `rtl/object_detector_axi.v` (registers), and the system testbench; verify with `test_photos` (`object-boxes`: Count; `detector-interface`: Control registers, Status after each frame)
- [ ] 3.2 Verify with `test_all_sizes_and_settings`, `test_back_to_back_frames` and `test_frame_error_flag` (`detector-interface`: Pixel stream, Frame end check, Settings apply from the next frame; `design-verification`: Whole design)

## 4. Host

- [ ] 4.1 Create `scripts/run.py` (picture checks, stretch, packing, simulation, decoding, report, pictures in `results/`, `--check`, `--show`, `--sim model`); verify with `python scripts/run.py images/*.png --check` (exit code 0, expected counts) and with a missing picture (exit code 2) (`picture-input`, `result-output`, `simulation-flow`)
- [ ] 4.2 Remove `run_pipeline.py`, `rtl/ccl_core.v` and `tb/ccl_tb.v`; verify with `git grep -n "ccl_core\|run_pipeline" -- rtl tb scripts model tests` (no result expected)
- [ ] 4.3 Add the GitHub Actions workflow (Icarus Verilog, pytest, one photo with `--check`, `openspec validate --all --strict`); verify that the same commands pass locally

## 5. Integration check

- [ ] 5.1 Run `pytest` with Icarus Verilog and `pytest --sim vivado --vivado-dir=<folder>` with Vivado, and verify that all 41 tests pass with both
