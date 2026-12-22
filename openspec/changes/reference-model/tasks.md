# Tasks

## 1. Reference model

- [x] 1.1 Create `model/reference.py` with grey conversion, block mean and threshold on Pillow; verify with `test_gray_formula_matches_pillow`, `test_gray_keeps_grey_pixels` and `test_downscale_is_rounded_block_mean` (`design-verification`: Reference model)
- [x] 1.2 Add the 3 x 3 majority and the median route; verify with `test_majority_equals_median_then_threshold` on 200 pictures (`design-verification`: Reference model, Q3)
- [x] 1.3 Add `find_objects` on `scipy.ndimage` (8-connected, boxes, size filter) and `provisional_labels`; verify with `test_scipy_numbers_components_in_raster_order` and `test_provisional_label_count` (`design-verification`: Reference model, Provisional label count)
- [x] 1.4 Add `encode_result` and the strict `decode_results`; verify with `test_stream_round_trip` and a closing word without `tlast` that raises `StreamError` (`design-verification`: Result stream format)

## 2. Test pictures and photos

- [x] 2.1 Create `model/images.py` (random shapes, blobs, noise, corner cases, colour pictures); verify that `python -c "from model import images"` imports without a simulator
- [x] 2.2 Rename `lavori/*.png` to `images/*.png` with English names and put the expected counts in `tests/conftest.py`; verify with `test_median_route_equals_pipeline_on_photo` on the eight photos (`design-verification`: Test photos, Same result as the university order of operations)

## 3. Simulator runner

- [x] 3.1 Create `model/hwsim.py` (Icarus by default, xsim on request, tools from `PATH`, `ICARUS_BIN`, `XILINX_VIVADO`, `VIVADO_DIR` or an argument) and the `--sim`/`--vivado-dir` options in `tests/conftest.py`; verify that `pytest` passes on a machine with no simulator, since the model tests need none (`design-verification`: Simulator for the tests)
- [x] 3.2 Add `requirements.txt` and `pytest.ini`; verify that `pip install -r requirements.txt` and `pytest` pass on a clean environment (8 tests)

## 4. Test picture generator

- [ ] 4.1 Replace `generate_image.py` with `scripts/generate_image.py` on top of `model/images.py`; verify that `python scripts/generate_image.py t.png` prints the expected count, opens no window, and that `--kind blobs --size 512 --seed 4` gives the same file twice (`test-image-generation`: all requirements)

## 5. Integration check

- [ ] 5.1 Run `pytest` and verify that the 8 model tests pass and the university flow (`run_pipeline.py`) is untouched
