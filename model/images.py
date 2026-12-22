"""Synthetic test images (binary 128 x 128 masks unless stated otherwise)."""

from __future__ import annotations

import numpy as np
from scipy import ndimage

SIZE = 128


def _overlaps(box, others, margin):
    x0, y0, x1, y1 = box
    return any(not (x1 + margin < u0 or u1 + margin < x0 or y1 + margin < v0 or v1 + margin < y0)
               for u0, v0, u1, v1 in others)


def random_shapes(rng: np.random.Generator, size: int = SIZE, max_shapes: int = 8,
                  margin: int = 2, touch_border: bool = True) -> np.ndarray:
    """Rectangles, discs, rings and U shapes that do not touch each other.
    With touch_border, shapes may reach the image edges."""
    img = np.zeros((size, size), dtype=bool)
    yy, xx = np.ogrid[:size, :size]
    placed = []
    lo = 0 if touch_border else 2
    for _ in range(int(rng.integers(1, max_shapes + 1))):
        for _attempt in range(50):
            kind = rng.choice(["rect", "disc", "ring", "u", "line"])
            w, h = (int(v) for v in rng.integers(3, 40, size=2))
            if kind == "line":
                if rng.random() < 0.5:
                    w = 1
                else:
                    h = 1
            x0 = int(rng.integers(lo, size - w - lo + 1))
            y0 = int(rng.integers(lo, size - h - lo + 1))
            box = (x0, y0, x0 + w - 1, y0 + h - 1)
            if _overlaps(box, placed, margin):
                continue
            region = np.zeros_like(img)
            if kind in ("rect", "line"):
                region[y0:y0 + h, x0:x0 + w] = True
            elif kind in ("disc", "ring"):
                cx, cy = x0 + (w - 1) / 2, y0 + (h - 1) / 2
                rx, ry = max(w / 2, 1), max(h / 2, 1)
                d = ((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2
                region = d <= 1.0
                if kind == "ring":
                    region &= d >= 0.4
            else:  # U shape, opening up or down
                leg = max(1, w // 4)
                bar = max(1, h // 4)
                region[y0:y0 + h, x0:x0 + leg] = True
                region[y0:y0 + h, x0 + w - leg:x0 + w] = True
                if rng.random() < 0.5:
                    region[y0 + h - bar:y0 + h, x0:x0 + w] = True
                else:
                    region[y0:y0 + bar, x0:x0 + w] = True
            img |= region
            placed.append(box)
            break
    return img


def random_blobs(rng: np.random.Generator, size: int = SIZE) -> np.ndarray:
    """Irregular blobs: smoothed noise above a random level."""
    sigma = float(rng.uniform(1.0, 4.0))
    noise = ndimage.gaussian_filter(rng.standard_normal((size, size)), sigma)
    level = float(rng.uniform(-0.2, 0.8)) * noise.std()
    return noise > level


def random_noise(rng: np.random.Generator, density: float, size: int = SIZE) -> np.ndarray:
    return rng.random((size, size)) < density


# ---------------------------------------------------------------------------
# Corner cases
# ---------------------------------------------------------------------------

def _spiral(size: int = SIZE) -> np.ndarray:
    """One-pixel square spiral with a one-pixel gap between turns."""
    img = np.zeros((size, size), dtype=bool)
    x0, y0, x1, y1 = 0, 0, size - 1, size - 1
    while x0 <= x1 and y0 <= y1:
        img[y0, x0:x1 + 1] = True          # top, left to right
        img[y0:y1 + 1, x1] = True          # right, downwards
        if y1 > y0:
            img[y1, x0:x1 + 1] = True      # bottom
        if x1 > x0 + 1:
            img[y0 + 2:y1 + 1, x0] = True  # left, up to two rows below the top
        x0, y0, x1, y1 = x0 + 2, y0 + 2, x1 - 2, y1 - 2
        if x0 <= x1:
            img[y0 - 1, x0 - 1] = True     # step into the next turn
    return img


def corner_cases() -> dict[str, np.ndarray]:
    s = SIZE
    cases: dict[str, np.ndarray] = {}
    z = lambda: np.zeros((s, s), dtype=bool)  # noqa: E731

    cases["empty"] = z()
    cases["full"] = ~z()
    for name, (y, x) in {"pixel_top_left": (0, 0), "pixel_top_right": (0, s - 1),
                         "pixel_bottom_left": (s - 1, 0), "pixel_bottom_right": (s - 1, s - 1),
                         "pixel_centre": (64, 64)}.items():
        m = z()
        m[y, x] = True
        cases[name] = m

    m = z()                                   # objects on the four borders
    m[0:6, 30:40] = True
    m[s - 6:s, 30:40] = True
    m[50:60, 0:6] = True
    m[50:60, s - 6:s] = True
    m[0:7, 0:7] = True
    m[s - 7:s, s - 7:s] = True
    cases["borders"] = m

    m = z()                                   # minimal NE case of the old core
    for dy, row in enumerate(["..#", ".##", "#.#"]):
        for dx, c in enumerate(row):
            m[10 + dy, 10 + dx] = c == "#"
    cases["ne_minimal"] = m
    m2 = z()                                  # same at the right border and top
    for dy, row in enumerate(["..#", ".##", "#.#"]):
        for dx, c in enumerate(row):
            m2[dy, s - 3 + dx] = c == "#"
    cases["ne_minimal_corner"] = m2

    cases["spiral"] = _spiral()

    m = z()                                   # comb: teeth joined at the bottom
    m[10:100, 0:s:2] = True
    m[100, :] = True
    cases["comb_up"] = m
    m = z()                                   # comb: teeth hanging from the top
    m[10, :] = True
    m[10:100, 0:s:2] = True
    cases["comb_down"] = m
    m = z()                                   # teeth joined by diagonal steps
    for x in range(0, s - 1, 2):
        m[20:90, x] = True
        m[90, x] = True
        m[91, x + 1] = True
    cases["comb_diagonal"] = m

    yy, xx = np.indices((s, s))
    cases["checkerboard"] = (yy + xx) % 2 == 0          # one object (diagonals)
    cases["checkerboard_2x2"] = ((yy // 2) + (xx // 2)) % 2 == 0

    m = z()                                   # staircase: worst case for merges
    for k in range(0, s, 4):
        m[k:k + 3, :s - k] = True
        m[k:s, s - k - 1] = True
    cases["staircase"] = m

    cases["diagonals"] = (xx == yy) | (xx == s - 1 - yy)

    m = z()                                   # V shapes nested: deep merge trees
    for k in range(0, 60, 3):
        for x in range(s):
            y = 120 - k - abs(x - 64) // 2
            if 0 <= y < s:
                m[y, x] = True
    cases["nested_v"] = m

    m = z()                                   # isolated pixels: 64*64 = 4096 labels
    m[0:s:2, 0:s:2] = True
    cases["overflow_grid"] = m

    m = z()                                   # exactly 1023 labels: fits
    idx = np.flatnonzero(cases["overflow_grid"].ravel())[:1023]
    m.ravel()[idx] = True
    cases["labels_1023"] = m
    m = z()                                   # 1024 labels: one too many
    idx = np.flatnonzero(cases["overflow_grid"].ravel())[:1024]
    m.ravel()[idx] = True
    cases["labels_1024"] = m
    return cases


def random_rgb(rng: np.random.Generator, side: int) -> np.ndarray:
    """Colour test picture of side x side pixels: coloured shapes or blobs on
    a dark background, with noise, so that every stage has work to do."""
    factor = side // SIZE
    mask = random_shapes(rng) if rng.random() < 0.7 else random_blobs(rng)
    big = np.repeat(np.repeat(mask, factor, axis=0), factor, axis=1)
    colour = rng.integers(60, 256, 3)
    background = rng.integers(0, 70, 3)
    img = np.where(big[..., None], colour, background).astype(float)
    img += rng.normal(0.0, float(rng.uniform(5, 45)), img.shape)
    return np.clip(img, 0, 255).astype(np.uint8)
