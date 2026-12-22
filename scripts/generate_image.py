"""Generate synthetic test pictures for scripts/run.py.

    python scripts/generate_image.py test.png
    python scripts/generate_image.py blobs.png --kind blobs --size 512 --seed 4
"""

from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from model import images  # noqa: E402
from model import reference as ref  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("output", type=Path, help="PNG file to write")
    ap.add_argument("--kind", choices=["shapes", "blobs", "colour"], default="shapes",
                    help="white shapes, white irregular blobs, or coloured noisy "
                         "picture (default shapes)")
    ap.add_argument("--size", type=int, default=128, choices=sorted(ref.SUPPORTED_SIZES),
                    help="side in pixels (default 128)")
    ap.add_argument("--seed", type=int, default=None, help="random seed")
    ap.add_argument("--show", action="store_true", help="open the picture")
    args = ap.parse_args()

    rng = np.random.default_rng(args.seed)
    if args.kind == "colour":
        picture = images.random_rgb(rng, args.size)
    else:
        mask = images.random_shapes(rng) if args.kind == "shapes" else images.random_blobs(rng)
        f = args.size // images.SIZE
        mask = np.repeat(np.repeat(mask, f, axis=0), f, axis=1)
        picture = np.where(mask, 255, 0).astype(np.uint8)
    Image.fromarray(picture).save(args.output)

    expected = ref.detect(np.asarray(Image.open(args.output).convert("RGB"))).result
    print(f"saved {args.output}: {expected.count} object(s) expected with default settings")
    if args.show and hasattr(os, "startfile"):
        os.startfile(args.output)  # noqa: S606 - only with --show
    return 0


if __name__ == "__main__":
    sys.exit(main())
