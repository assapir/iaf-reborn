#!/usr/bin/env python3
"""The Baz's fin art, traced from two photos (modern-iaf/docs/research/f15baz.md §2.4): the bird of prey (every jet's,
in the paint) into crates/iaf-tools/data/baz/, the squadrons' own (133's badge and band with the eagle's head; 106's
badge and stripes; the game's decals) into shared/extra/planes/f15c/. Each fin is taken out of the photo's perspective
by four points of its outline and its art cut to flat colours with a soft edge.

  python3 -I tools/f15baz/trace.py <PikiWiki 77274 (802)> <48644369646 (818)> [<folder for the flat fins, to look at>]

The photos: "PikiWiki Israel 77274 f15 quotbazquot.jpg" (CC BY 2.5) and "McDonnell Douglas F-15C-28-MC Eagle (Baz) '818'
(48644369646).jpg" (CC BY-SA 2.0), Wikimedia Commons. Needs numpy and ImageMagick.
"""
import os
import subprocess
import sys

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
STEP = 0.004  # m a pixel
# The model's fin (raam_paint.rs FIT): leading and trailing edge y = a + b * z.
LE, TE = (-4.672, -0.792), (-7.882, -0.042)
# Each fin's corners in its photo (full-size px): tip leading, tip trailing, foot trailing, foot leading; their heights
# (m) on the model.
F802_OUT = (((3905, 805), 3.25), ((4065, 805), 3.25), ((4043, 1462), 0.475), ((3515, 1462), 0.475))
F802_IN = (((3463, 835), 3.25), ((3632, 835), 3.25), ((3621, 1350), 1.03), ((3197, 1350), 1.03))
F818_OUT = (((1802, 848), 3.25), ((1612, 875), 3.25), ((1720, 1782), 0.45), ((2375, 1770), 0.5))
F818_IN = (((950, 888), 3.25), ((768, 915), 3.25), ((872, 1812), 0.45), ((1440, 1720), 0.78))
# The art's boxes on the model's fin: y front, y aft, z bottom, z top (m).
BIRD = (-6.34, -7.27, 1.13, 2.57)
BADGE_133 = (-7.30, -7.60, 2.64, 2.93)
BAND = (-6.40, -8.02, 2.30, 3.02)
BAND_Z = (2.336, 2.98)
HEAD = (-7.12, -7.76, 2.42, 2.95)
BADGE_106 = (-7.13, -7.63, 2.54, 2.88)
# 106's two stripes on 818's flat fin: the tip, the foot's corners (y, z); red with a black edge.
STRIPES = (-5.68, -7.64, 0.34, 3.16)
STRIPE = (((-7.432, 3.152), (-5.70, 0.668), (-5.988, 0.528)), ((-7.62, 3.128), (-6.36, 0.372), (-6.76, 0.352)))
STRIPE_EDGE = 0.02


def read(path):
    w, h = map(int, subprocess.check_output(["magick", "identify", "-format", "%w %h", path]).split())
    raw = subprocess.check_output(["magick", path, "-depth", "8", "rgb:-"])
    return np.frombuffer(raw, np.uint8).reshape(h, w, 3).astype(np.float32)


def write(path, rgba):
    h, w = rgba.shape[:2]
    px = np.clip(rgba, 0, 255).astype(np.uint8).tobytes()
    cmd = ["magick", "-size", f"{w}x{h}", "-depth", "8", "rgba:-", "-strip", "png:" + path]
    subprocess.run(cmd, input=px, check=True)


def homography(fin):
    """The fin's (y, z) -> the photo's (column, row), through its four corners."""
    rows = []
    for k, ((u, v), z) in enumerate(fin):
        e = LE if k in (0, 3) else TE
        y = e[0] + e[1] * z
        rows += [[y, z, 1, 0, 0, 0, -u * y, -u * z, -u], [0, 0, 0, y, z, 1, -v * y, -v * z, -v]]
    return np.linalg.svd(np.array(rows, float))[2][-1].reshape(3, 3)


def grid(y0, y1, z0, z1):
    """Cells from the front (y0) aft and from the top (z1) down."""
    return np.meshgrid(np.arange(y0, y1, -STEP) - STEP / 2, np.arange(z1, z0, -STEP) - STEP / 2)


def flat(img, fin, box):
    """The photo's colours over the box on the fin: bilinear."""
    y, z = grid(*box)
    q = homography(fin) @ np.vstack([y.ravel(), z.ravel(), np.ones(y.size)])
    u, v = (q[0] / q[2]).reshape(y.shape) - 0.5, (q[1] / q[2]).reshape(y.shape) - 0.5
    c, r = np.floor(u).astype(int), np.floor(v).astype(int)
    fc, fr = (u - c)[..., None], (v - r)[..., None]
    at = lambda i, j: img[np.clip(i, 0, img.shape[0] - 1), np.clip(j, 0, img.shape[1] - 1)]
    top = at(r, c) * (1 - fc) + at(r, c + 1) * fc
    return top * (1 - fr) + (at(r + 1, c) * (1 - fc) + at(r + 1, c + 1) * fc) * fr


def ramp(v, lo, hi):
    return np.clip((v - lo) / (hi - lo), 0, 1)


def lum(p):
    return p.mean(axis=2)


def ink(alpha, colour):
    return np.dstack([np.full(alpha.shape, c, np.float32) for c in colour] + [alpha * 255])


def badge(px, red_at, dark_at):
    """A badge in red and black."""
    red, dark = ramp(px[..., 0] - px[..., 1:].mean(axis=2), *red_at), 1 - ramp(lum(px), *dark_at)
    out = ink(np.maximum(red, dark), (30, 24, 27))
    k = (ramp(px[..., 0], *dark_at) * red)[..., None]  # black where the red channel is dark too
    out[..., :3] = k * np.array((186, 34, 32)) + (1 - k) * out[..., :3]
    return out


def inside(t, y, z):
    """How far inside the triangle t each place is (m)."""
    turn = lambda a, b, p, q: (b[0] - a[0]) * (q - a[1]) - (b[1] - a[1]) * (p - a[0])
    sign = np.sign(turn(t[0], t[1], *t[2]))
    edges = [(t[k], t[(k + 1) % 3]) for k in range(3)]
    return np.min([sign * turn(a, b, y, z) / np.hypot(b[0] - a[0], b[1] - a[1]) for a, b in edges], axis=0)


def main(p802, p818, look=None):
    a, b = read(p802), read(p818)
    if look:
        for name, img, fin in (("802_out", a, F802_OUT), ("802_in", a, F802_IN), ("818_out", b, F818_OUT),
                               ("818_in", b, F818_IN)):
            px = flat(img, fin, (-4.7, -8.1, 0.3, 3.4))
            write(f"{look}/{name}.png", np.dstack([px, np.full(px.shape[:2], 255.0)]))
    paint, decals = f"{ROOT}/crates/iaf-tools/data/baz", f"{ROOT}/shared/extra/planes/f15c"
    y, z = grid(*BIRD)
    hinge = (z < 1.5) & (y < -7.16 - (z - 1.15) * 0.27)  # the rudder's hinge line, beside the tail feathers
    write(f"{paint}/bird.png", ink((1 - ramp(lum(flat(b, F818_OUT, BIRD)), 62, 112)) * ~hinge, (24, 24, 27)))
    write(f"{decals}/badge_133.png", badge(flat(a, F802_OUT, BADGE_133), (14, 38), (40, 72)))
    write(f"{decals}/badge_106.png", badge(flat(b, F818_OUT, BADGE_106), (12, 30), (44, 72)))
    # 133's band, over the fin's whole chord, the head in it.
    y, z = grid(*BAND)
    edge = lambda e: e[0] + e[1] * z
    on = ramp(edge(LE) - y, 0, STEP) * ramp(y - edge(TE), 0, STEP) * ramp(z, BAND_Z[0], BAND_Z[0] + STEP) * ramp(BAND_Z[1] - z, 0, STEP)
    band = ink(on, (22, 22, 25))
    head = ramp(lum(flat(a, F802_IN, HEAD)), 60, 170)[..., None]
    r, c = round((BAND[3] - HEAD[3]) / STEP), round((BAND[0] - HEAD[0]) / STEP)
    part = band[r:r + head.shape[0], c:c + head.shape[1], :3]
    part[:] = part * (1 - head) + np.array((228, 229, 226)) * head
    write(f"{decals}/band_133.png", band)
    d = np.max([inside(t, *grid(*STRIPES)) for t in STRIPE], axis=0)
    red = ramp(d, STRIPE_EDGE, STRIPE_EDGE + STEP)[..., None]
    out = ink(ramp(d, 0, STEP), (26, 24, 26))
    out[..., :3] = red * np.array((172, 48, 42)) + (1 - red) * out[..., :3]
    write(f"{decals}/stripes_106.png", out)


if __name__ == "__main__":
    main(*sys.argv[1:])
