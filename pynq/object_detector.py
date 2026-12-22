"""PYNQ driver for the object detector overlay.

NOT TESTED ON A BOARD: the overlay has only been built and simulated.

Copy object_detector.bit, object_detector.hwh and this file to the board
(same folder), then:

    from object_detector import ObjectDetector
    from PIL import Image
    import numpy as np

    det = ObjectDetector("object_detector.bit")
    rgb = np.asarray(Image.open("lemons.png").convert("RGB"))   # 1024 x 1024
    result = det.detect(rgb)
    print(result["count"], result["boxes"])

Boxes are (xmin, xmax, ymin, ymax) in 128 x 128 coordinates; multiply by
side / 128 to draw them on the original picture.
"""

import numpy as np
from pynq import Overlay, allocate

# Register map of object_detector_axi (see rtl/object_detector_axi.v)
CONTROL, THRESHOLD, SCALE, MIN_SIZE = 0x00, 0x04, 0x08, 0x0C
STATUS, FRAMES, CYCLES, ID, VERSION, LABELS = 0x10, 0x14, 0x18, 0x1C, 0x20, 0x24
ID_VALUE = 0x4F424A44

SCALE_FOR_SIDE = {128: 0, 256: 1, 512: 2, 1024: 3}
MAX_RESULT_WORDS = 1024          # up to 1023 objects + the closing word


def decode(words):
    """Parse the 64-bit result words of one frame."""
    boxes = []
    for w in (int(v) for v in words):
        if w >> 56 == 0xFF:
            count = w & 0xFFFF
            if count != len(boxes):
                raise ValueError(f"closing word says {count} objects, got {len(boxes)}")
            return {"count": count, "boxes": boxes,
                    "overflow": bool((w >> 55) & 1), "labels_used": (w >> 32) & 0xFFFF}
        boxes.append(((w >> 24) & 0xFF, (w >> 16) & 0xFF, (w >> 8) & 0xFF, w & 0xFF))
    raise ValueError("no closing word in the result buffer")


class ObjectDetector:
    def __init__(self, bitfile="object_detector.bit"):
        self.overlay = Overlay(bitfile)
        self.dma = self.overlay.axi_dma_0
        self.regs = self.overlay.detector_0
        if self.regs.read(ID) != ID_VALUE:
            raise RuntimeError("object detector not found in the overlay")
        self.result_buf = allocate(shape=(MAX_RESULT_WORDS,), dtype=np.uint64)
        self.input_bufs = {}

    def configure(self, threshold=128, min_size=(5, 5)):
        self.regs.write(THRESHOLD, int(threshold))
        self.regs.write(MIN_SIZE, (int(min_size[1]) << 8) | int(min_size[0]))

    def detect(self, rgb):
        """rgb: (N, N, 3) uint8 with N = 128, 256, 512 or 1024."""
        side = rgb.shape[0]
        if rgb.shape != (side, side, 3) or side not in SCALE_FOR_SIDE:
            raise ValueError("picture must be N x N x 3 with N in 128, 256, 512, 1024")
        if side not in self.input_bufs:
            self.input_bufs[side] = allocate(shape=(side * side,), dtype=np.uint32)
        buf = self.input_bufs[side]
        a = rgb.astype(np.uint32)
        buf[:] = ((a[..., 0] << 16) | (a[..., 1] << 8) | a[..., 2]).ravel()
        buf.flush()                                        # no-op if not cached
        self.regs.write(SCALE, SCALE_FOR_SIDE[side])
        self.regs.write(STATUS, 1)                         # clear the error flag

        # The DMA interrupts are not connected: wait() polls the status.
        self.dma.recvchannel.transfer(self.result_buf)
        self.dma.sendchannel.transfer(buf)
        self.dma.sendchannel.wait()
        self.dma.recvchannel.wait()
        self.result_buf.invalidate()

        result = decode(self.result_buf)
        result["cycles"] = self.regs.read(CYCLES)
        result["frame_error"] = bool(self.regs.read(STATUS) & 1)
        return result
