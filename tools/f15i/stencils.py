#!/usr/bin/env python3
"""The Ra'am's stencil rows as decal pictures (docs/f15i.md §7.1): white glyph-like marks on clear, 1 mm a pixel,
each row 14 mm tall with 10 mm marks, as the rows of small black text 232 shows on its sides. Their text is not
readable in any photo found, so the marks are no letters: shapes on a 3 x 5 grid, words of 2 to 8, read as text from
a metre off. Re-runnable (fixed seed):

  python3 -I tools/f15i/stencils.py shared/extra/planes/f15i
"""

import os
import subprocess
import sys

import numpy as np

ROW = 14  # px (mm): a row's height; the marks 10 px tall in it
# name: (width px, [(row's top px, its start px, its end px)])
PICTURES = {
    "stencil_nose": (400, [(0, 0, 400), (50, 50, 350)]),  # below the windscreen: two rows 5 cm apart, the short
    # one centred: the right side reads the picture back to front, so it sits the same on both
    "stencil_side": (600, [(0, 0, 600)]),  # under the front cockpit's sill, ahead of the intake
    "stencil_intake": (350, [(0, 0, 350)]),  # on the intake's side, low
}


def row(rng, a, top, x0, x1):
    x = x0
    while x < x1 - 8:
        for _ in range(rng.integers(2, 9)):
            if x > x1 - 8:
                break
            g = rng.random((5, 3)) < 0.55
            g[:, 0] |= rng.random() < 0.6  # most letters have a stem
            cell = np.kron(g, np.ones((2, 2), bool))  # 10 x 6
            a[top + 2 : top + 12, x : x + 6] = cell
            x += 8
        x += 6


def main(out):
    rng = np.random.default_rng(232)
    for name, (w, rows) in PICTURES.items():
        h = max(t for t, _, _ in rows) + ROW
        a = np.zeros((h, w), bool)
        for t, x0, x1 in rows:
            row(rng, a, t, x0, x1)
        rgba = np.zeros((h, w, 4), np.uint8)
        rgba[..., :3] = 255
        rgba[..., 3] = a * 255
        path = os.path.join(out, name + ".png")
        subprocess.run(
            ["magick", "-size", f"{w}x{h}", "-depth", "8", "rgba:-", "-define", "png:color-type=6", path],
            input=rgba.tobytes(),
            check=True,
        )
        print(path, w, h)


if __name__ == "__main__":
    main(sys.argv[1])
