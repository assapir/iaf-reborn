# The F-16's wing tanks' own paint (shared/extra/models/stores/f16ftk600.glb, f16ftk370.glb, in place): the tank
# unrolled round its length, on it what photographs of the F-16I's tanks show (shared/extra/models/f16/SOURCES.md: 421, 851,
# 893): the welded joints, the two round covers on each side with their bolts, the red and white filler ring on top,
# short dark strokes, the mark 1A on the nose, dust drawn aft. Run after tools/stores/build.gd builds a tank.
# The chin pods too (litening.glb, lantirn.glb; pathfinder.glb, ell8222.glb after own_stores.py; docs/aircraft-models.md §5.7): the
# tube unrolled the same way, its two ends drawn as seen from ahead and from behind, with relief and roughness.
#   python3 tools/stores/store_paint.py shared/extra/models/stores/f16ftk600.glb [more.glb]
# (needs numpy, rsvg-convert, magick; for a pod basisu and zstd)
import math
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "../f16"), os.path.join(HERE, "../plane")]
from glb_ktx2 import bc7, read_glb, write_glb  # noqa: E402
from sufa_paint import GREY, RED, Sheet  # noqa: E402

W, H = 2048, 1024


def noise_on(shape, seed):
    """noise(nu, nv): smooth noise of nu by nv cells over an image of `shape` that meets itself round the store."""
    rng = np.random.default_rng(seed)

    def noise(nu, nv):
        g = rng.random((nv, nu + 1)) - 0.5
        g = np.concatenate([g, g[:1]])
        y, x = np.linspace(0, nv, shape[0], endpoint=False), np.linspace(0, nu, shape[1], endpoint=False)
        i, j = y.astype(int), x.astype(int)
        fy, fx = (y - i)[:, None], (x - j)[None]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a, b = g[i][:, j], g[i][:, j + 1]
        e, f = g[i + 1][:, j], g[i + 1][:, j + 1]
        return (a * (1 - fx) + b * fx) * (1 - fy) + (e * (1 - fx) + f * fx) * fy

    return noise


def draw(length, round_m):
    """The unrolled tank, the nose left, its top in the middle: u along (m from the nose), v round it (m from the
    top). Returns [H, W, 3], 0..1."""
    s = Sheet(W / length, 0, length, -round_m / 2, round_m / 2)
    for u in (0.135, 0.40, 0.72):
        s.line([(length * u, -round_m / 2), (length * u, round_m / 2)], 0.42, width=0.006)
        s.screws([(length * u + 0.03, -round_m / 2), (length * u + 0.03, round_m / 2)], 0.05, 0.004, a=0.22)
    s.dot((length * 0.33, 0), 0.085, (0.78, 0.78, 0.77))
    s.ring(length * 0.33, 0, 0.068, 0.068, 0.032, RED, 0.95, "0.045 0.026")
    s.dot((length * 0.33, 0), 0.040, (0.55, 0.13, 0.12))
    for d in (-1, 1):
        for u, v in ((0.375, 0.47), (0.445, 0.37), (0.70, 0.40)):
            u, v = length * u, d * v
            s.ring(u, v, 0.10, 0.10, 0.004, (0.16, 0.17, 0.18), 0.45)
            for i in range(20):
                a = 2 * math.pi * i / 20
                s.dot((u + 0.085 * math.cos(a), v + 0.085 * math.sin(a)), 0.0065, (0.13, 0.13, 0.14), 0.7)
        s.fill(s.rrect(length * 0.445, d * 0.62, 0.05, 0.045, 0.01), (0.16, 0.16, 0.17), 0.85)
        for u in (0.55, 0.665):
            s.fill([(length * u, d * 0.50), (length * u + 0.016, d * 0.50), (length * u + 0.045, d * 0.72),
                    (length * u + 0.029, d * 0.72)], (0.13, 0.12, 0.12), 0.85)
        s.text(length * 0.235, d * 0.20 - 0.04, 0.085, ["1A"], (0.09, 0.09, 0.10), 0.9, 0 if d < 0 else 180,
               anchor="middle")
    c = s.raster(s.col, None)
    noise = noise_on(c.shape, 7)
    tone = 1 + 0.07 * noise(9, 4) + 0.06 * noise(7, 70) + 0.03 * noise(120, 50)
    under = np.abs(np.linspace(-1, 1, c.shape[0]))[:, None]  # oil and dust along the underside
    tone = tone - 0.14 * np.clip((under - 0.72) / 0.28, 0, 1) ** 1.5 * (1 + 1.5 * noise(10, 60))
    out = np.array(GREY) * tone[..., None]
    return out * (1 - c[..., 3:]) + c[..., :3] * c[..., 3:]


def accessor(doc, blob, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    t = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(bytes(blob), t, a["count"] * n, at).reshape(a["count"], n)


# --- the pods ---------------------------------------------------------------------------------------------------

# name: the tube's axis in the glb (x, y) and its radius, the paint of the body and of the turning head or radome
# (from `u` m behind the nose forward). The greys: 678's Litening beside its pylon, 421's AN/AAQ-13 beside its intake
# (SOURCES.md), as shares of the jet's own grey. `wear`: how much of the worn spots and fine grain it has (default 1).
PODS = {
    "litening": {"axis": (0.0, 0.3367), "r": 0.203, "body": (0.290, 0.315, 0.350), "head": (0.355, 0.385, 0.425),
                 "u": 0.604},
    "lantirn": {"axis": (0.0, 0.1065), "r": 0.1525, "body": (0.335, 0.375, 0.410), "head": (0.390, 0.430, 0.465),
                "u": 0.215},
    "pathfinder": {"axis": (0.0, 0.0), "r": 0.1238, "body": (0.50, 0.54, 0.57), "head": (0.50, 0.54, 0.57), "u": 0.0,
                   "wear": 0.0},
    # The EL/L-8222, a box: unrolled round its middle all the same.
    "ell8222": {"axis": (0.0, 0.061), "r": 0.108, "body": (0.78, 0.785, 0.765), "head": (0.20, 0.16, 0.13), "u": 0.27,
                "wear": 0.0},
}
METAL, INK, LABEL = (0.66, 0.65, 0.61), (0.06, 0.06, 0.065), (0.84, 0.66, 0.14)
UNROLL_W, END_X = 1408, 1416  # px: the unrolled tube, then the ends (x from END_X)
NOSE_K, TAIL_K = 1300, 300  # px a metre of the ends' drawings
DARK = (1000, 1010)  # px: a corner of the sheet for the insides of the inlets


class Pod:
    """The three drawings of a pod: `s` unrolled (u m behind the nose, v m round it), `n` from ahead, `t` from behind
    (metres from the axis, right as seen, up)."""

    def __init__(self, length, r):
        self.r, self.length = r, length
        self.s = Sheet(UNROLL_W / length, 0, length, -math.pi * r, math.pi * r)
        self.n = Sheet(NOSE_K, -0.24, 0.24, -0.23, 0.45)
        self.t = Sheet(TAIL_K, -0.32, 0.32, -0.23, 0.20)

    def at(self, u, deg):
        """A place on the tube: degrees from its bottom, + up the right side, - up the left."""
        return u, -math.radians(deg) * self.r

    def turn(self, deg):
        return 180 if deg > 0 else 0  # text reads upright on both sides

    def hoop(self, u, a=0.55, width=0.004, top=180):
        self.s.line([self.at(u, -top), self.at(u, top)], a, width=width)

    def screw(self, u, deg, r=0.0055):
        self.s.dot(self.at(u, deg), r, METAL, 0.75, 0.62)
        self.s.dot(self.at(u, deg), r * 0.4, INK, 0.8)

    def label(self, u, deg, w, h, colours, a=0.95):
        """A sticker in bands of colour from its top down, small print on the last."""
        d = 1 if deg > 0 else -1  # +1: up is -v
        _, v = self.at(u, deg)
        for i, c in enumerate(colours):
            top = h / 2 - h * i / len(colours)
            low = top - h / len(colours)
            self.s.fill([(u - w / 2, v - d * top), (u + w / 2, v - d * top), (u + w / 2, v - d * low),
                         (u - w / 2, v - d * low)], c, a)
        self.s.stroke([(u - w * 0.38, v + d * h * 0.22), (u + w * 0.38, v + d * h * 0.22)], h * 0.09, INK, 0.7,
                      dash="0.007 0.003")


def draw_litening(p):
    """The Litening as on F-16D 678 (its plain head, latches, marks), the panels as on the Gripen's and Rafael's own."""
    s, at = p.s, p.at
    joint = PODS["litening"]["u"]
    p.hoop(joint, 0.8, 0.007)
    p.hoop(joint + 0.032, 0.45)
    p.hoop(1.955, 0.35)
    for side in (-1, 1):
        # The latches of the two long covers: a plate, its strap away from the middle, the slot it hooks into.
        for u in (0.91, 1.155, 1.395, 1.636):
            for deg, out in ((118, 1), (50, -1)):
                _, v = at(u, side * deg)
                o = -side * out
                slot = [(u - 0.008, v - o * 0.030), (u + 0.008, v - o * 0.030), (u + 0.008, v - o * 0.085),
                        (u - 0.008, v - o * 0.085)]
                s.fill(slot, INK, 0.95)
                s.fill(slot, (0.25,) * 3, layer=s.hgt)
                plate = s.rrect(u, v, 0.046, 0.062, 0.005)
                strap = s.rrect(u, v + o * 0.050, 0.014, 0.044, 0.004)
                for q in (strap, plate):
                    s.fill(q, METAL, 0.92)
                    s.stroke(q, 0.003, INK, 0.55, close=True)
                    s.fill(q, (0.72,) * 3, layer=s.hgt)
                    s.fill(q, (0.66,) * 3, layer=s.gloss)
                s.dot((u, v - o * 0.005), 0.0075, INK, 0.85, 0.3)
                for a, b in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
                    s.dot((u + a * 0.017, v + b * 0.024), 0.003, INK, 0.6)
        s.line([at(joint + 0.032, side * 140), at(1.955, side * 140)], 0.45)  # the covers' long joints
        s.line([at(0.79, side * 28), at(0.79, side * 140)], 0.45)
        s.line([at(joint + 0.032, side * 28), at(1.955, side * 28)], 0.45)
        q = [at(0.665, side * 62), at(0.765, side * 62), at(0.765, side * 96), at(0.665, side * 96)]
        s.line(q, 0.45, close=True)
        for u, deg in ((0.678, 66), (0.752, 66), (0.678, 92), (0.752, 92)):
            p.screw(u, side * deg, 0.0045)
        s.fill(s.rrect(*at(0.715, side * 80), 0.018, 0.036, 0.004), INK, 0.9)
        # 027's pod: a red mark on that door, on the head's cover the white label and the laser's with its red band.
        s.fill(s.rrect(*at(0.735, side * 88), 0.030, 0.032, 0.002), (0.66, 0.13, 0.11), 0.9)
        for u, red in ((0.515, False), (0.365, True)):
            _, v = at(u, side * 88)
            s.fill(s.rrect(u, v, 0.068, 0.056, 0.002), (0.82, 0.80, 0.77), 0.92)
            if red:
                s.fill(s.rrect(u, v - side * 0.015, 0.060, 0.020, 0.002), (0.70, 0.13, 0.11), 0.9)
            for k in (0.004, 0.016) if red else (-0.012, 0.0, 0.012):
                s.stroke([(u - 0.026, v + side * k), (u + 0.026, v + side * k)], 0.005,
                         INK if red else (0.70, 0.13, 0.11), 0.65, dash="0.008 0.003")
        # The head: the round-ended side cover with its screws, the desiccant's door, the ball's joint.
        cover = [at(joint - 0.028, side * 48), at(0.36, side * 48), at(0.285, side * 62), at(0.262, side * 86),
                 at(0.285, side * 110), at(0.36, side * 124), at(joint - 0.028, side * 124)]
        s.line(cover, 0.55, close=True)
        for u, deg in ((0.545, 52), (0.45, 52), (0.355, 53), (0.300, 66), (0.285, 86), (0.300, 106), (0.355, 119),
                       (0.45, 120), (0.545, 120)):
            p.screw(u, side * deg)
        s.panel(*at(0.47, side * 143), 0.13, 0.085, 0.006, a=0.4)
        s.line([at(0.235, side * 25), at(0.215, side * 60), at(0.205, side * 90), at(0.215, side * 125),
                at(0.255, side * 160)], 0.85, True, width=0.006)
        for u, deg in ((0.165, 60), (0.14, 100), (0.165, 135)):
            p.screw(u, side * deg)
        # The ring's catches and the squares of green tape beside them (678).
        for deg in (62, 114):
            s.fill(s.rrect(*at(joint - 0.002, side * deg), 0.040, 0.020, 0.003), METAL, 0.8)
            s.fill(s.rrect(*at(joint - 0.002, side * deg), 0.040, 0.020, 0.003), (0.70,) * 3, layer=s.hgt)
            s.fill(s.rrect(*at(joint - 0.040, side * (deg - 8)), 0.026, 0.020, 0.002), (0.53, 0.56, 0.27), 0.85)
        # The yellow marks of the support areas, low on the side: worn.
        for u in (0.73, 1.80):
            v = at(u, side * 36)[1]
            s.fill(s.rrect(u, v, 0.075, 0.016, 0.002), LABEL, 0.75)
            s.fill([(u - 0.012, v), (u + 0.012, v), (u, v + side * 0.040)], LABEL, 0.75)
        # The scoop: soot and heat behind its lip, screws along its root.
        s.line([at(1.735, side * 40), at(1.735, side * 118)], 0.55, width=0.006)
        for deg in (48, 70, 92, 112):
            p.screw(1.80, side * deg, 0.0045)
            p.screw(2.12, side * deg, 0.0045)
    s.line([at(joint, 28), at(1.955, 28)], 0.3)
    # From ahead: the ball's cover joints and screws, the two windows' frames; the windows by `glass`.
    n = p.n
    n.line([(-0.012 + 0.0, -0.2), (-0.012, 0.2)], 0.0)
    for x, y, r in LITENING_WINDOWS:
        n.dot((x, y), r + 0.013, (0.255, 0.26, 0.265))
        n.ring(x, y, r + 0.013, r + 0.013, 0.003, INK, 0.7)
        n.ring(x, y, r + 0.002, r + 0.002, 0.004, (0.20,) * 3, 1, layer=n.hgt)
        for i in range(12):
            a = 2 * math.pi * (i + 0.5) / 12
            n.dot((x + (r + 0.0075) * math.cos(a), y + (r + 0.0075) * math.sin(a)), 0.0026, METAL, 0.8, 0.35)
    for x, y in ((-0.15, 0.03), (-0.11, 0.13), (0.15, -0.03), (0.12, -0.12), (0.0, 0.165), (0.0, -0.165)):
        n.dot((x, y), 0.005, METAL, 0.8, 0.62)
        n.dot((x, y), 0.002, INK, 0.8)


# Seen from ahead, m from the axis: centre and radius of the head's two windows (the model's own recesses).
LITENING_WINDOWS = [(-0.049, -0.0225, 0.056), (0.056, 0.0185, 0.049)]


def grille(t, x, y, w, h):
    """The cooling air's outlet at the tail: dark, its slats catching a little light."""
    t.fill(t.rrect(x, y, w, h, 0.02), (0.05, 0.05, 0.055))
    for i in range(1, int(h / 0.016)):
        t.stroke([(x - w / 2 + 0.01, y - h / 2 + i * 0.016), (x + w / 2 - 0.01, y - h / 2 + i * 0.016)], 0.004,
                 (0.30, 0.31, 0.32), 0.8)


PYLON = 143  # degrees from the bottom where the Pathfinder's pylon and the AN/AAQ-13's mount begin


def draw_lantirn(p):
    """The AN/AAQ-13 as on F-16I 421 (greys, the yellow marks, the diamond) and on the F-15E's (joints, screws)."""
    s, at = p.s, p.at
    p.hoop(0.50, 0.6, 0.005)
    p.hoop(0.215, 0.6, 0.005)
    p.hoop(1.50, 0.4)
    for side in (-1, 1):
        for deg in range(12, 150, 17):
            p.screw(0.232, side * deg, 0.0045)
            p.screw(0.515, side * deg, 0.004)
        s.line([at(0.215, side * 140), at(1.99, side * 140)], 0.65, width=0.005)  # the tube against its mount
        for i in range(12):
            p.screw(0.27 + i * 0.145, side * 135, 0.004)
        s.line([at(1.50, side * 88), at(1.99, side * 88)], 0.5)
        for u in (0.60, 1.42):
            p.label(u, side * 97, 0.042, 0.050, [INK, LABEL])
        p.label(0.60, side * 45, 0.042, 0.050, [INK, LABEL])
        s.fill(s.rrect(*at(0.72, side * 103), 0.026, 0.080, 0.002), LABEL, 0.8)
        # The radiation warning: red above, black below, a white edge.
        u, (_, v), k = 0.98, at(0.98, side * 82), 0.078
        up = -side
        s.fill([(u - k * 0.78, v), (u, v + up * k), (u + k * 0.78, v), (u, v - up * k)], (0.80, 0.80, 0.78))
        s.fill([(u - k * 0.62, v + up * 0.004), (u, v + up * k * 0.84), (u + k * 0.62, v + up * 0.004)],
               (0.70, 0.12, 0.10))
        s.fill([(u - k * 0.62, v - up * 0.004), (u, v - up * k * 0.84), (u + k * 0.62, v - up * 0.004)], INK)
        s.text(u, v + up * 0.010, 0.011, ["WARNING"], (0.88,) * 3, 0.95, p.turn(side), anchor="middle", squash=0.75)
        for i, w in enumerate((0.062, 0.050, 0.034)):
            s.stroke([(u - w / 2, v - up * (0.014 + i * 0.012)), (u + w / 2, v - up * (0.014 + i * 0.012))], 0.005,
                     (0.8,) * 3, 0.55, dash="0.007 0.003")
        s.dot(at(1.09, side * 86), 0.012, METAL, 0.8, 0.4)
        # The mount's own joints and the two bright bolts that hold it (421).
        s.line([at(0.95, side * 141), at(0.95, side * 172)], 0.45)
        s.line([at(0.215, side * 152), at(1.99, side * 152)], 0.5)
        for u in (0.86, 1.18):
            s.fill(s.rrect(*at(u, side * 156), 0.034, 0.011, 0.005), METAL, 0.8)  # far from the axis: drawn flat
            s.fill(s.rrect(*at(u, side * 156), 0.012, 0.004, 0.002), INK, 0.6)
    # From ahead: the FLIR's amber window in its frame of screws (the window itself by `glass`).
    n = p.n
    x, y, w, h = LANTIRN_WINDOW
    n.stroke(n.rrect(x, y, w + 0.036, h + 0.036, 0.022), 0.003, INK, 0.7, close=True)
    for a in range(16):
        q = n.rrect(x, y, w + 0.020, h + 0.020, 0.018, 4)[a]
        n.dot(q, 0.0032, (0.72, 0.74, 0.66), 0.85, 0.35)
    n.stroke(n.rrect(x, y, w + 0.004, h + 0.004, 0.014), 0.005, (0.20,) * 3, 1, close=True, layer=n.hgt)


LANTIRN_WINDOW = (-0.0215, 0.248, 0.092, 0.078)  # seen from ahead: centre, width, height


def draw_pathfinder(p):
    """The Pathfinder: joints and screws where its shape has them (own_stores.py); no open photo shows its lettering, so
    it has none."""
    s, at = p.s, p.at
    for u in (0.371, 0.891, 1.541):
        p.hoop(u, 0.6, 0.005, PYLON)
        for deg in range(-PYLON + 5, PYLON, 20):
            p.screw(u + 0.018, deg, 0.0035)
    s.fill([at(1.321, -PYLON), at(1.351, -PYLON), at(1.351, PYLON), at(1.321, PYLON)], (0.15, 0.15, 0.16))
    n = p.n
    x, y, w, h = PATHFINDER_WINDOW
    n.fill(n.rrect(x, y, w + 0.016, h + 0.016, 0.004), (0.33, 0.36, 0.39))
    n.stroke(n.rrect(x, y, w + 0.002, h + 0.002, 0.004), 0.004, (0.20,) * 3, 1, close=True, layer=n.hgt)
    for q in n.rrect(x, y, w + 0.009, h + 0.009, 0.004, 2):
        n.dot(q, 0.0025, METAL, 0.8, 0.35)


PATHFINDER_WINDOW = (0.0, 0.0, 0.090, 0.090)


def draw_ell8222(p):
    """The EL/L-8222: its joints, screws and lugs where its shape has them (own_stores.py). No open photo shows its
    lettering, so it has none."""
    s, at = p.s, p.at
    for u in (0.27, 0.903, 1.653):
        p.hoop(u, 0.6, 0.005)
        for deg in range(-170, 180, 20):
            p.screw(u + 0.022, deg, 0.0035)
    for side in (-1, 1):
        for i in range(18):  # the fasteners along the belly's edge
            p.screw(0.34 + i * 0.097, side * 47, 0.006)
        for u in (1.142, 1.498):  # beside each lug
            s.fill(s.rrect(*at(u, side * 125), 0.11, 0.022, 0.004), (0.55, 0.55, 0.53), 0.9)
    s.fill([at(2.38, -180), at(2.40, -180), at(2.40, 180), at(2.38, 180)], (0.15, 0.15, 0.16))
    for v in (-math.pi * p.r, math.pi * p.r):  # the bottom, where the sheet's edges meet: rubbed and oiled
        s.line([(0.30, v), (2.05, v)], 0.18, width=0.05)
    for u, w in ((1.142, 0.10), (1.498, 0.10), (0.74, 0.09)):  # the lugs' plates and the connector
        s.fill(s.rrect(u, 0, w, 0.075, 0.006), METAL, 0.95)
        s.stroke(s.rrect(u, 0, w, 0.075, 0.006), 0.003, INK, 0.5, close=True)


def glass(sheet, shape, colour):
    """A window: its coating's colour with a lighter edge, shining."""
    sheet.fill(shape, colour)
    sheet.stroke(shape, 0.003, tuple(min(1, c * 1.35 + 0.05) for c in colour), 0.7, close=True)
    sheet.fill(shape, (1.0,) * 3, layer=sheet.gloss)


def disc(x, y, r, n=36):
    return [(x + r * math.cos(2 * math.pi * i / n), y + r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def pod_maps(name, length):
    """The pod's colour, relief and roughness as one sheet [H, W, 5]."""
    d, wear = PODS[name], PODS[name].get("wear", 1.0)
    p = Pod(length, d["r"])
    {"litening": draw_litening, "lantirn": draw_lantirn, "pathfinder": draw_pathfinder,
     "ell8222": draw_ell8222}[name](p)
    if name == "litening":  # the thermal camera's pale coated window, the television's and the laser's dark blue one
        glass(p.n, disc(*LITENING_WINDOWS[0]), (0.62, 0.59, 0.47))
        glass(p.n, disc(*LITENING_WINDOWS[1]), (0.035, 0.05, 0.16))
        grille(p.t, 0.0, 0.02, 0.24, 0.20)
    elif name == "lantirn":
        glass(p.n, p.n.rrect(*LANTIRN_WINDOW, 0.014), (0.62, 0.36, 0.14))
        grille(p.t, 0.0, 0.0, 0.17, 0.12)
    elif name == "pathfinder":
        glass(p.n, p.n.rrect(*PATHFINDER_WINDOW, 0.004), (0.62, 0.36, 0.14))
    out = np.zeros((H, W, 5), dtype=np.float32)
    out[..., :3], out[..., 3], out[..., 4] = d["body"], 0.5, 0.52
    out[DARK[1] - 40:, :DARK[0] + 40] = (0.03, 0.03, 0.032, 0.5, 0.9)
    for sheet, x0, y0, head in ((p.s, 0, 0, None), (p.n, END_X, 0, True), (p.t, 1060, p.s.h + 14, False)):
        noise = noise_on((sheet.h, sheet.w), 11)
        base = np.tile(np.array(d["body"], dtype=np.float32), (sheet.h, sheet.w, 1))
        if head is None:
            base[:, :int(d["u"] * sheet.k)] = d["head"]
        elif head:
            base[:] = d["head"] if name != "lantirn" else d["body"]
            if name == "lantirn":  # the radome below, the FLIR's box above
                base[int((sheet.v1 - 0.150) * sheet.k):] = d["head"]
        streak = noise(14, 90) if head is None else noise(20, 20)
        if head is None:  # drawn aft by the air on the tube; the pylon above it, far from the axis, would stretch it
            deg = np.abs(np.linspace(-180, 180, sheet.h))[:, None]
            streak = streak * np.where(deg < PYLON, 1, 0.15)
        tone = 1 + 0.10 * noise(9, 5) + 0.07 * streak + 0.05 * wear * noise(150, 90)
        chips = noise(260, 160) > 1 - 0.525 * wear  # small worn spots
        base = base * tone[..., None]
        base[chips] = base[chips] * 1.35 + 0.03
        c = sheet.raster(sheet.col, None)
        a = c[..., 3:]
        y1, x1 = min(y0 + sheet.h, H), min(x0 + sheet.w, W)
        part = out[y0:y1, x0:x1]
        cut = np.s_[:y1 - y0, :x1 - x0]
        part[..., :3] = (base * (1 - a) + c[..., :3] * a)[cut]
        part[..., 3] = sheet.raster(sheet.hgt, "#808080")[..., 0][cut] + 0.02 * wear * noise(120, 80)[cut]
        shine = sheet.raster(sheet.gloss, "#808080")[..., 0]
        part[..., 4] = np.clip(0.52 + 0.14 * streak - (shine - 0.502) * 0.9, 0.06, 1)[cut]
    return out, p


def paint_pod(path, name):
    doc, blob = read_glb(path)
    pos, nor = [], []
    for prim in doc["meshes"][0]["primitives"]:
        idx = accessor(doc, blob, prim["indices"]).ravel()
        pos.append(accessor(doc, blob, prim["attributes"]["POSITION"])[idx])
        nor.append(accessor(doc, blob, prim["attributes"]["NORMAL"])[idx])
    pos, nor = np.concatenate(pos).astype(np.float32), np.concatenate(nor).astype(np.float32)
    (ax, ay), r = PODS[name]["axis"], PODS[name]["r"]
    z0, length = pos[:, 2].min(), float(np.ptp(pos[:, 2]))
    maps, p = pod_maps(name, length)
    x, y, u = pos[:, 0] - ax, pos[:, 1] - ay, pos[:, 2] - z0
    tri = lambda a: a.reshape(-1, 3, *a.shape[1:])
    face = np.cross(tri(pos)[:, 1] - tri(pos)[:, 0], tri(pos)[:, 2] - tri(pos)[:, 0])
    face *= np.sign((face * tri(nor).sum(axis=1)).sum(axis=1))[:, None]
    face /= np.maximum(np.linalg.norm(face, axis=1, keepdims=True), 1e-12)
    mid = np.column_stack([x, y]).reshape(-1, 3, 2).mean(axis=1)
    out = (face[:, :2] * mid).sum(axis=1) / np.maximum(np.linalg.norm(mid, axis=1), 1e-6)
    ends = np.where(face[:, 2] < -0.75, 1, np.where(face[:, 2] > 0.75, 2, 0))
    inside = (ends == 0) & (out < -0.15)
    turn = np.arctan2(x, -y).reshape(-1, 3)
    wrap = np.ptp(turn, axis=1) > math.pi  # across the joint on top
    turn[wrap] += np.where(turn[wrap] < 0, 2 * math.pi, 0)
    px = np.empty((len(pos), 2), dtype=np.float32)
    kind = np.repeat(ends, 3)
    for sheet, k, x0, y0, a, b in ((p.s, 0, 0, 0, u, -turn.ravel() * r), (p.n, 1, END_X, 0, -x, y),
                                   (p.t, 2, 1060, p.s.h + 14, x, y)):
        at = kind == k
        px[at] = np.column_stack([(a - sheet.u0) * sheet.k + x0, (sheet.v1 - b) * sheet.k + y0])[at]
    # A face across the top's joint runs past the drawing's edge: held at it (the pylon hides it).
    s_at = kind == 0
    px[s_at, 1] = np.clip(px[s_at, 1], 1, p.s.h - 1)
    px[np.repeat(inside, 3)] = (DARK[0], DARK[1])
    uv = px / (W, H)
    write(path, doc, pos, nor, uv.astype(np.float32), maps)
    bc7(path, "pod_albedo", pack=True)  # BC1's steps show as coloured blotches on this dark, smooth paint


def png(img, size=None):
    """[h, w, 3], 0..1, as PNG bytes."""
    raw = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    return subprocess.run(["magick", "-size", "%dx%d" % raw.shape[1::-1], "-depth", "8", "rgb:-",
                           *(["-resize", "%dx%d!" % size] if size else []), "PNG24:-"], input=raw.tobytes(),
                          check=True, stdout=subprocess.PIPE).stdout


def write(path, doc, pos, nor, uv, maps):
    """The store as one surface: colour, and for five-layer `maps` (colour, relief, roughness) the normal and
    occlusion / roughness / metal maps at half its size."""
    _, first, back = np.unique(np.column_stack([pos, nor, uv]).round(5), axis=0, return_index=True, return_inverse=True)
    pos, nor, uv, back = pos[first], nor[first], uv[first], back.ravel().astype(np.uint16)
    pics = [png(maps[..., :3], (W, H))]
    if maps.shape[2] == 5:
        hgt = maps[..., 3].reshape(H // 2, 2, W // 2, 2).mean(axis=(1, 3))
        gy, gx = np.gradient(hgt)
        n = np.dstack([-gx * 1.5, gy * 1.5, np.ones_like(hgt)])
        rough = maps[..., 4].reshape(H // 2, 2, W // 2, 2).mean(axis=(1, 3))
        pics += [png(n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5),
                 png(np.dstack([np.ones_like(rough), rough, np.full_like(rough, 0.03)]))]
    chunks = [pos.tobytes(), nor.tobytes(), uv.tobytes(), back.tobytes(), *pics]
    view = lambda i, **k: {"bufferView": i, **k}
    doc["accessors"] = [
        view(0, componentType=5126, count=len(pos), type="VEC3", min=pos.min(axis=0).tolist(),
             max=pos.max(axis=0).tolist()),
        view(1, componentType=5126, count=len(pos), type="VEC3"),
        view(2, componentType=5126, count=len(pos), type="VEC2"),
        view(3, componentType=5123, count=len(back), type="SCALAR"),
    ]
    doc["bufferViews"] = [{} for _ in chunks]
    names = ("tank_albedo",) if len(pics) == 1 else ("pod_albedo", "pod_normal", "pod_orm")
    doc["images"] = [{"bufferView": 4 + i, "mimeType": "image/png", "name": n} for i, n in enumerate(names)]
    prim = doc["meshes"][0]["primitives"][0]
    prim["attributes"], prim["indices"], prim["material"] = {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, 3, 0
    doc["meshes"][0]["primitives"] = [prim]
    mat = doc["materials"][0]
    doc["materials"] = [mat]
    pbr = mat["pbrMetallicRoughness"]
    pbr.update(baseColorFactor=[1, 1, 1, 1], roughnessFactor=0.5)
    if len(pics) > 1:
        doc["textures"] = [{"source": i, "sampler": 0} for i in range(3)]
        doc["samplers"] = [{"magFilter": 9729, "minFilter": 9987}]
        pbr.update(baseColorTexture={"index": 0}, metallicRoughnessTexture={"index": 2}, roughnessFactor=1.0,
                   metallicFactor=1.0)
        mat["normalTexture"] = {"index": 1}
    write_glb(path, doc, chunks)
    print(path, len(pos), "vertices", len(back) // 3, "triangles", os.path.getsize(path), "bytes")


def main(path):
    name = os.path.splitext(os.path.basename(path))[0]
    if name in PODS:
        return paint_pod(path, name)
    doc, blob = read_glb(path)
    (prim,) = doc["meshes"][0]["primitives"]
    pos, nor = (accessor(doc, blob, prim["attributes"][k]) for k in ("POSITION", "NORMAL"))
    idx = accessor(doc, blob, prim["indices"]).ravel()
    pos, nor = pos[idx], nor[idx]
    z0, length = pos[:, 2].min(), np.ptp(pos[:, 2])
    mid = (pos.max(axis=0) + pos.min(axis=0)) / 2
    turn = np.arctan2(mid[0] - pos[:, 0], pos[:, 1] - mid[1]) / (2 * math.pi) + 0.5  # the top at 0.5
    t = turn.reshape(-1, 3)
    t[np.ptp(t, axis=1) > 0.5] += np.where(t[np.ptp(t, axis=1) > 0.5] < 0.5, 1, 0)  # across the joint underneath
    uv = np.column_stack([(pos[:, 2] - z0) / length, t.ravel()]).astype(np.float32)
    flat = nor.astype(np.float32)
    write(path, doc, pos, flat, uv, draw(length, math.pi * np.ptp(pos[:, 0])))


if __name__ == "__main__":
    for f in sys.argv[1:]:
        main(f)
