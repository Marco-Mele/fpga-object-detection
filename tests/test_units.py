"""RTL tests of the streaming stages, one module at a time.

Every test runs the module with random pauses on tvalid and tready and
several frames back to back without reset, and compares the output bit for
bit with the reference model.
"""

import numpy as np
import pytest

from model import images
from model import reference as ref

STALLS = [(0, 0), (30, 30), (70, 10), (10, 70)]


def frames_of(words, frame_len):
    assert len(words) % frame_len == 0, f"{len(words)} words is not a whole number of frames"
    return [words[i:i + frame_len] for i in range(0, len(words), frame_len)]


def check_tlast(out, frame_len):
    lasts = [last for _, last in out]
    expected = [1 if (i + 1) % frame_len == 0 else 0 for i in range(len(out))]
    assert lasts == expected, "tlast must mark exactly the last pixel of each frame"


@pytest.mark.parametrize("stall_in,stall_out", STALLS)
def test_rgb_to_gray(run_sim, stall_in, stall_out):
    rng = np.random.default_rng(10 + stall_in)
    rgb = rng.integers(0, 256, (3, 64, 64, 3), dtype=np.uint8)
    rgb[0, 0, :16] = [[v, v, v] for v in (0, 1, 127, 128, 254, 255) + tuple(range(10))]
    rgb[0, 1, :8] = [[255, 0, 0], [0, 255, 0], [0, 0, 255], [255, 255, 0],
                     [0, 255, 255], [255, 0, 255], [255, 255, 255], [0, 0, 0]]
    words = np.concatenate([ref.pack_rgb(f) for f in rgb])
    res = run_sim("tb_rgb_to_gray", words, frame_len=64 * 64, frames=3,
                  plusargs=dict(stall_in=stall_in, stall_out=stall_out, seed=stall_out + 1))
    expected = np.concatenate([ref.to_gray(f).ravel() for f in rgb])
    assert [d for d, _ in res.words] == expected.tolist()
    check_tlast(res.words, 64 * 64)


@pytest.mark.parametrize("stall_in,stall_out", STALLS[:2])
def test_box_downscale_all_scales(run_sim, stall_in, stall_out):
    """Frames of every size in one run: 128, 1024, 256, 512, 128, with the
    scale changing between frames."""
    rng = np.random.default_rng(20)
    scales = [0, 3, 1, 2, 0]
    words, tlast, expected = [], [], []
    for s in scales:
        side = 128 << s
        if s == 3:
            gray = np.full((side, side), 255, dtype=np.uint8)   # largest sums
            gray[:512] = rng.integers(0, 256, (512, side), dtype=np.uint8)
        else:
            gray = rng.integers(0, 256, (side, side), dtype=np.uint8)
        flat = gray.ravel()
        words.extend(flat.tolist())
        tlast.extend([0] * (flat.size - 1) + [1])
        expected.extend(ref.downscale(gray, s).ravel().tolist())
    res = run_sim("tb_box_downscale", words, tlast=tlast, frames=len(scales),
                  cfg_lines=[str(s) for s in scales],
                  plusargs=dict(stall_in=stall_in, stall_out=stall_out, seed=7))
    assert [d for d, _ in res.words] == expected
    check_tlast(res.words, 128 * 128)


@pytest.mark.parametrize("stall_in,stall_out", STALLS)
def test_threshold(run_sim, stall_in, stall_out):
    rng = np.random.default_rng(30)
    levels = [128, 0, 1, 255, 77]
    frames = [rng.integers(0, 256, (32, 32), dtype=np.uint8) for _ in levels]
    frames[0].ravel()[:256] = np.arange(256)
    words = np.concatenate([f.ravel() for f in frames])
    res = run_sim("tb_threshold", words, frame_len=32 * 32, frames=len(levels),
                  cfg_lines=[str(t) for t in levels],
                  plusargs=dict(stall_in=stall_in, stall_out=stall_out, seed=3))
    expected = np.concatenate([ref.binarize(f, t).ravel() for f, t in zip(frames, levels)])
    assert [d for d, _ in res.words] == expected.astype(int).tolist()
    check_tlast(res.words, 32 * 32)


@pytest.mark.parametrize("stall_in,stall_out", STALLS)
def test_majority3x3(run_sim, stall_in, stall_out):
    rng = np.random.default_rng(40 + stall_out)
    masks = [images.random_noise(rng, 0.5), images.random_blobs(rng),
             images.random_shapes(rng)]
    cases = images.corner_cases()
    masks += [cases[k] for k in ("empty", "full", "checkerboard", "borders",
                                 "pixel_top_left", "pixel_bottom_right", "diagonals")]
    edge = np.zeros((128, 128), dtype=bool)     # patterns that only the edge copy fixes
    edge[0, :] = edge[:, 0] = edge[127, :] = edge[:, 127] = True
    edge[1, 0:128:3] = True
    masks.append(edge)
    words = np.concatenate([m.ravel() for m in masks]).astype(int)
    res = run_sim("tb_majority3x3", words, frame_len=128 * 128, frames=len(masks),
                  plusargs=dict(stall_in=stall_in, stall_out=stall_out, seed=5))
    out = [d for d, _ in res.words]
    assert len(out) == len(words)
    for i, (m, got) in enumerate(zip(masks, frames_of(out, 128 * 128))):
        assert np.array_equal(np.array(got).reshape(128, 128), ref.majority3x3(m)), f"frame {i}"
    check_tlast(res.words, 128 * 128)
