"""Colour-vision-deficiency check for the UX review (docs/playtest/UX_REVIEW.md).

Simulates deuteranopia and protanopia (Machado et al. 2009, severity 1.0, applied in
linear RGB) on screenshots and writes side-by-side strips: original | deutan | protan.
Usage:  python tests/playtest/cvd_sim.py shots/ftue/05_h1_briefing_loop1.png [...]
Output: shots/ftue/cvd/<name>_cvd.jpg (1/2 scale per panel).
"""
import os
import sys

import numpy as np
from PIL import Image

M = {
    "deutan": np.array([[0.367322, 0.860646, -0.227968],
                        [0.280085, 0.672501, 0.047413],
                        [-0.011820, 0.042940, 0.968881]]),
    "protan": np.array([[0.152286, 1.052583, -0.204868],
                        [0.114503, 0.786281, 0.099216],
                        [-0.003882, -0.048116, 1.051998]]),
}


def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def sim(img, kind):
    a = to_lin(np.asarray(img, dtype=np.float64) / 255.0)
    out = to_srgb(a @ M[kind].T)
    return Image.fromarray((out * 255 + 0.5).astype(np.uint8))


def main():
    for path in sys.argv[1:]:
        im = Image.open(path).convert("RGB")
        im = im.resize((im.width // 2, im.height // 2), Image.LANCZOS)
        panels = [im, sim(im, "deutan"), sim(im, "protan")]
        strip = Image.new("RGB", (im.width * 3, im.height))
        for i, p in enumerate(panels):
            strip.paste(p, (i * im.width, 0))
        d = os.path.join(os.path.dirname(path), "cvd")
        os.makedirs(d, exist_ok=True)
        out = os.path.join(d, os.path.splitext(os.path.basename(path))[0] + "_cvd.jpg")
        strip.save(out, quality=85)
        print(out)


if __name__ == "__main__":
    main()
