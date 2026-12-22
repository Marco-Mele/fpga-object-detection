"""System tests: object_detector_axi (whole pipeline + AXI4-Lite registers)
from RGB pixels to object boxes, compared with the reference model."""

import numpy as np
import pytest

from conftest import EXPECTED_COUNTS
from model import images
from model import reference as ref


def stream_of(pictures):
    words = np.concatenate([ref.pack_rgb(p) for p in pictures])
    tlast = np.zeros(words.size, dtype=np.uint8)
    ends = np.cumsum([p.shape[0] * p.shape[1] for p in pictures]) - 1
    tlast[ends] = 1
    return words, tlast


def run_system(run_sim, pictures, configs, sequential=1, stall_in=0, stall_out=0, seed=1,
               tlast=None):
    """configs: one (threshold, min_w, min_h) per picture."""
    words, good_tlast = stream_of(pictures)
    cfg = [f"{t} {ref.scale_for(p.shape[0])} {w} {h}"
           for p, (t, w, h) in zip(pictures, configs)]
    res = run_sim("tb_object_detector", words,
                  tlast=good_tlast if tlast is None else tlast,
                  frames=len(pictures), cfg_lines=cfg,
                  plusargs=dict(sequential=sequential, stall_in=stall_in,
                                stall_out=stall_out, seed=seed))
    frames = ref.decode_results(res.words)
    assert len(frames) == len(pictures)
    expected = [ref.detect(p, t, w, h).result for p, (t, w, h) in zip(pictures, configs)]
    return frames, expected, res


def assert_same(frames, expected, names=None):
    for i, (got, exp) in enumerate(zip(frames, expected)):
        name = names[i] if names else f"frame {i}"
        assert not exp.overflow, f"{name}: test picture needs too many labels"
        assert got.overflow == exp.overflow, f"{name}: overflow"
        assert got.labels_used == exp.labels_used, f"{name}: labels used"
        assert got.boxes == exp.boxes, f"{name}: boxes"


def test_photos(run_sim, photos):
    """The eight 1024 x 1024 photos, default settings, one at a time."""
    names = list(photos)
    pics = [photos[n] for n in names]
    frames, expected, res = run_system(run_sim, pics, [(128, 5, 5)] * len(pics))
    assert_same(frames, expected, names)
    for name, got in zip(names, frames):
        assert got.count == EXPECTED_COUNTS[name], name
    for k, regs in enumerate(res.regs):
        assert regs["frames"] == k + 1
        assert regs["status"] == frames[k].count << 16     # no error, no overflow
        assert regs["labels"] == frames[k].labels_used
        # every input pixel takes one cycle; the rest is the tail of the pipeline
        assert 1024 * 1024 <= regs["cycles"] < 1024 * 1024 + 2000
    print("cycles per photo:", {n: r["cycles"] for n, r in zip(names, res.regs)})


def test_all_sizes_and_settings(run_sim):
    """128, 256, 512 and 1024 pixel inputs with different settings each,
    random pauses on both streams."""
    rng = np.random.default_rng(5)
    sides = [128, 256, 512, 1024, 128, 256]
    configs = [(128, 5, 5), (60, 1, 1), (200, 3, 8), (128, 5, 5), (0, 1, 1), (255, 1, 1)]
    pics = [images.random_rgb(rng, s) for s in sides]
    frames, expected, res = run_system(run_sim, pics, configs, stall_in=20, stall_out=40)
    assert_same(frames, expected)
    assert all(r["status"] & 1 == 0 for r in res.regs)


@pytest.mark.parametrize("stall_in,stall_out", [(0, 0), (40, 40), (70, 20)])
def test_back_to_back_frames(run_sim, stall_in, stall_out):
    """Frames sent without waiting for the results, no reset in between."""
    rng = np.random.default_rng(stall_in + 1)
    pics = [images.random_rgb(rng, 128) for _ in range(12)]
    frames, expected, _ = run_system(run_sim, pics, [(128, 5, 5)] * 12, sequential=0,
                                     stall_in=stall_in, stall_out=stall_out, seed=stall_out)
    assert_same(frames, expected)


def test_frame_error_flag(run_sim):
    """tlast one pixel early in frame 1: STATUS bit 0 goes up and stays up
    until it is cleared."""
    rng = np.random.default_rng(8)
    pics = [images.random_rgb(rng, 128) for _ in range(3)]
    words, tlast = stream_of(pics)
    bad = tlast.copy()
    bad[2 * 128 * 128 - 1] = 0
    bad[2 * 128 * 128 - 2] = 1
    # sequential=0: the source must not wait for a frame boundary that moved
    frames, expected, res = run_system(run_sim, pics, [(128, 5, 5)] * 3, tlast=bad,
                                       sequential=0)
    # The datapath counts pixels, so the results are still right
    assert_same(frames, expected)
    assert [r["status"] & 1 for r in res.regs] == [0, 1, 1]
    assert res.status_after_clear & 1 == 0
