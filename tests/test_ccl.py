"""RTL tests of ccl_bbox: labelling, merges, boxes, size filter, count,
closing word and overflow, compared with scipy.ndimage.label."""

import numpy as np
import pytest

from model import images
from model import reference as ref

N_PIXELS = 128 * 128


def run_ccl(run_sim, masks, min_sizes=(5, 5), stall_in=0, stall_out=0, seed=1):
    """Send the masks back to back; min_sizes is one (w, h) or one per mask."""
    if isinstance(min_sizes[0], int):
        min_sizes = [min_sizes] * len(masks)
    words = np.concatenate([np.asarray(m, dtype=bool).ravel() for m in masks]).astype(int)
    res = run_sim("tb_ccl_bbox", words, frame_len=N_PIXELS, frames=len(masks),
                  cfg_lines=[f"{w} {h}" for w, h in min_sizes],
                  plusargs=dict(stall_in=stall_in, stall_out=stall_out, seed=seed))
    frames = ref.decode_results(res.words)      # also checks the stream format
    assert len(frames) == len(masks), "exactly one closing word (tlast) per image"
    expected = [ref.find_objects(m, w, h) for m, (w, h) in zip(masks, min_sizes)]
    return frames, expected, res


def assert_same(frames, expected, names=None):
    for i, (got, exp) in enumerate(zip(frames, expected)):
        name = names[i] if names else f"frame {i}"
        assert got.overflow == exp.overflow, f"{name}: overflow flag"
        assert got.labels_used == exp.labels_used, f"{name}: labels used"
        if not exp.overflow:
            assert got.boxes == exp.boxes, f"{name}: boxes"


@pytest.mark.parametrize("min_size", [(1, 1), (5, 5)])
def test_corner_cases(run_sim, min_size):
    cases = images.corner_cases()
    names = list(cases)
    frames, expected, _ = run_ccl(run_sim, [cases[n] for n in names], min_size)
    assert_same(frames, expected, names)
    by_name = dict(zip(names, frames))
    assert by_name["empty"].count == 0 and not by_name["empty"].overflow
    assert by_name["full"].boxes == [ref.Box(0, 127, 0, 127)]
    assert by_name["ne_minimal"].count == (1 if min_size == (1, 1) else 0)
    assert by_name["overflow_grid"].overflow
    assert not by_name["labels_1023"].overflow
    assert by_name["labels_1024"].overflow
    if min_size == (1, 1):
        assert by_name["labels_1023"].count == 1023


def test_minimal_ne_case_box(run_sim):
    """The case that broke the old core: one object, one box."""
    m = images.corner_cases()["ne_minimal"]
    frames, _, _ = run_ccl(run_sim, [m], (1, 1))
    assert frames[0].boxes == [ref.Box(10, 12, 10, 12)]


@pytest.mark.parametrize("batch", range(4))
def test_random_images(run_sim, batch):
    """400 images in total: 300 with shapes, 100 with irregular blobs."""
    rng = np.random.default_rng(1000 + batch)
    masks = [images.random_shapes(rng) for _ in range(75)]
    masks += [images.random_blobs(rng) for _ in range(25)]
    frames, expected, _ = run_ccl(run_sim, masks, (5, 5))
    assert_same(frames, expected)


@pytest.mark.parametrize("stall_in,stall_out", [(30, 30), (60, 0), (0, 60), (80, 80)])
def test_random_pauses(run_sim, stall_in, stall_out):
    """20 images in a row, no reset, random pauses on both streams."""
    rng = np.random.default_rng(stall_in * 100 + stall_out)
    masks = [images.random_shapes(rng) for _ in range(10)]
    masks += [images.random_blobs(rng) for _ in range(6)]
    masks += [images.random_noise(rng, 0.3) for _ in range(2)]
    masks += [images.corner_cases()["empty"], images.corner_cases()["full"]]
    frames, expected, _ = run_ccl(run_sim, masks, (1, 1), stall_in, stall_out, seed=stall_in + 3)
    assert_same(frames, expected)


def test_size_filter_changes_between_frames(run_sim):
    rng = np.random.default_rng(7)
    masks = [images.random_shapes(rng, max_shapes=12) for _ in range(8)]
    sizes = [(5, 5), (1, 1), (20, 1), (1, 20), (0, 0), (255, 255), (10, 10), (5, 5)]
    frames, expected, _ = run_ccl(run_sim, masks, sizes)
    assert_same(frames, expected)


def test_noise_and_performance(run_sim):
    """Dense random noise: many labels and merges. Also reports the cycles."""
    rng = np.random.default_rng(99)
    masks = [images.random_noise(rng, d) for d in (0.1, 0.3, 0.45, 0.55, 0.7)]
    cases = images.corner_cases()
    masks += [cases[k] for k in ("nested_v", "comb_up", "comb_diagonal", "staircase")]
    frames, expected, res = run_ccl(run_sim, masks, (1, 1))
    assert_same(frames, expected)
    starts = [0] + res.frame_end_cycles[:-1]
    per_frame = [b - a for a, b in zip(starts, res.frame_end_cycles)]
    print("cycles per frame:", per_frame)
    # Labelling 16384 pixels takes 16384 cycles; merges and the output add
    # the rest. Even the worst cases stay well below 2 x 16384.
    assert max(per_frame[1:]) < 2 * N_PIXELS
