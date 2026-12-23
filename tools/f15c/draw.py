"""The Baz's cockpit layout (front.json, consoles.json) drawn as lines through a photo's solved camera, over the photo or
beside it: `python3 draw.py <photo.png> <camera.npy> <out.png> [side|over]`. The camera: focal length a picture's width,
rotation vector, place about the eye (x right, y ahead, z up; m)."""
import json
import math
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
from matplotlib.collections import LineCollection  # noqa: E402
from scipy.spatial.transform import Rotation  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
F = json.load(open(os.path.join(HERE, "front.json")))
C = json.load(open(os.path.join(HERE, "consoles.json")))
S = F["scale"]
CZ, FWD, IN = -0.655, 0.607, 0.245


def main_(px, py, d=0.0):
    return ((px - F["centre"]) * S, F["y0"] - d, F["z0"] - (py - F["row0"]) * S)


def knee(px, py, d=0.0):
    a, l = math.radians(26.7), (py - 1010) * S
    return ((px - F["centre"]) * S, 0.70 - l * math.sin(a), main_(0, 1010)[2] - l * math.cos(a))


def ufcd(x, y):
    (z1, y1), (z0, y0) = F["ufcd"]["top"], F["ufcd"]["bottom"]
    t = y / F["ufcd"]["h"] + 0.5
    return (F["ufcd"]["x"] + x / 1000, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t)


def console(side):
    s = -1 if side == "left" else 1
    return lambda px, py: (s * IN + (px - C[side]["inner_px"]) * S, FWD - (py - C[side]["fwd_py"]) * S, CZ)


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)]


def ring(x, y, r):
    return [(x + r * math.cos(a), y + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 40)]


def lines():
    out = []

    def add(at, pts, colour):
        out.append((np.array([at(*p) for p in pts]), colour))

    for k, at in (("face", main_), ("knee_l", knee), ("knee_r", knee)):
        add(at, F[k] + F[k][:1], "#ffd24a")
    add(lambda x, y: main_(x, y, 0.18 - 0.06 * min(max((y - 620) / 330, 0), 1)), F["hood"], "#ffd24a")
    for _, *r in F["cases"]:
        add(main_, rect(*r), "#58d8ff")
    for k, d in F["dials"].items():
        add((lambda x, y: main_(x, y, 0.055)) if k == "TEWS" else main_, ring(*d), "#58d8ff")
    for r in (F["mfd"]["bezel"], F["mfd"]["glass"]):
        add(main_, rect(*r), "#7dff7a")
    v = F["vsd"]
    for d, pts in ((v["d"], v["housing"]), (0.07, v["strip"]), (0.07, F["fire"]), (0.015, rect(*v["glass"])),
                   (0.055, F["tews"])):
        add(lambda x, y, d=d: main_(x, y, d), pts + pts[:1], "#7dff7a")
    u = F["ufcd"]
    cx, cy, w, h = u["display"]
    add(ufcd, rect(-u["w"] / 2, -u["h"] / 2, u["w"] / 2, u["h"] / 2), "#ff7ad9")
    add(ufcd, rect(cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2), "#ff7ad9")
    for side in ("left", "right"):
        at = console(side)
        add(at, C[side]["outline"] + C[side]["outline"][:1], "#ffd24a")
        for p in C[side]["panels"]:
            add(at, rect(*p[1:]) if len(p) == 5 else p[1] + p[1][:1], "#58d8ff")
        for c in C[side]["controls"]:
            add(at, ring(c[1], c[2], 9 if c[0] in "KVU" else 6), "#ffffff")
    return out


def project(cam, pts, w, h):
    """Picture px of `pts` cut at the camera's near plane."""
    p = (pts - cam[4:7]) @ Rotation.from_rotvec(cam[1:4]).as_matrix()
    seg = []
    for a, b in zip(p, p[1:]):
        if min(a[1], b[1]) > 0.05:
            seg.append([(w / 2 + cam[0] * w * q[0] / q[1], h / 2 - cam[0] * w * q[2] / q[1]) for q in (a, b)])
    return seg


def main():
    photo, cam, out = plt.imread(sys.argv[1]), np.load(sys.argv[2]), sys.argv[3]
    over = sys.argv[4:] == ["over"]
    h, w = photo.shape[:2]
    fig, ax = plt.subplots(1, 1 if over else 2, figsize=((1 if over else 2) * w / 100, h / 100), dpi=140, squeeze=False)
    ax[0][0].imshow(photo)
    a = ax[0][-1]
    if not over:
        a.imshow(np.zeros((h, w, 3)) + 0.08)
    for pts, colour in lines():
        a.add_collection(LineCollection(project(cam, pts, w, h), colors=colour, linewidths=0.9))
    for x in ax[0]:
        x.set(xlim=(0, w), ylim=(h, 0))
        x.axis("off")
    fig.subplots_adjust(0, 0, 1, 1, 0.01, 0)
    fig.savefig(out)


if __name__ == "__main__":
    main()
