"""Checks of the reference model itself (no simulator needed)."""

import numpy as np
from PIL import Image, ImageFilter

from model import images
from model import reference as ref


def test_gray_formula_matches_pillow():
    rng = np.random.default_rng(1)
    rgb = rng.integers(0, 256, (256, 256, 3), dtype=np.uint8)
    r, g, b = (rgb[..., i].astype(np.uint32) for i in range(3))
    formula = (19595 * r + 38470 * g + 7471 * b + 32768) >> 16
    assert np.array_equal(ref.to_gray(rgb), formula)


def test_gray_keeps_grey_pixels():
    v = np.arange(256, dtype=np.uint8)
    rgb = np.stack([v, v, v], axis=-1)[None, :, :]
    assert np.array_equal(ref.to_gray(rgb)[0], v)


def test_downscale_is_rounded_block_mean():
    rng = np.random.default_rng(2)
    for s in range(4):
        f = 1 << s
        gray = rng.integers(0, 256, (128 * f, 128 * f), dtype=np.uint8)
        sums = gray.reshape(128, f, 128, f).astype(np.int64).sum(axis=(1, 3))
        expected = (sums + (f * f) // 2) // (f * f)
        assert np.array_equal(ref.downscale(gray, s), expected)


def test_majority_equals_median_then_threshold():
    rng = np.random.default_rng(3)
    for i in range(200):
        if i % 3 == 0:
            gray = rng.integers(0, 256, (128, 128), dtype=np.uint8)
        elif i % 3 == 1:
            gray = np.where(rng.random((128, 128)) < 0.5, 200, 40).astype(np.uint8)
        else:
            gray = (np.add.outer(np.arange(128), np.arange(128)) * 7 % 256).astype(np.uint8)
        t = int(rng.integers(0, 257))
        assert np.array_equal(ref.majority3x3(gray >= t), ref.median_then_threshold(gray, t))


def test_scipy_numbers_components_in_raster_order():
    rng = np.random.default_rng(4)
    from scipy import ndimage
    for _ in range(20):
        mask = images.random_noise(rng, 0.4)
        labels, n = ndimage.label(mask, structure=ref.EIGHT_CONNECTED)
        first = [np.flatnonzero(labels.ravel() == k)[0] for k in range(1, n + 1)]
        assert first == sorted(first)


def _labels_by_simulation(mask):
    """Plain re-implementation of the hardware label allocation."""
    h, w = mask.shape
    count = 0
    for y in range(h):
        for x in range(w):
            if not mask[y, x]:
                continue
            neighbours = [(y, x - 1), (y - 1, x - 1), (y - 1, x), (y - 1, x + 1)]
            if not any(0 <= j < h and 0 <= i < w and mask[j, i] for j, i in neighbours):
                count += 1
    return count


def test_provisional_label_count():
    rng = np.random.default_rng(5)
    for _ in range(10):
        mask = images.random_noise(rng, float(rng.uniform(0.05, 0.6)), size=40)
        assert ref.provisional_labels(mask) == _labels_by_simulation(mask)


def test_stream_round_trip():
    result = ref.Result([ref.Box(1, 9, 2, 12), ref.Box(0, 127, 100, 127)], False, 17)
    decoded = ref.decode_results(ref.encode_result(result) * 2)
    assert len(decoded) == 2
    assert decoded[0].boxes == result.boxes and decoded[0].labels_used == 17


def test_median_route_equals_pipeline_on_photo(photos):
    """The full model equals the original Python order of operations
    (median, then threshold) apart from the resampling filter."""
    for name, rgb in photos.items():
        det = ref.detect(rgb)
        small = Image.fromarray(rgb).convert("L").reduce(8)
        legacy = np.asarray(small.filter(ImageFilter.MedianFilter(3))) >= 128
        assert np.array_equal(det.clean, legacy), name
