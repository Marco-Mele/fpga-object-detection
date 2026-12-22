"""Find and count bright objects in pictures with the FPGA design (simulated).

Python only prepares the picture and draws the result; grey conversion,
downscaling, filtering, thresholding, labelling, boxes, size filter and
counting all happen in the Verilog design, run here in a simulator.

    python scripts/run.py images/lemons.png
    python scripts/run.py images/*.png --sim vivado --out results
    python scripts/run.py my_photo.jpg --threshold 100 --min-size 8 8 --show

Pictures that are not square with a side of 128, 256, 512 or 1024 pixels
are stretched to the smallest of those sizes that is not shorter than their
longer side (1024 for anything larger) before they are sent.
"""

from __future__ import annotations

import argparse
import os
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from model import hwsim  # noqa: E402
from model import reference as ref  # noqa: E402

CLOCK_MHZ = 100.0          # clock used for the time estimates (PYNQ-Z1 default)


def prepare(path: Path) -> tuple[np.ndarray, Image.Image]:
    """Load a picture and return (RGB array sent to the FPGA, original)."""
    original = Image.open(path).convert("RGB")
    w, h = original.size
    if w == h and w in ref.SUPPORTED_SIZES:
        return np.asarray(original), original
    side = next((s for s in sorted(ref.SUPPORTED_SIZES) if s >= max(w, h)), 1024)
    print(f"  {path.name}: {w}x{h} -> stretched to {side}x{side}")
    return np.asarray(original.resize((side, side), Image.Resampling.LANCZOS)), original


def draw(original: Image.Image, result: ref.Result) -> Image.Image:
    """Draw the boxes (128 x 128 coordinates) on the original picture."""
    out = original.copy()
    canvas = ImageDraw.Draw(out)
    sx, sy = out.width / ref.IMAGE_SIZE, out.height / ref.IMAGE_SIZE
    line = max(1, round(min(out.size) / 256))
    try:
        font = ImageFont.truetype("arial.ttf", max(10, min(out.size) // 32))
    except OSError:
        font = ImageFont.load_default()
    for n, b in enumerate(result.boxes, start=1):
        box = [b.xmin * sx, b.ymin * sy, (b.xmax + 1) * sx - 1, (b.ymax + 1) * sy - 1]
        canvas.rectangle(box, outline=(255, 40, 40), width=line)
        canvas.text((box[0] + line + 1, box[1] + line), str(n), fill=(40, 255, 40), font=font)
    return out


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("images", nargs="+", type=Path, help="pictures to process")
    ap.add_argument("--sim", choices=["icarus", "vivado", "model"], default="icarus",
                    help="icarus (default), vivado (xsim), or model: the Python "
                         "reference only, no hardware simulation")
    ap.add_argument("--vivado-dir", default=None,
                    help="Vivado install folder (default: $XILINX_VIVADO)")
    ap.add_argument("--threshold", type=int, default=ref.DEFAULT_THRESHOLD,
                    help="grey level of object pixels (default 128)")
    ap.add_argument("--min-size", type=int, nargs=2, metavar=("W", "H"),
                    default=(ref.DEFAULT_MIN_SIZE, ref.DEFAULT_MIN_SIZE),
                    help="smallest box reported, in 128x128 pixels (default 5 5)")
    ap.add_argument("--out", type=Path, default=Path("results"),
                    help="folder for the pictures with boxes (default results/)")
    ap.add_argument("--check", action="store_true",
                    help="compare with the reference model; exit code 1 on mismatch")
    ap.add_argument("--show", action="store_true", help="open the result pictures")
    args = ap.parse_args()

    if not 0 <= args.threshold <= 255 or not all(0 <= v <= 255 for v in args.min_size):
        ap.error("threshold and sizes must be between 0 and 255")
    missing = [str(p) for p in args.images if not p.is_file()]
    if missing:
        ap.error(f"picture not found: {', '.join(missing)}")

    print(f"Preparing {len(args.images)} picture(s)")
    pictures, originals = zip(*(prepare(p) for p in args.images))
    min_w, min_h = args.min_size

    started = time.time()
    regs: list[dict] = []
    if args.sim == "model":
        results = [ref.detect(p, args.threshold, min_w, min_h).result for p in pictures]
    else:
        words = np.concatenate([ref.pack_rgb(p) for p in pictures])
        tlast = np.zeros(words.size, dtype=np.uint8)
        tlast[np.cumsum([p.shape[0] * p.shape[1] for p in pictures]) - 1] = 1
        cfg = [f"{args.threshold} {ref.scale_for(p.shape[0])} {min_w} {min_h}"
               for p in pictures]
        print(f"Simulating the RTL with {args.sim} ...")
        try:
            sim = hwsim.simulate("tb_object_detector", words, tlast=tlast,
                                 frames=len(pictures), cfg_lines=cfg,
                                 plusargs={"sequential": 1}, simulator=args.sim,
                                 vivado_dir=args.vivado_dir)
        except hwsim.SimulationError as exc:
            print(f"[ERROR] {exc}")
            return 2
        results = ref.decode_results(sim.words)
        regs = sim.regs
    print(f"Done in {time.time() - started:.1f} s\n")

    args.out.mkdir(parents=True, exist_ok=True)
    mismatch = False
    for i, (path, original, result) in enumerate(zip(args.images, originals, results)):
        print(f"{path.name}: {result.count} object(s)")
        for n, b in enumerate(result.boxes, start=1):
            print(f"  {n:3d}: x {b.xmin:3d}-{b.xmax:3d}  y {b.ymin:3d}-{b.ymax:3d}"
                  f"  ({b.width}x{b.height})")
        if result.overflow:
            print("  WARNING: the label table overflowed, the result is not valid")
        if regs:
            cycles = regs[i]["cycles"]
            print(f"  {cycles} clock cycles = {cycles / CLOCK_MHZ / 1000:.2f} ms "
                  f"at {CLOCK_MHZ:.0f} MHz, {result.labels_used} provisional labels")
        if args.check:
            expected = ref.detect(pictures[i], args.threshold, min_w, min_h).result
            same = expected.boxes == result.boxes and expected.overflow == result.overflow
            print(f"  check against the reference model: {'OK' if same else 'MISMATCH'}")
            mismatch |= not same
        target = args.out / f"{path.stem}_detected.png"
        draw(original, result).save(target)
        print(f"  saved {target}")
        if args.show and hasattr(os, "startfile"):
            os.startfile(target)  # noqa: S606 - only with --show
        elif args.show:
            Image.open(target).show()
    return 1 if mismatch else 0


if __name__ == "__main__":
    sys.exit(main())
