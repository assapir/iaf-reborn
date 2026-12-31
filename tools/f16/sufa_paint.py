# The F-16I Sufa's paint (sufa.py's `paint`; docs/f16i.md §8.1): its own texture set in place of FlightGear's livery.
# Every Sufa wears one factory pattern, different on the two sides. It is drawn here as flat drawings of the jet in
# metres (the left side, the right side and the top), traced from photographs laid flat on our model (SOURCES.md);
# the small details (stencils, panel lines, screw rows, grilles) are drawn the same way. The skin gets a new UV atlas
# (`unwrap`), and each of its texels looks its place up in the drawings. The F-16D Barak's paint (barak.py's `Paint`) is
# made here too: `paint` takes the jet's own pattern, colours and side details, as in `Paint` below.
#   python3 tools/f16/sufa_paint.py <dir>   # the drawings alone, as PNGs (needs numpy and rsvg-convert)
import math
import os
import subprocess
import sys
import tempfile

import numpy as np

SIZE = 4096
FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../crates/iaf-tools/fonts")

# The paints, sRGB (docs/f16i.md §8.1): FS 30219, 33531 and 34424 as they stand on in-service jets, faded. Their
# ratios are 407's and 421's in photographs whose white point was set on the grey underside.
TAN, SAND, GREEN = (0.625, 0.462, 0.298), (0.830, 0.738, 0.580), (0.690, 0.732, 0.575)
GREY, RADOME_GREY = (0.610, 0.645, 0.672), (0.420, 0.445, 0.460)
NOZZLE_UV = (0.4, 0.8)  # where every face of the nozzle maps to in FlightGear's livery (sufa.pw_nozzle)
NOZZLE_PLATES = 16  # FlightGear's nozzle-section.ac, one in 16
RADOME_Y = 4.97  # the radome's rear edge
FIELD = {"t": TAN, "g": GREEN, "s": SAND}

# The drawings' frames: px per m, then the ranges in metres. A side sheet is seen from outside (nose left on the
# left side, nose right on the right side), so that text reads.
Y0, Y1, Z0, Z1, X1 = -7.3, 6.9, -1.3, 3.5, 5.0

# The pattern: smooth closed curves through these points, painted in order over sand. Sides: (y, z); top: (x, y).
LEFT = [
    ("t", [(5.4, 0.75), (4.97, 0.29), (4.62, 0.36), (4.25, 0.33), (3.97, 0.29), (3.77, 0.24), (3.67, 0.10),
           (3.56, -0.02), (3.40, -0.12), (3.0, -0.3), (2.66, -0.12), (2.58, 0.12), (2.44, 0.36), (2.32, 0.62),
           (2.2, 1.0), (2.6, 1.9), (4.6, 1.5)]),  # the cockpit's side and the nose's top
    ("g", [(2.32, 0.64), (2.44, 0.36), (2.58, 0.12), (2.66, -0.14), (1.6, -0.4), (-0.35, -0.4), (-0.22, 0.1),
           (-0.16, 0.45), (-0.2, 0.66), (0.5, 0.70), (1.4, 0.66), (2.0, 0.9)]),  # behind it, through the tank's nose
    ("t", [(1.45, 0.62), (1.0, 0.68), (0.4, 0.735), (-0.12, 0.76), (-0.10, 1.0), (-0.09, 1.5), (1.2, 1.6),
           (1.7, 1.2)]),  # the spine behind the canopy
    ("g", [(-0.10, 0.70), (-0.09, 1.0), (-0.07, 1.4), (-0.66, 1.4), (-0.64, 1.0), (-0.60, 0.70)]),
    ("t", [(-1.52, -0.3), (-1.47, 0.2), (-1.48, 0.45), (-1.62, 0.63), (-2.0, 0.70), (-2.6, 0.64), (-3.2, 0.53),
           (-3.9, 0.36), (-4.4, 0.24), (-4.9, 0.33), (-5.12, 0.52), (-5.25, 0.8), (-7.6, 1.0), (-7.6, -0.6),
           (-3.0, -0.6)]),  # the arch over the tank's rear, back along the shelf and round the engine
    ("g", [(-1.90, -0.25), (-1.85, 0.25), (-1.96, 0.47), (-2.3, 0.53), (-2.8, 0.45), (-3.2, 0.31), (-3.42, 0.12),
           (-3.42, -0.25)]),
    ("t", [(-3.62, 1.5), (-3.52, 1.05), (-3.62, 0.90), (-3.88, 0.86), (-4.12, 0.95), (-4.28, 1.3), (-4.3, 1.6)]),
    ("t", [(-5.22, 0.55), (-5.30, 0.75), (-5.28, 0.93), (-5.36, 1.03), (-7.6, 1.05), (-7.6, 0.5)]),
]
RIGHT = [
    ("t", [(5.4, 0.75), (4.97, 0.33), (4.6, 0.42), (4.25, 0.38), (4.05, 0.27), (3.93, 0.12), (3.80, -0.02),
           (3.65, -0.16), (3.2, -0.3), (2.88, -0.14), (2.80, 0.08), (2.70, 0.32), (2.56, 0.55), (2.45, 1.0),
           (2.6, 1.9), (4.6, 1.5)]),
    ("g", [(2.54, 0.57), (2.70, 0.32), (2.80, 0.08), (2.88, -0.16), (2.0, -0.5), (0.95, -0.4), (0.90, 0.1),
           (0.92, 0.5), (1.02, 0.68), (1.5, 0.66), (2.1, 0.9)]),
    ("t", [(0.10, -0.4), (0.06, 0.1), (0.02, 0.45), (0.04, 0.72), (0.55, 0.74), (0.56, 0.45), (0.60, 0.1),
           (0.66, -0.4)]),
    ("t", [(1.45, 0.72), (0.6, 0.72), (-0.05, 0.76), (-0.22, 1.0), (-0.25, 1.5), (1.2, 1.6), (1.7, 1.2)]),
    ("t", [(-0.80, -0.4), (-0.80, 0.1), (-0.76, 0.40), (-0.66, 0.60), (-0.62, 0.78), (-0.74, 1.0), (-0.72, 1.4),
           (-2.02, 1.4), (-2.03, 1.0), (-1.95, 0.70), (-1.62, 0.6), (-1.58, 0.3), (-1.62, -0.4)]),
    ("g", [(-1.60, -0.4), (-1.56, 0.2), (-1.60, 0.55), (-1.78, 0.68), (-2.04, 0.78), (-2.05, 1.05), (-2.02, 1.4),
           (-2.60, 1.4), (-2.60, 1.05), (-2.62, 0.75), (-3.0, 0.55), (-3.38, 0.40), (-3.55, 0.12), (-3.5, -0.4)]),
    ("t", [(-3.36, 0.44), (-3.8, 0.28), (-4.3, 0.21), (-4.72, 0.30), (-4.98, 0.50), (-5.15, 0.8), (-7.6, 1.0),
           (-7.6, -0.6), (-3.5, -0.6), (-3.52, 0.1)]),
    ("t", [(-5.05, 0.5), (-5.08, 0.75), (-5.03, 0.95), (-5.1, 1.03), (-7.6, 1.05), (-7.6, 0.5)]),
]
TOP = [
    ("t", [(-0.9, 0.25), (-1.45, 0.05), (-1.75, 0.32), (-2.6, 0.5), (-3.05, -0.75), (-2.70, -0.92), (-2.42, -1.12),
           (-2.22, -1.5), (-2.11, -2.05), (-2.06, -2.7), (-2.12, -3.4), (-1.5, -3.7), (-0.9, -3.4)]),  # left wing
    ("g", [(-0.9, -1.85), (-1.30, -1.88), (-1.42, -2.1), (-1.36, -2.7), (-1.42, -3.5), (-0.9, -3.6)]),
    ("g", [(-3.02, -3.6), (-2.92, -3.0), (-2.72, -2.55), (-2.56, -2.1), (-2.60, -1.65), (-2.74, -1.35),
           (-3.05, -1.05), (-3.4, -0.7), (-4.4, -0.7), (-4.6, -3.7)]),
    ("t", [(-3.58, -3.7), (-3.68, -3.0), (-3.62, -2.6), (-3.45, -2.2), (-3.43, -1.95), (-3.60, -1.72),
           (-3.95, -1.58), (-4.3, -1.4), (-5.2, -1.4), (-5.2, -3.8)]),
    ("t", [(4.4, -1.0), (3.9, -1.45), (3.65, -1.9), (3.52, -2.4), (3.58, -3.0), (3.6, -3.7), (3.18, -3.7),
           (3.30, -3.0), (3.38, -2.5), (3.34, -2.0), (3.10, -1.68), (2.70, -1.52), (2.10, -1.26), (1.70, -0.95),
           (1.53, -0.55), (1.52, 0.05), (1.62, 0.55), (2.6, 0.6)]),  # the right wing: along the leading edge
    ("g", [(5.2, -1.0), (4.02, -1.5), (3.72, -1.95), (3.58, -2.45), (3.62, -3.0), (3.6, -3.8), (5.2, -3.8)]),
    ("t", [(1.42, -1.5), (1.80, -1.65), (1.97, -2.0), (1.88, -2.35), (1.62, -2.58), (1.42, -2.65), (1.0, -2.6),
           (1.0, -1.5)]),
    ("g", [(-0.8, -7.2), (-1.32, -6.6), (-1.32, -5.6), (-1.46, -5.1), (-1.66, -4.7), (-1.72, -4.3), (-0.8, -4.0)]),
    ("t", [(-1.78, -7.2), (-1.74, -6.6), (-1.55, -6.15), (-1.57, -5.75), (-1.82, -5.45), (-2.24, -5.30),
           (-2.75, -5.35), (-3.6, -5.3), (-3.6, -7.2)]),  # the left stabilator's dome
    ("g", [(0.8, -7.2), (1.34, -6.6), (1.42, -5.9), (1.46, -5.3), (1.40, -4.6), (1.2, -4.1), (0.8, -4.0)]),
    ("t", [(1.58, -7.2), (1.60, -6.6), (1.72, -6.15), (2.02, -5.95), (2.20, -5.65), (2.32, -5.1), (3.6, -4.8),
           (3.6, -7.2)]),
]
ROUNDELS = [(2.42, -1.95, 1), (-2.46, -1.95, 1), (-3.673, -2.234, -1)]  # x, y, on the upper (1) or lower side
ROUNDEL_M = 0.56
STAR_BLUE = (0.05, 0.36, 0.66)


def hexa(c):
    return "#%02x%02x%02x" % tuple(round(255 * min(max(v, 0), 1)) for v in c)


class Sheet:
    """A flat drawing in metres: `col` paints colour, `hgt` relief (grey 128 the skin, darker cut, lighter raised)
    and `gloss` shine (grey 128 the paint's own, lighter smoother)."""

    def __init__(self, k, u0, u1, v0, v1, flip=False):
        self.k, self.u0, self.u1, self.v0, self.v1, self.flip = k, u0, u1, v0, v1, flip
        self.w, self.h = int((u1 - u0) * k), int((v1 - v0) * k)
        self.field, self.col, self.hgt, self.gloss = [], [], [], []
        self.back = SAND  # under the pattern

    def uv(self, p):
        u, v = p
        return ((self.u1 - u) if self.flip else (u - self.u0)) * self.k, (self.v1 - v) * self.k

    def path(self, pts, smooth=False, close=True):
        q = [self.uv(p) for p in pts]
        if not smooth:
            return "M" + "L".join("%.2f %.2f" % p for p in q) + ("Z" if close else "")
        n = len(q)
        at = (lambda i: q[i % n]) if close else (lambda i: q[min(max(i, 0), n - 1)])
        d = "M%.2f %.2f" % q[0]
        for i in range(n if close else n - 1):  # Catmull-Rom as Bezier curves
            a, b, c, e = at(i - 1), at(i), at(i + 1), at(i + 2)
            d += "C%.2f %.2f %.2f %.2f %.2f %.2f" % (b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6,
                                                     c[0] - (e[0] - b[0]) / 6, c[1] - (e[1] - b[1]) / 6, *c)
        return d + ("Z" if close else "")

    def fill(self, pts, colour, a=1.0, smooth=False, layer=None):
        (self.col if layer is None else layer).append('<path d="%s" fill="%s" fill-opacity="%.2f"/>' %
                                                      (self.path(pts, smooth), hexa(colour), a))

    def stroke(self, pts, width, colour, a=1.0, smooth=False, close=False, layer=None, dash=""):
        (self.col if layer is None else layer).append(
            '<path d="%s" fill="none" stroke="%s" stroke-opacity="%.2f" stroke-width="%.2f"%s/>' %
            (self.path(pts, smooth, close), hexa(colour), a, width * self.k,
             ' stroke-dasharray="%s"' % " ".join("%.2f" % (float(x) * self.k) for x in dash.split()) if dash else ""))

    def line(self, pts, a=0.42, smooth=False, close=False, width=0.004):
        """A panel joint: a thin cut, its dirt a little darker than the paint."""
        self.stroke(pts, width, (0.13, 0.11, 0.09), a, smooth, close)
        self.stroke(pts, width * 1.5, (0.18,) * 3, 1.0, smooth, close, self.hgt)

    def screws(self, pts, step=0.032, r=0.0042, close=False, a=0.36):
        """A row of screw heads along a line."""
        pts = list(pts) + ([pts[0]] if close else [])
        for (u0, v0), (u1, v1) in zip(pts, pts[1:]):
            n = max(1, round(math.hypot(u1 - u0, v1 - v0) / step))
            for i in range(n):
                self.dot((u0 + (u1 - u0) * i / n, v0 + (v1 - v0) * i / n), r, (0.12, 0.10, 0.09), a, cut=0.3)

    def dot(self, p, r, colour, a=1.0, cut=None):
        c = '<circle cx="%.2f" cy="%.2f" r="%.2f" fill="%%s" fill-opacity="%%.2f"/>' % (*self.uv(p), r * self.k)
        self.col.append(c % (hexa(colour), a))
        if cut is not None:
            self.hgt.append(c % (hexa((cut,) * 3), 1))

    def rrect(self, u, v, w, h, r=0.05, n=5):
        """A rectangle with round corners, its centre (u, v), as points."""
        out = []
        for cu, cv, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
            for i in range(n):
                t = math.radians(a0 + 90 * i / (n - 1))
                out.append((u + cu * (w / 2 - r) + r * math.cos(t), v + cv * (h / 2 - r) + r * math.sin(t)))
        return out

    def panel(self, u, v, w, h, r=0.05, screws=True, a=0.4, tone=0.0):
        """An access panel: its joint, a row of screws inside it, its own slightly different tone."""
        p = self.rrect(u, v, w, h, min(r, w / 2, h / 2))
        if tone:
            self.fill(p, (1.0,) * 3 if tone > 0 else (0.0,) * 3, abs(tone))
        self.line(p, a, close=True)
        if screws:
            i = 0.018
            self.screws(self.rrect(u, v, w - 2 * i, h - 2 * i, max(min(r, w / 2, h / 2) - i, 0.004)), 0.036, close=True)

    def ring(self, u, v, ru, rv, width, colour, a=1.0, dash="", layer=None):
        n = 28
        self.stroke([(u + ru * math.cos(2 * math.pi * i / n), v + rv * math.sin(2 * math.pi * i / n))
                     for i in range(n)], width, colour, a, False, True, layer, dash)

    def text(self, u, v, h, lines, colour, a=1.0, turn=0.0, weight="bold", anchor="start", lead=1.45, squash=0.85,
             font="Noto Sans Mono"):
        """Lines of text, the first one's foot at (u, v), capitals `h` m tall."""
        x, y = self.uv((u, v))
        size = h * self.k / 0.714
        for i, t in enumerate(lines):
            self.col.append(
                '<text transform="translate(%.2f %.2f) rotate(%.1f) translate(0 %.2f) scale(%.2f 1)" font-size="%.2f" '
                'font-family="%s" font-weight="%s" text-anchor="%s" fill="%s" fill-opacity="%.2f">%s</text>'
                % (x, y, turn, i * h * self.k * lead, squash, size, font, weight, anchor, hexa(colour), a, t))

    def raster(self, items, back, blur=0.0):
        """Items to an array [h, w, 4], 0..1; `blur` in metres."""
        with tempfile.TemporaryDirectory() as d:
            conf = os.path.join(d, "fonts.conf")
            with open(conf, "w") as f:
                f.write('<?xml version="1.0"?><fontconfig><dir>%s</dir><cachedir>%s</cachedir></fontconfig>' %
                        (FONTS, d))
            svg, raw = os.path.join(d, "s.svg"), os.path.join(d, "s.png")
            with open(svg, "w") as f:
                f.write('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d"><defs><filter id="b" x="0" '
                        'y="0" width="1" height="1"><feGaussianBlur stdDeviation="%.2f" color-interpolation-filters='
                        '"sRGB"/></filter></defs><g%s>%s%s</g></svg>' %
                        (self.w, self.h, blur * self.k, ' filter="url(#b)"' if blur else "",
                         '<rect width="100%%" height="100%%" fill="%s"/>' % back if back else "", "".join(items)))
            subprocess.run(["rsvg-convert", "--unlimited", svg, "-o", raw], check=True,
                           env={**os.environ, "FONTCONFIG_FILE": conf})
            return read_png(raw)

    def render(self):
        return {"field": self.raster(self.field, hexa(self.back), 0.011)[..., :3],
                "col": self.raster(self.col, None),
                "hgt": self.raster(self.hgt, "#808080")[..., 0], "gloss": self.raster(self.gloss, "#808080", 0.004)[..., 0]}


def read_png(path):
    try:
        import bpy
        img = bpy.data.images.load(path)
        img.colorspace_settings.name = "Non-Color"
        img.alpha_mode = 'CHANNEL_PACKED'
        a = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
        img.pixels.foreach_get(a)
        a = a.reshape(img.size[1], img.size[0], 4)[::-1].copy()
        bpy.data.images.remove(img)
        return a
    except ImportError:
        w, h = map(int, subprocess.check_output(["magick", "identify", "-format", "%w %h", path]).split())
        return np.frombuffer(subprocess.check_output(["magick", path, "-depth", "8", "rgba:-"]),
                             np.uint8).reshape(h, w, 4).astype(np.float32) / 255


# --- the small details ------------------------------------------------------------------------------------------

YELLOW, PLATE, RED = (0.86, 0.64, 0.11), (0.15, 0.21, 0.29), (0.86, 0.33, 0.24)
FAINT = (0.23, 0.20, 0.20)


def triangle(s, u, v, w):
    """The faded red ejection-seat triangle, DANGER along its three sides; (u, v) the middle of its top edge."""
    h = w * 0.95
    d = -1 if s.flip else 1  # to the right as seen
    s.fill([(u - w / 2, v), (u + w / 2, v), (u, v - h)], RED, 0.92)
    s.text(u, v - h * 0.27, h * 0.115, ["EJECTION", "SEAT"], (0.25, 0.13, 0.13), 0.9, anchor="middle")
    s.text(u, v + h * 0.06, h * 0.11, ["DANGER"], RED, 0.85, anchor="middle", squash=1.3)
    s.text(u - d * w * 0.40, v - h * 0.50, h * 0.11, ["DANGER"], RED, 0.85, 62, anchor="middle", squash=1.3)
    s.text(u + d * w * 0.40, v - h * 0.50, h * 0.11, ["DANGER"], RED, 0.85, -62, anchor="middle", squash=1.3)


def unread(s, u, v, h, widths):
    """Lines of small print no photograph shows the words of: rows of dashes, centred on u."""
    for i, w in enumerate(widths):
        z = v - i * h * 1.65
        s.stroke([(u - w / 2, z), (u + w / 2, z)], h * 0.6, FAINT, 0.45, dash="0.012 0.005")


def nose_side(s, d, warning=True):
    """The nose and cockpit side; `d` +1 where aft is to the right as seen (the left side), -1 on the right side.
    Places from 421 (left) and 846 (right), read off the photographs laid flat; wording as they show it. The sensor
    blister on it is `blister`. `warning`: the side has the canopy remover's plate."""
    # The rescue arrow, its handle's door and the two plates.
    tail, tip, zc, rise = 4.10, 3.57, 0.100, 0.070
    w, head, hw = 0.040, 0.15, 0.080
    n = (rise / math.hypot(tail - tip, rise), (tail - tip) / math.hypot(tail - tip, rise))
    at = lambda t, o: (tail + (tip - tail) * t + o * n[0], zc - rise / 2 + rise * t + o * n[1])
    neck = 1 - head / (tail - tip)
    arrow = [at(0, w), at(neck, w), at(neck, hw), at(1, 0), at(neck, -hw), at(neck, -w), at(0, -w)]
    s.fill(arrow, YELLOW)
    s.stroke(arrow, 0.007, (0.16, 0.17, 0.2), 0.9, close=True)
    ang = -math.degrees(math.atan2(rise, tail - tip)) * d
    s.text(*at(0.37, -0.024), 0.048, ["RESCUE"], (0.13, 0.13, 0.15), 1, ang, anchor="middle", squash=1.05)
    s.fill(s.rrect(3.49, 0.155, 0.085, 0.125, 0.022), YELLOW)
    s.line(s.rrect(3.49, 0.155, 0.085, 0.125, 0.022), 0.6, close=True)
    s.dot((3.49, 0.17), 0.012, (0.35, 0.26, 0.05), 0.8, 0.35)
    left = lambda u, w: u + w / 2 if d > 0 else u - w / 2  # where a line of text starts
    s.fill(s.rrect(3.14, 0.118, 0.57, 0.118, 0.004), PLATE, 0.94)
    s.text(left(3.14, 0.55), 0.141, 0.022, ["1. PUSH BUTTON TO OPEN DOOR", "2. PULL RING OUT 6 FEET TO",
                                         "   JETTISON CANOPY"], YELLOW, 0.95, squash=0.93)
    if warning:
        yw = 2.24 if d > 0 else 2.12
        s.fill(s.rrect(yw, 0.215, 0.64, 0.112, 0.004), PLATE, 0.94)
        s.text(left(yw, 0.62), 0.236, 0.021, ["WARNING: THIS AIRCRAFT CONTAINS", "A CANOPY REMOVER CONTAINING",
                                             "AN EXPLOSIVE CHARGE"], YELLOW, 0.95, squash=0.93)
    triangle(s, 2.80, 0.365, 0.21)
    unread(s, 3.10, 0.335, 0.021, (0.12, 0.30))  # the type and the serial number
    s.text(left(3.10, 0.36), 0.268, 0.021, ["SERVICE WITH GRADE JP-8", "FUEL PER MIL-DTL-83133"], FAINT, 0.72, squash=0.9,
           lead=1.6)
    # The ambient sensing port and the static port, each in its dashed red ring.
    s.ring(3.80, 0.29, 0.050, 0.078, 0.007, RED, 0.8, "0.045 0.02")
    s.dot((3.80, 0.31), 0.006, (0.1, 0.1, 0.1), 0.8, 0.2)
    s.dot((3.80, 0.27), 0.006, (0.1, 0.1, 0.1), 0.8, 0.2)
    unread(s, 3.60, 0.335, 0.012, (0.22, 0.14, 0.12, 0.20))
    s.ring(4.20, -0.085, 0.046, 0.050, 0.006, RED, 0.75, "0.04 0.02")
    s.dot((4.20, -0.085), 0.006, (0.1, 0.1, 0.1), 0.9, 0.2)
    s.text(4.20, -0.165, 0.013, ["STATIC PRESSURE", "DO NOT PLUG OR", "DEFORM HOLES"], FAINT, 0.6, anchor="middle",
           lead=1.5)
    # The radome: its edge, the lightning strips, DO NOT PAINT along the edge.
    s.line([(RADOME_Y, z / 10) for z in range(-6, 8)], 0.75, width=0.007)
    for z0, z1 in ((0.10, 0.02), (0.255, 0.115), (-0.08, -0.07)):
        s.stroke([(RADOME_Y + 0.12, z0), (RADOME_Y + 1.0, z1)], 0.007, (0.23, 0.24, 0.25), 0.75)
        s.stroke([(RADOME_Y + 0.12, z0), (RADOME_Y + 1.0, z1)], 0.009, (0.75,) * 3, 1, layer=s.hgt)
    s.text(RADOME_Y + (0.028 if d > 0 else 0.05), 0.075 if d < 0 else -0.19, 0.022, ["DO NOT PAINT"], (0.86,) * 3, 0.9,
           -90 if d > 0 else 90, squash=1.0)
    s.screws([(RADOME_Y - 0.03, z / 10) for z in range(-5, 6)], 0.05, 0.005)
    # The sill under the canopy, the frames of the skin, the screw rows round the front deck.
    s.line([(4.27, 0.50), (4.17, 0.355), (3.0, 0.425), (2.0, 0.475), (1.1, 0.53)], 0.62)
    s.screws([(4.13, 0.385), (3.0, 0.452), (2.0, 0.502), (1.15, 0.55)], 0.06)
    s.screws([(4.93, 0.33), (4.6, 0.41), (4.24, 0.40)], 0.022, 0.0035)
    s.screws([(4.93, 0.30), (4.6, 0.375), (4.22, 0.365)], 0.022, 0.0035)
    s.line([(3.97, 0.36), (3.90, 0.2), (3.93, 0.0), (3.98, -0.3)], 0.3)
    s.line([(4.30, -0.02), (4.30, -0.4)], 0.3)
    s.line([(3.40, 0.40), (3.42, -0.05)], 0.22)
    s.line([(2.62, 0.45), (2.64, -0.05)], 0.25)
    s.panel(3.98, -0.18, 0.34, 0.13, 0.02, a=0.3)
    for y in (3.02, 3.30):
        s.fill(s.rrect(y, -0.032, 0.07, 0.014, 0.002), PLATE, 0.8)


def blister(s):
    """The sensor blister's grey frame and the raised fairing behind it (its glass dome and light: sufa.py)."""
    frame = [(4.82, 0.13), (4.80, 0.23), (4.68, 0.285), (4.36, 0.315), (4.295, 0.29), (4.31, 0.10), (4.36, -0.015),
             (4.56, -0.03), (4.75, 0.02)]
    s.fill(frame, (0.50, 0.53, 0.55), 1.0, True)
    s.stroke(frame, 0.012, (0.62, 0.60, 0.55), 0.8, True, True)
    s.stroke(frame, 0.016, (0.72,) * 3, 1, True, True, s.hgt)
    s.fill(frame, (0.78,) * 3, 1, True, s.gloss)
    light = [(4.50, 0.035), (4.375, 0.262), (4.35, 0.255), (4.36, 0.03)]
    s.fill(light, (0.66, 0.74, 0.77), 1)
    s.stroke(light, 0.012, (0.30, 0.33, 0.35), 0.9, close=True)
    s.fill(light, (0.95,) * 3, layer=s.gloss)
    s.screws([(4.80, 0.05), (4.60, -0.012), (4.38, 0.0), (4.325, 0.12), (4.315, 0.28), (4.66, 0.27)], 0.07, 0.006)
    s.line([(4.31, 0.30), (4.05, 0.265), (3.93, 0.20), (3.96, 0.155), (4.12, 0.09), (4.32, 0.05)], 0.5, True)


def tank_side(s, d):
    """The conformal tank's outside."""
    s.line([(1.04, 0.50), (1.035, 0.40), (1.03, 0.10), (1.06, -0.05)], 0.75, True, width=0.008)
    for e in (0.028, -0.028):  # the fairing's riveted joint
        s.screws([(1.04 + e, 0.50), (1.035 + e, 0.40), (1.03 + e, 0.10)], 0.035, 0.005, a=0.5)
    s.screws([(1.62, 0.33), (1.10, 0.35)], 0.03, 0.005, a=0.4)
    s.line([(1.70, 0.47), (1.69, 0.40), (1.62, 0.34)], 0.55)
    triangle(s, 1.28, 0.30, 0.21)
    tones = (0.05, -0.05, 0.03, -0.04, 0.06, 0.0, -0.05, 0.04, -0.03)
    grille = 0.33
    ys = [0.63, 0.05, -0.37, -0.62, -1.10, -1.70, -2.05, -2.45, -2.86] if d > 0 else \
        [0.76, 0.30, -0.18, -0.52, -0.98, -1.36, -1.86, -2.35, -2.78]
    for y, t in zip(ys, tones):
        zc = 0.37 - max(0.0, -y - 1.2) * 0.06
        s.panel(y, zc, 0.24, 0.27 if y > -2.3 else 0.22, 0.06, a=0.30, tone=t)
    if d > 0:  # the air outlet, on the left tank only (421, 407): a grey frame screwed on, a dark mesh behind it
        y, z, w, h = grille, 0.38, 0.255, 0.32
        for r, a in ((0.075, 0.10), (0.045, 0.12), (0.02, 0.16)):  # the rubbed, dusty paint round it
            s.fill(s.rrect(y, z, w + 2 * r, h + 2 * r, 0.02 + r), (0.80, 0.77, 0.62), a)
        for i in range(6):  # soot drawn aft
            s.fill(s.rrect(y - 0.012 * i, z - 0.004 * i, w - 0.01 * i, h - 0.03 * i, 0.03), (0.20, 0.19, 0.17), 0.035)
        s.stroke(s.rrect(y, z, w + 0.006, h + 0.006, 0.02), 0.010, (0.22, 0.22, 0.20), 0.55, close=True)
        s.fill(s.rrect(y, z, w, h, 0.016), (0.37, 0.37, 0.38))
        s.fill(s.rrect(y, z, w, h, 0.016), (0.62,) * 3, layer=s.hgt)
        # The opening: a tab reaches into each corner, the aft two wide with a bright fastener.
        f, b, t, u = y + w / 2, y - w / 2, z + h / 2, z - h / 2
        hole = [(f - 0.045, t - 0.024), (b + 0.088, t - 0.024), (b + 0.088, t - 0.070), (b + 0.022, t - 0.070),
                (b + 0.022, u + 0.070), (b + 0.088, u + 0.070), (b + 0.088, u + 0.024), (f - 0.045, u + 0.024),
                (f - 0.045, u + 0.095), (f - 0.022, u + 0.095), (f - 0.022, t - 0.095), (f - 0.045, t - 0.095)]
        s.fill(hole, (0.095, 0.095, 0.098))
        s.fill(hole, (0.25,) * 3, layer=s.hgt)
        s.fill(hole, (0.35,) * 3, layer=s.gloss)
        for i in range(1, 21):  # the mesh, its lower wires catching a little light
            v = f - 0.022 - i * 0.0108
            e = 0.097 if v > f - 0.045 else 0.026 if v > b + 0.088 else 0.072
            if v > b + 0.024:
                s.stroke([(v, u + e), (v, t - e)], 0.0030, (0.21, 0.21, 0.215), 0.40)
        for i in range(1, int((h - 0.05) / 0.0108) + 1):
            v = t - 0.024 - i * 0.0108
            e = min(t - v, v - u)
            s.stroke([(b + (0.024 if e > 0.070 else 0.090), v), (f - (0.024 if e > 0.095 else 0.047), v)], 0.0030,
                     (0.23, 0.23, 0.235), 0.25 + 0.012 * i)
        s.stroke([(b + 0.090, t - 0.030), (f - 0.047, t - 0.030)], 0.014, (0.05, 0.05, 0.055), 0.7)  # the frame's shade
        s.stroke([(f - 0.027, t - 0.097), (f - 0.027, u + 0.097)], 0.010, (0.05, 0.05, 0.055), 0.6)
        s.stroke([(b + 0.012, t - 0.004), (f - 0.012, t - 0.004)], 0.004, (0.55, 0.55, 0.55), 0.6)  # its worn upper edge
        for v in (t - 0.045, u + 0.045):
            s.dot((b + 0.062, v), 0.0125, (0.66, 0.66, 0.65), 0.95)
            s.dot((b + 0.062, v), 0.0050, (0.25, 0.25, 0.25), 0.9)
            for e in (b + 0.022, f - 0.022):
                s.dot((e, v), 0.0055, (0.56, 0.56, 0.56), 0.9)
        # The filler, in the stain round it.
        for r, a in ((0.115, 0.10), (0.095, 0.14), (0.07, 0.16)):
            s.dot((-2.16, 0.26), r, (0.25, 0.25, 0.22), a)
    s.ring(-2.16, 0.30, 0.024, 0.024, 0.010, (0.62, 0.22, 0.18), 0.85)
    for y in (-0.93, -1.48, -3.2):
        s.line([(y, 0.72), (y - 0.02, 0.4), (y, 0.05)], 0.32, True)


def spine_side(s, d):
    """The spine's side and the rear fuselage: frames, louvres, screwed covers."""
    for y in (0.10, -0.70, -1.45, -2.25, -3.18, -4.05):
        s.line([(y, 1.4), (y, 0.62)], 0.42)
        s.screws([(y - 0.022, 1.1), (y - 0.022, 0.70)], 0.045)
    for y, z in ((-0.30, 0.98), (-2.18, 0.99)):
        for i in range(3):
            s.stroke([(y - 0.03 * i, z - 0.035), (y - 0.03 * i - 0.014, z + 0.035)], 0.010, (0.14, 0.12, 0.11), 0.85)
    s.line([(0.9, 0.80), (-0.7, 0.765), (-4.3, 0.70), (-5.3, 0.66)], 0.30)
    for y, w, h, z in ((-3.75, 0.50, 0.20, 0.84), (-4.75, 0.45, 0.20, 0.80)):
        s.panel(y, z, w, h, 0.03, a=0.32)
    # The rear fuselage: round and oblong covers, the frame before the engine's bay.
    for y, z, w, h in ((-3.95, 0.50, 0.24, 0.15), (-4.42, 0.47, 0.16, 0.16), (-4.70, 0.30, 0.17, 0.17),
                       (-4.02, 0.26, 0.40, 0.10)):
        s.panel(y, z, w, h, 0.07, a=0.30)
    s.line([(-5.06, 0.8), (-5.02, 0.5), (-5.05, 0.2), (-5.0, -0.2)], 0.45)
    s.screws([(-5.09, 0.75), (-5.05, 0.5), (-5.08, 0.2)], 0.04)
    s.dot((-3.98, 0.12), 0.018, (0.12, 0.12, 0.12), 0.85, 0.25)


def gun(s):
    """The M61's port behind the cockpit, on the left only: the vented teardrop, its slots and the soot behind it."""
    port = [(2.30, 0.03), (2.18, 0.085), (1.98, 0.105), (1.78, 0.085), (1.62, 0.04), (1.74, 0.0), (1.98, -0.015),
            (2.20, -0.005)]
    s.line(port, 0.65, True, True, 0.007)
    s.fill(port, (0.60,) * 3, 1, True, s.hgt)
    s.fill([(2.02, 0.055), (1.93, 0.085), (1.83, 0.075), (1.80, 0.045), (1.86, 0.02), (1.97, 0.02)],
           (0.09, 0.085, 0.08), 1, True)
    for i in range(3):
        s.stroke([(1.79 - 0.035 * i, 0.02), (1.775 - 0.035 * i, 0.075)], 0.012, (0.10, 0.09, 0.085), 0.95)
    for i, (n, w, a) in enumerate(((0.55, 0.05, 0.13), (0.95, 0.045, 0.09), (1.5, 0.035, 0.06), (0.35, 0.03, 0.2))):
        s.fill([(1.86, 0.045 + w), (1.86 - n, 0.07 + w * 0.5), (1.86 - n * 1.1, 0.06), (1.86, 0.045 - w)],
               (0.12, 0.10, 0.09), a, True)


def belly_side(s, d):
    """What a side drawing holds below the wing: the intake and the grey fuselage (the numbers are the game's)."""
    s.line([(1.75, -0.35), (1.70, -1.1)], 0.3)
    s.line([(0.35, -0.2), (0.35, -1.2)], 0.35)
    s.line([(-2.95, -0.1), (-2.95, -1.0)], 0.35)
    s.screws([(0.38, -0.25), (0.38, -1.1)], 0.045)
    s.stroke([(-3.55, 0.0), (-3.55, -0.62)], 0.028, (0.75, 0.33, 0.16), 0.75)  # the engine access stripe
    for y, z, w, h in ((0.0, -0.45, 0.42, 0.20), (-3.9, -0.35, 0.4, 0.22),
                       (-4.55, -0.30, 0.34, 0.26)):
        s.panel(y, z, w, h, 0.03, a=0.32)


def fin(s, d):
    """The fin's joints, the rudder's hinge line."""
    # ponytail: the fin's art itself stays sufa.fin_art, evaluated per texel.
    s.line([(-5.62, 1.10), (-6.45, 3.05)], 0.5)
    s.screws([(-5.55, 1.10), (-6.38, 3.05)], 0.04)
    s.line([(-4.55, 1.12), (-6.05, 1.10)], 0.35)
    s.line([(-5.95, 2.98), (-6.85, 2.98)], 0.45)
    s.screws([(-5.2, 1.65), (-5.85, 1.65)], 0.035)
    s.screws([(-5.6, 2.30), (-6.12, 2.30)], 0.035)
    s.panel(-5.05, 1.30, 0.26, 0.14, 0.03, a=0.3)


def top(s):
    """The upper side: spine deck, wings, stabilators. (x, y), the nose to the right of the sheet's v axis."""
    # The deck between the radome and the windscreen: screw rows in an arc.
    # The spine: two round covers behind the canopy, the refuelling marks and door plate.
    for x, y, r in ((0.10, 0.62, 0.035), (-0.06, 0.36, 0.028), (0.13, 0.36, 0.028)):
        s.dot((x, y), r, (0.52, 0.55, 0.56), 1, 0.75)
        s.ring(x, y, r, r, 0.005, (0.2, 0.2, 0.2), 0.8)
    # The refuelling guide marks (407): three bars with their ends turned aft on a centre line, the plate, a bar aft.
    mark = (0.20, 0.20, 0.21)
    for y in (-0.10, -0.34, -0.57):
        s.stroke([(-0.20, y - 0.09), (-0.20, y), (0.20, y), (0.20, y - 0.09)], 0.026, mark, 0.95)
    s.stroke([(0, -0.10), (0, -0.57)], 0.026, mark, 0.95)
    s.stroke([(-0.24, -1.36), (0.24, -1.36)], 0.026, mark, 0.9)
    plate = [(-0.20, -0.62), (0.20, -0.62), (0.13, -1.06), (-0.13, -1.06)]
    s.fill(plate, (0.25, 0.26, 0.27))
    s.line(plate, 0.8, close=True, width=0.008)
    s.fill(plate, (0.62,) * 3, layer=s.hgt)
    s.stroke([(-0.14, -1.06), (-0.11, -1.20), (0, -1.27), (0.11, -1.20), (0.14, -1.06)], 0.018, mark, 0.9, smooth=True)
    s.ring(0.0, -2.00, 0.10, 0.10, 0.010, (0.30, 0.27, 0.24), 0.8)
    s.ring(0.0, -2.00, 0.06, 0.06, 0.006, (0.30, 0.27, 0.24), 0.6)
    s.fill([(-0.13, -1.62), (0.13, -1.62), (0.10, -1.84), (-0.10, -1.84)], (0.40, 0.41, 0.41), 0.9)
    for y in (0.10, -0.70, -1.45, -2.25, -3.18):
        s.line([(-0.4, y), (0.4, y)], 0.42)
        s.screws([(-0.35, y - 0.022), (0.35, y - 0.022)], 0.045)
    for x, y, up in ROUNDELS:
        if up > 0:
            roundel(s, x, y)
    for side in (-1, 1):  # over the wing's fuel cells: a no-step line and its small print
        s.stroke([(side * 1.60, -2.72), (side * 3.9, -2.92)], 0.006, (0.2, 0.18, 0.17), 0.35)
        unread(s, side * 2.9, -2.86, 0.030, (0.16,))


def roundel(s, x, y):
    r = ROUNDEL_M / 2
    s.dot((x, y), r, (0.86, 0.86, 0.83))
    star = []
    for i in range(12):  # two points fore and aft
        q = r * 0.76 / (1 if i % 2 == 0 else math.sqrt(3))
        a = math.radians(90 + 30 * i)
        star.append((x + q * math.cos(a), y + q * math.sin(a)))
    s.fill(star, STAR_BLUE)


def bottom(s):
    for x, y, up in ROUNDELS:
        if up < 0:
            roundel(s, x, y)


class Paint:
    """The Sufa's own part of the paint; another F-16's layer gives the same names (barak.py)."""
    left, right = LEFT, RIGHT
    field = FIELD  # the pattern's tan, green and sand; the sand lies under the rest
    blade = (-3.75, -3.1)  # the blade aerial's place on the spine, y
    tanks = True  # conformal tanks hide the body behind them
    half_relief = False  # the normal map at half of SIZE: 19 MB less in memory
    intake_lines = True  # FlightGear's panel lines on the intake's sides

    @staticmethod
    def side(s, d):
        belly_side(s, d)
        s.panel(1.05, -0.35, 0.20, 0.26, 0.03, a=0.32)
        s.fill(s.rrect(1.05, -0.33, 0.10, 0.17, 0.02), (0.13, 0.13, 0.14))  # the dark scoop behind the intake's lip
        nose_side(s, d)
        blister(s)
        tank_side(s, d)
        spine_side(s, d)


def drawings(jet=Paint):
    """The five sheets: left, right, top, bottom, fin (the fin's is in the side frame, both sides)."""
    out = {}
    for name, field, d in (("left", jet.left, 1), ("right", jet.right, -1)):
        s = Sheet(420, Y0, Y1, Z0, 1.6, flip=d > 0)
        for c, pts in field:
            s.fill(pts, jet.field[c], 1, True, s.field)
        jet.side(s, d)
        if d > 0:
            gun(s)
        else:
            for i in range(4):  # the right strake's four slits
                s.fill(s.rrect(2.40 + 0.045 * i, 0.115, 0.022, 0.038, 0.004), (0.07, 0.07, 0.07))
                s.fill(s.rrect(2.40 + 0.045 * i, 0.115, 0.022, 0.038, 0.004), (0.15,) * 3, layer=s.hgt)
        out[name] = s
    s = Sheet(260, -X1, X1, Y0, Y1)
    for c, pts in TOP:
        s.fill(pts, jet.field[c], 1, True, s.field)
    top(s)
    out["top"] = s
    s = Sheet(200, -X1, X1, Y0, Y1)
    bottom(s)
    out["bottom"] = s
    s = Sheet(300, Y0, -3.8, 0.9, Z1)
    fin(s, 1)
    out["fin"] = s
    for s in out.values():
        s.back = jet.field["s"]
    return out


def look(sheet, img, u, v):
    """The image at the points (u, v) in metres, bilinear."""
    x = ((sheet.u1 - u) if sheet.flip else (u - sheet.u0)) * sheet.k - 0.5
    y = (sheet.v1 - v) * sheet.k - 0.5
    x, y = np.clip(x, 0, sheet.w - 1.001), np.clip(y, 0, sheet.h - 1.001)
    i, j = x.astype(np.int32), y.astype(np.int32)
    fx, fy = (x - i).astype(np.float32), (y - j).astype(np.float32)
    if img.ndim == 3:
        fx, fy = fx[:, None], fy[:, None]
    return (img[j, i] * (1 - fx) + img[j, i + 1] * fx) * (1 - fy) + (img[j + 1, i] * (1 - fx) + img[j + 1, i + 1] * fx) * fy


def step(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unwrap(skin):
    """A new UV layout for the livery-painted faces of `skin`, no two on the same texels, the nose and the cockpit's
    sides (whose stencils are read from close by) larger, the landing gear and the engine's face smaller. Returns
    each triangle's corners (world), normals, its UVs in FlightGear's livery and in the new atlas."""
    import bpy
    bpy.ops.object.select_all(action='DESELECT')
    for o in skin:
        me = o.data
        old = me.uv_layers.active
        old.name = "livery"
        me.uv_layers.active = me.uv_layers.new(name="atlas")
        painted = np.array([bool(m) and m.name.startswith("ac_f16.png") for m in me.materials])
        idx = np.empty(len(me.polygons), dtype=np.int32)
        me.polygons.foreach_get("material_index", idx)
        me.vertices.foreach_set("select", np.zeros(len(me.vertices), dtype=bool))
        me.edges.foreach_set("select", np.zeros(len(me.edges), dtype=bool))
        me.polygons.foreach_set("select", painted[idx])
        o.select_set(True)
    bpy.context.view_layer.objects.active = skin[0]
    bpy.context.scene.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode='OBJECT')
    for o in skin:
        _scale_islands(o)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin_method='FRACTION', margin=5 / SIZE, shape_method='CONCAVE')
    bpy.ops.object.mode_set(mode='OBJECT')
    corners, normals, livery, atlas = [], [], [], []
    for o in skin:
        me, mw = o.data, o.matrix_world
        nm = mw.to_3x3().inverted().transposed()
        old, new = me.uv_layers["livery"].data, me.uv_layers["atlas"].data
        me.calc_loop_triangles()
        for t in me.loop_triangles:
            m = me.materials[t.material_index]
            if not (m and m.name.startswith("ac_f16.png")):
                continue
            corners.append([mw @ me.vertices[v].co for v in t.vertices])
            normals.append([(nm @ me.corner_normals[i].vector).normalized() for i in t.loops])
            livery.append([old[i].uv[:] for i in t.loops])
            atlas.append([new[i].uv[:] for i in t.loops])
        me.uv_layers.remove(me.uv_layers["livery"])
        me.uv_layers["atlas"].name = "UVMap"
    return tuple(np.array(a, dtype=np.float32) for a in (corners, normals, livery, atlas))


def art(u, v):
    """The parts of FlightGear's livery that are pictures of their own (the wheels, the struts, the engine's face)."""
    return ((u < 0.19) & (v < 0.403)) | ((v < 0.2) & (u < 0.66))


def _scale_islands(o):
    me = o.data
    uv = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers["atlas"].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    old = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers["livery"].data.foreach_get("uv", old)
    old = old.reshape(-1, 2)
    root = {}

    def find(k):
        while root.setdefault(k, k) != k:
            root[k] = root[root[k]]
            k = root[k]
        return k

    faces = [p for p in me.polygons if me.materials[p.material_index].name.startswith("ac_f16.png")]
    key = lambda i: (me.loops[i].vertex_index, round(float(uv[i, 0]), 5), round(float(uv[i, 1]), 5))
    for p in faces:
        a = find(key(p.loop_start))
        for i in p.loop_indices:
            root[find(key(i))] = a
    islands = {}
    for p in faces:
        islands.setdefault(find(key(p.loop_start)), []).append(p)
    for ps in islands.values():
        area = np.array([p.area for p in ps]) + 1e-9
        c = np.average([tuple(o.matrix_world @ p.center) for p in ps], axis=0, weights=area)
        n = np.abs(np.average([tuple(p.normal) for p in ps], axis=0, weights=area))
        loops = np.concatenate([list(p.loop_indices) for p in ps])
        k = 1.0
        if art(*old[loops].mean(axis=0)):
            k = 0.7
        elif 1.0 < c[1] < 4.97 and abs(c[2]) < 0.6 and n[0] > 0.3:
            k = 1.9
        elif c[2] > 0.02 and n[2] < 0.8 or c[1] > 1.0 and c[2] > 0:
            k = 1.3
        elif c[2] < -0.05 and n[2] > 0.7:
            k = 0.8
        mid = uv[loops].mean(axis=0)
        uv[loops] = mid + (uv[loops] - mid) * k
    me.uv_layers["atlas"].data.foreach_set("uv", uv.ravel())


def fill_atlas(corners, normals, livery, atlas):
    """Every covered texel of the atlas (row from the top): its place, normal and livery UV. Returns the texels'
    flat indices and those three."""
    idx, out = [], []
    ref = np.concatenate([corners, normals, np.dstack([livery, np.zeros_like(livery[..., :1])])], axis=2)
    for uv, val in zip(atlas, ref):
        p = np.column_stack([uv[:, 0], 1 - uv[:, 1]]) * SIZE - 0.5
        lo = np.maximum(np.floor(p.min(axis=0)).astype(int), 0)
        hi = np.minimum(np.ceil(p.max(axis=0)).astype(int) + 1, SIZE)
        d = (p[1, 1] - p[2, 1]) * (p[0, 0] - p[2, 0]) + (p[2, 0] - p[1, 0]) * (p[0, 1] - p[2, 1])
        if (hi <= lo).any() or abs(d) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        a = ((p[1, 1] - p[2, 1]) * (x - p[2, 0]) + (p[2, 0] - p[1, 0]) * (y - p[2, 1])) / d
        b = ((p[2, 1] - p[0, 1]) * (x - p[2, 0]) + (p[0, 0] - p[2, 0]) * (y - p[2, 1])) / d
        e = 0.7 / max(math.sqrt(abs(d)), 1.0)  # half a texel over the edge
        m = (a > -e) & (b > -e) & (a + b < 1 + e)
        a, b = a[m], b[m]
        idx.append(y[m] * SIZE + x[m])
        out.append((a[:, None] * val[0] + b[:, None] * val[1] + (1 - a - b)[:, None] * val[2]).astype(np.float32))
    idx, out = np.concatenate(idx), np.concatenate(out)
    idx, first = np.unique(idx, return_index=True)
    out = out[first]
    return idx, out[:, :3], out[:, 3:6] / np.linalg.norm(out[:, 3:6], axis=1, keepdims=True), out[:, 6:8]


def spread(img, done, steps):
    """The covered texels' values carried `steps` texels out into the gutters (read by the mipmaps)."""
    for _ in range(steps):
        near = np.zeros_like(img)
        n = np.zeros(done.shape, dtype=np.float32)
        for ax, sh in ((0, 1), (0, -1), (1, 1), (1, -1)):
            r = np.roll(done, sh, ax)
            near += np.roll(img, sh, ax) * r[..., None]
            n += r
        new = ~done & (n > 0)
        img[new] = near[new] / n[new][:, None]
        done = done | new
    return img


def paint(livery_px, skin, noise, bake_ao, fin_art, spine_z, jet=Paint):
    """An F-16's texture set: colour and normal map at SIZE, occlusion / roughness / metal at half of it, as arrays
    [h, w, 4] with rows from the bottom (Blender's). `livery_px`: FlightGear's livery, for the pictures of the wheels
    and struts and for its panel lines on the wings and the underside; `spine_z`: the
    spine's top before the fin."""
    corners, normals, luv, atlas = unwrap(skin)
    idx, pos, nor, luv = fill_atlas(corners, normals, luv, atlas)
    x, y, z = pos.T
    nx, _, nz = nor.T
    ax = np.abs(x)
    print("atlas: %d triangles, %.0f %% of the texels used" % (len(corners), 100 * len(idx) / SIZE ** 2))
    sheets = {k: (s, s.render()) for k, s in drawings(jet).items()}
    get = lambda name, layer, u, v: look(sheets[name][0], sheets[name][1][layer], u, v)

    # The pattern: the sides' drawings on the body (joined over the spine's middle), the top's on the wings.
    right = step(x, -0.05, 0.05)[:, None]
    body = get("left", "field", y, z) * (1 - right) + get("right", "field", y, z) * right
    out = step(ax, 1.12, 1.30)[:, None]
    col = body * (1 - out) + get("top", "field", x, y) * out
    # Below it the grey: under the wings by the way a face looks, on the body from the strake's edge down, on the nose
    # as a soft edge under the blister.
    wing = np.where(ax > 1.14, step(nz, -0.12, 0.12), 0)
    nose = step(z, -0.10, 0.02) * step(nz, -0.75, -0.45)
    mid = step(z, -0.015, 0.005) * step(nz, -0.40, -0.20)
    upper = np.where(ax > 1.14, wing, np.where(y > 4.12, nose, mid))
    fin = (ax < 0.16) & (z > 1.02 - 0.02 * (y + 4)) & (y < -3.95) & (np.abs(nx) > 0.6)
    upper[fin] = 1
    store = (luv[:, 0] > 1638 / 2048) & (1 - luv[:, 1] > 1388 / 2048) & (1 - luv[:, 1] < 1547 / 2048)
    upper[store] = 0
    col = np.array(GREY) * (1 - upper[:, None]) + col * upper[:, None]
    # The fin wears its squadron's art (sufa.fin_art) over tan.
    fyz = pos[fin][:, 1:]
    fcol = np.tile(np.array(jet.field["t"], dtype=np.float32), (len(fyz), 1))
    for k, (mask, colour) in enumerate(fin_art(fyz)):
        fcol[mask] = colour if k else jet.field["s"]
    col[fin] = fcol
    radome = y > RADOME_Y
    col[radome] = RADOME_GREY
    col[y > 6.02] = (0.45, 0.45, 0.44)  # the pitot

    # Weather: the paint's own slow changes of tone, dust drawn aft by the air, the heat at the engine's end.
    slow = noise(pos * 1.7, 31) - 0.5 + 0.6 * (noise(pos * 5.0 + 9, 32) - 0.5)
    streak = noise(pos * np.array([22.0, 1.4, 22.0], dtype=np.float32) + 3, 33) - 0.5
    tone = 1 + 0.085 * slow + 0.05 * streak
    tone -= 0.16 * step(-y, 5.15, 5.85) * (ax < 1.0) * ~fin
    col *= tone[:, None]
    rough = 0.55 + 0.10 * slow + 0.06 * streak
    rough[radome] -= 0.10
    rough[upper < 0.5] -= 0.04
    height = np.full(len(idx), 0.5, dtype=np.float32)

    # FlightGear's panel lines and rivets, thinned, on the wings, the stabilators and the underside.
    lum = livery_px[::-1, :, :3] @ np.array([0.30, 0.59, 0.11], dtype=np.float32)
    lines = _grooves(lum)
    flat = Sheet(2048, 0, 1, 0, 1)
    g = step(look(flat, lines, luv[:, 0], luv[:, 1]), 0.18, 0.75)
    keep = ((ax > 1.14) | (upper < 0.5) | (nz > 0.8) & (y < -3.75) & (ax > 0.4)) & ~store & ~fin & ~radome
    keep &= ~((nz > 0) & (np.hypot(x + 3.80, y + 2.23) < 0.36))  # its own roundel stood there
    if not jet.intake_lines:
        keep &= ~((y > 0.4) & (y < 3.0) & (z < -0.1) & (np.abs(nx) > 0.5))
    g = g * keep
    col *= (1 - 0.30 * g)[:, None]
    height -= 0.22 * g
    rough += 0.12 * g

    # The details: each drawing where the skin faces it.
    side = step(np.abs(nx), 0.42, 0.58) * ((ax < 1.32) & ~((y < -2.6) & (z < -0.62)) & ~store)
    if jet.tanks:
        side *= ~((ax < 0.75) & (y > -3.1) & (y < 1.0) & (z > 0.2) & (z < 0.6))  # the body behind the conformal tank
    up = (1 - step(np.abs(nx), 0.42, 0.58)) * step(nz, 0.2, 0.4) * ~store
    down = step(-nz, 0.5, 0.7) * ~store
    for name, w, u, v in (("left", side * (x < 0) * ~fin, y, z), ("right", side * (x > 0) * ~fin, y, z),
                          ("top", up, x, y), ("bottom", down, x, y), ("fin", fin.astype(np.float32), y, z)):
        at = w > 0
        c = get(name, "col", u[at], v[at])
        a = (c[:, 3] * w[at])[:, None]
        col[at] = col[at] * (1 - a) + c[:, :3] * a
        height[at] += (get(name, "hgt", u[at], v[at]) - 128 / 255) * w[at]
        rough[at] -= (get(name, "gloss", u[at], v[at]) - 128 / 255) * w[at] * 0.8
    wick = (ax > 1.2) & ((y < -3.27) & (y > -4.0) | (y < -6.52)) | (ax < 0.1) & (z > 1.1) & (y < -6.93)
    col[wick & ~store] = (0.16, 0.16, 0.16)
    aerial = (ax < 0.06) & (y > jet.blade[0]) & (y < jet.blade[1]) & (z > spine_z + 0.01)
    col[aerial] = (0.52, 0.55, 0.57)  # the blade
    metal = np.full(len(idx), 0.03, dtype=np.float32)
    # The nozzle (its faces share one place in the livery, NOZZLE_UV): a bare metal ring in brushed bands, then the
    # petals, near black outside with soot drawn aft, pale and scorched inside.
    noz = (np.abs(luv - NOZZLE_UV).max(axis=1) < 1e-4) & (y < -5.3)
    p, ny = pos[noz], y[noz]
    turn = np.arctan2(p[:, 0], p[:, 2])
    mottle = noise(np.column_stack([turn * 5, ny * 9, ny * 0]), 41) - 0.5
    bands = noise(np.column_stack([ny * 0, ny * 30, ny * 0]), 42) - 0.5
    ring, inner = ny > -5.672, (nor[noz] * p)[:, [0, 2]].sum(axis=1) < 0
    c = np.array((0.125, 0.115, 0.105)) * (1 + 0.5 * mottle + 0.25 * bands)[:, None]
    c += (0.10 * step(-ny, 6.36, 6.44))[:, None]
    seam = np.abs((turn * NOZZLE_PLATES / (2 * math.pi)) % 1 - 0.5) > 0.47
    c *= np.where(seam, 0.35, 1.0)[:, None]
    c[inner] = np.array((0.40, 0.34, 0.27)) * (1 + 0.5 * mottle - 0.55 * step(ny, -6.35, -5.8))[inner][:, None]
    c[ring] = (np.array((0.62, 0.55, 0.45)) * (1 + 0.35 * mottle + 0.35 * bands)[:, None])[ring]
    col[noz], height[noz] = c, 0.5
    rough[noz] = np.where(ring, 0.42 + 0.2 * mottle, 0.88)
    metal[noz] = np.where(ring, 0.35, 0.0)
    # The pictures of the wheels, the struts and the engine's face stay FlightGear's.
    pic = art(luv[:, 0], luv[:, 1]) & ~((y < -5.55) & (ax > 0.55))  # but not the speed brakes
    col[pic] = look(flat, livery_px[::-1, :, :3], luv[pic, 0], luv[pic, 1])
    height[pic] = 0.5

    done = np.zeros(SIZE * SIZE, dtype=bool)
    done[idx] = True
    done = done.reshape(SIZE, SIZE)
    maps = np.zeros((SIZE * SIZE, 6), dtype=np.float32)
    maps[:] = (*GREY, 0.5, 0.55, 0.03)
    maps[idx] = np.column_stack([np.clip(col, 0, 1), height, np.clip(rough, 0.08, 1), metal])
    maps = spread(maps.reshape(SIZE, SIZE, 6), done, 10)
    hgt = maps[..., 3]
    gy, gx = np.gradient(hgt)
    k = 1.5  # a joint's cut leans the light by about 25 degrees at its walls
    n = np.dstack([-gx * k, gy * k, np.ones_like(hgt)])  # rows from the top: y up is against them
    if jet.half_relief:
        n = n.reshape(SIZE // 2, 2, SIZE // 2, 2, 3).mean(axis=(1, 3))
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    n = np.dstack([n * 0.5 + 0.5, np.ones(n.shape[:2], dtype=np.float32)])
    one = np.ones_like(hgt)
    half = SIZE // 2
    ao = bake_ao(skin, half)[::-1] if bake_ao else np.ones((half, half), dtype=np.float32)
    small = maps[..., 4:].reshape(half, 2, half, 2, 2).mean(axis=(1, 3))
    orm = np.dstack([0.35 + 0.65 * ao, small, np.ones_like(ao)])
    return tuple(a[::-1] for a in (np.dstack([maps[..., :3], one]), n, orm))


def _grooves(lum):
    """The thin dark lines of the livery, 0..1 (a closing, less the livery)."""
    from base import window
    closed = window(window(lum, 5, np.maximum), 5, np.minimum)
    return np.clip((closed - lum) * 5.0, 0, 1)


if __name__ == "__main__":
    os.makedirs(sys.argv[1], exist_ok=True)
    for n, s in drawings().items():
        r = s.render()
        over = r["field"] * (1 - r["col"][..., 3:]) + r["col"][..., :3] * r["col"][..., 3:]
        img = (np.concatenate([over, np.repeat(r["hgt"][..., None], 3, 2)]) * 255).astype(np.uint8)
        subprocess.run(["magick", "-size", "%dx%d" % img.shape[1::-1], "-depth", "8", "rgb:-",
                        os.path.join(sys.argv[1], n + ".png")], input=img.tobytes(), check=True)
