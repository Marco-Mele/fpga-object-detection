"""Reference model of the FPGA pipeline.

Every step is computed with an independent, well-known implementation
(Pillow and SciPy), not by re-coding the hardware algorithm:

    RGB  --convert("L")-->  grey  --reduce(F)-->  128 x 128
         --MedianFilter(3)-->  >= threshold  -->  scipy.ndimage.label (8-conn.)
         --> bounding boxes, size filter, count

The hardware does the median + threshold as threshold + 3x3 majority; the two
are equal for any threshold (see ``majority3x3`` and the tests).

The only hardware detail modelled directly is the number of provisional
labels the single-pass labeller allocates (``provisional_labels``), which
decides when the label table overflows.
"""

from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage

IMAGE_SIZE = 128                       # side of the image seen by the labeller
SUPPORTED_SIZES = {128: 0, 256: 1, 512: 2, 1024: 3}   # input side -> scale_log2
LABEL_WIDTH = 10                       # ccl_bbox LW parameter
MAX_LABELS = (1 << LABEL_WIDTH) - 1    # provisional labels available

DEFAULT_THRESHOLD = 128
DEFAULT_MIN_SIZE = 5

EIGHT_CONNECTED = np.ones((3, 3), dtype=int)


@dataclass(frozen=True)
class Box:
    """Bounding box in 128 x 128 coordinates, limits included."""

    xmin: int
    xmax: int
    ymin: int
    ymax: int

    @property
    def width(self) -> int:
        return self.xmax - self.xmin + 1

    @property
    def height(self) -> int:
        return self.ymax - self.ymin + 1


@dataclass
class Result:
    """What the hardware reports for one frame."""

    boxes: list[Box] = field(default_factory=list)
    overflow: bool = False
    labels_used: int = 0

    @property
    def count(self) -> int:
        return len(self.boxes)


# ---------------------------------------------------------------------------
# Image steps
# ---------------------------------------------------------------------------

def to_gray(rgb: np.ndarray) -> np.ndarray:
    """RGB (H, W, 3) uint8 -> grey (H, W) uint8, Pillow's convert("L")."""
    return np.asarray(Image.fromarray(np.ascontiguousarray(rgb, np.uint8), "RGB").convert("L"))


def downscale(gray: np.ndarray, scale_log2: int) -> np.ndarray:
    """Average F x F blocks (F = 2**scale_log2), Pillow's Image.reduce(F)."""
    factor = 1 << scale_log2
    if factor == 1:
        return np.asarray(gray, dtype=np.uint8).copy()
    return np.asarray(Image.fromarray(np.asarray(gray, np.uint8), "L").reduce(factor))


def binarize(gray: np.ndarray, threshold: int = DEFAULT_THRESHOLD) -> np.ndarray:
    """Object pixel if grey >= threshold."""
    return np.asarray(gray) >= threshold


def median_then_threshold(gray: np.ndarray, threshold: int = DEFAULT_THRESHOLD) -> np.ndarray:
    """What the original Python pipeline did: 3x3 median, then threshold."""
    filtered = Image.fromarray(np.asarray(gray, np.uint8), "L").filter(ImageFilter.MedianFilter(3))
    return np.asarray(filtered) >= threshold


def majority3x3(mask: np.ndarray) -> np.ndarray:
    """1 where at least 5 of the 9 neighbours are 1; edges replicated."""
    m = np.asarray(mask, dtype=np.uint8)
    padded = np.pad(m, 1, mode="edge")
    h, w = m.shape
    ones = sum(padded[dy:dy + h, dx:dx + w].astype(np.int32)
               for dy in range(3) for dx in range(3))
    return ones >= 5


# ---------------------------------------------------------------------------
# Labelling
# ---------------------------------------------------------------------------

def provisional_labels(mask: np.ndarray) -> int:
    """Number of new labels a raster-scan labeller allocates.

    A pixel gets a new label when it is set and none of its already-visited
    8-neighbours (W, NW, N, NE) is set.
    """
    m = np.asarray(mask, dtype=bool)
    p = np.pad(m, 1, mode="constant")
    west = p[1:-1, :-2]
    north_west = p[:-2, :-2]
    north = p[:-2, 1:-1]
    north_east = p[:-2, 2:]
    return int(np.count_nonzero(m & ~west & ~north_west & ~north & ~north_east))


def find_objects(mask: np.ndarray, min_w: int = DEFAULT_MIN_SIZE,
                 min_h: int = DEFAULT_MIN_SIZE,
                 max_labels: int = MAX_LABELS) -> Result:
    """Boxes of the 8-connected components, in raster order of their first
    pixel (SciPy numbers components that way, and so does the hardware),
    without the boxes smaller than min_w x min_h.

    If the hardware would run out of labels, ``overflow`` is set and the
    boxes are those of an ideal labeller (the hardware result is undefined).
    """
    m = np.asarray(mask, dtype=bool)
    labels, _ = ndimage.label(m, structure=EIGHT_CONNECTED)
    boxes = []
    for sl in ndimage.find_objects(labels):
        box = Box(sl[1].start, sl[1].stop - 1, sl[0].start, sl[0].stop - 1)
        if box.width >= min_w and box.height >= min_h:
            boxes.append(box)
    needed = provisional_labels(m)
    return Result(boxes=boxes, overflow=needed > max_labels,
                  labels_used=min(needed, max_labels))


# ---------------------------------------------------------------------------
# Whole pipeline
# ---------------------------------------------------------------------------

@dataclass
class Detection:
    result: Result
    gray: np.ndarray        # after rgb_to_gray
    small: np.ndarray       # after box_downscale (128 x 128)
    binary: np.ndarray      # after threshold
    clean: np.ndarray       # after majority3x3


def scale_for(side: int) -> int:
    try:
        return SUPPORTED_SIZES[side]
    except KeyError:
        raise ValueError(f"unsupported image side {side}; "
                         f"use one of {sorted(SUPPORTED_SIZES)}") from None


def detect(rgb: np.ndarray, threshold: int = DEFAULT_THRESHOLD,
           min_w: int = DEFAULT_MIN_SIZE, min_h: int = DEFAULT_MIN_SIZE) -> Detection:
    """Expected output of object_detector for one square RGB image."""
    h, w = rgb.shape[:2]
    if h != w:
        raise ValueError("the image must be square")
    gray = to_gray(rgb)
    small = downscale(gray, scale_for(w))
    binary = binarize(small, threshold)
    clean = majority3x3(binary)
    return Detection(find_objects(clean, min_w, min_h), gray, small, binary, clean)


# ---------------------------------------------------------------------------
# Stream formats (see rtl/ccl_bbox.v)
# ---------------------------------------------------------------------------

END_MARKER = 0xFF


def pack_rgb(rgb: np.ndarray) -> np.ndarray:
    """(H, W, 3) uint8 -> flat uint32 words 0x00RRGGBB in raster order."""
    a = np.asarray(rgb, dtype=np.uint32).reshape(-1, 3)
    return (a[:, 0] << 16) | (a[:, 1] << 8) | a[:, 2]


def encode_result(result: Result) -> list[tuple[int, int]]:
    """Expected (word, tlast) sequence for one frame."""
    words = []
    for n, b in enumerate(result.boxes, start=1):
        words.append(((n << 32) | (b.xmin << 24) | (b.xmax << 16)
                      | (b.ymin << 8) | b.ymax, 0))
    end = ((END_MARKER << 56) | (int(result.overflow) << 55)
           | (result.labels_used << 32) | result.count)
    words.append((end, 1))
    return words


class StreamError(ValueError):
    """The result stream does not follow the documented format."""


def decode_results(words: list[tuple[int, int]]) -> list[Result]:
    """Parse the hardware result stream, checking its format strictly."""
    frames: list[Result] = []
    current = Result()
    for word, last in words:
        marker = word >> 56
        if marker == END_MARKER:
            if not last:
                raise StreamError(f"closing word without tlast: {word:016x}")
            if word & 0x007F_0000_FFFF_0000:
                raise StreamError(f"reserved bits set in closing word: {word:016x}")
            current.overflow = bool((word >> 55) & 1)
            current.labels_used = (word >> 32) & 0xFFFF
            count = word & 0xFFFF
            if count != current.count:
                raise StreamError(f"closing word says {count} objects, "
                                  f"{current.count} were sent")
            frames.append(current)
            current = Result()
        elif marker == 0:
            if last:
                raise StreamError(f"tlast on an object word: {word:016x}")
            if (word >> 48) & 0xFF:
                raise StreamError(f"reserved bits set in object word: {word:016x}")
            number = (word >> 32) & 0xFFFF
            if number != current.count + 1:
                raise StreamError(f"object number {number}, expected {current.count + 1}")
            current.boxes.append(Box((word >> 24) & 0xFF, (word >> 16) & 0xFF,
                                     (word >> 8) & 0xFF, word & 0xFF))
        else:
            raise StreamError(f"unknown word {word:016x}")
    if current.boxes:
        raise StreamError("stream ends without a closing word")
    return frames
