# The side consoles' face texture from TO 1F-15E-1's console drawings (US Government work, public domain), as tex.py
# makes the main panel's from FO-3: each panel in the panel grey, the drawing's ink as white legends, the panels'
# outlines left to the model's seams, a dark disc under each built control (its drawn art hidden under the part), the
# dials black with their ticks white, a faint mottle.
#   pdfimages -f 590 -l 590 -j <TO pdf> p590; pdfimages -f 593 -l 593 -j <TO pdf> p593
#   python3 consoles.py p590-000.jpg p593-000.jpg     (writes console_tex.png, console_legend.png)
# The texture holds both crops side by side (consoles.json "crop"), the left first, at twice the page's pixels (the
# page upsampled before its ink is read). console_legend.png: the drawn marks alone (their cover as alpha: dial
# figures, position marks, brackets), their own layer over the faces, which glows at night (cockpit3d.py
# console_legends).
import json
import math
import os
import subprocess
import sys

import numpy as np
import scipy.ndimage as nd
from matplotlib.font_manager import FontProperties
from matplotlib.path import Path
from matplotlib.textpath import TextPath

from palette import BEZEL, BLACK, PANEL, WHITE, YEL, srgb

HERE = os.path.dirname(os.path.abspath(__file__))
C = json.load(open(os.path.join(HERE, "consoles.json")))
DECK = srgb([0.06, 0.06, 0.065])  # between the panels (the model's seams and deck carry it too)
# page px: the drawing's art hidden under each part (an ellipse rx, ry) and the dark nut or skirt painted there (r)
DISC = {"t": (12, 16, 7), "T": (12, 16, 7), "g": (13, 17, 8), "k": (15, 15, 12), "K": (19, 19, 16), "b": (11, 11, 9),
        "r": (9, 9, 7)}
# The printed legends: the scan draws them 4-6 page px tall, too blurred to read once its ink is turned white.
# console_legends.json holds each as text with its page place, cap height and turn, read off the sources it names; the
# scan's ink under each is erased (ERASE page px round its letters, here the Hershey sans's) and cockpit3d.py
# (console_print) sets the text on the panel. A legend no source reads is left blank.
LEGENDS = json.load(open(os.path.join(HERE, "console_legends.json")))["legends"]
FONT = FontProperties(fname=os.path.join(HERE, "..", "..", "..", "modern-iaf", "data", "fonts", "HersheySimplex.ttf"))
CAP = TextPath((0, 0), "H", size=1, prop=FONT).get_extents().height
ERASE = 2.5
# The grain: blotches the size of the main panel's (tex.py: 12 of its page px, 13 mm; here 15 page px of 0.85 mm),
# sd 1 % (tex.py's 3.5 % read as camouflage on the consoles' blank panels in the day light).
MOTTLE = (0.01, 15)


def page(path):
    w, h = map(int, subprocess.run(["magick", "identify", "-format", "%w %h", path], capture_output=True,
                                   text=True, check=True).stdout.split())
    raw = subprocess.run(["magick", path, "-filter", "Lanczos", "-resize", "200%", "-depth", "8", "gray:-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(2 * h, 2 * w).astype(float) / 255  # twice the page: crisper glyphs


def shape_mask(s, xx, yy):
    if "rect" in s:
        x0, y0, x1, y1 = s["rect"]
        return (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1)
    return Path(s["poly"]).contains_points(np.c_[xx.ravel(), yy.ravel()]).reshape(xx.shape)


def legend_paths(lg):
    """A legend's outlines in page px: `text` centred on `c` (its ink's width, its cap's height), `cap` px tall, turned
    `rot` degrees anticlockwise as seen; `stack` > 0 sets its letters one under the other, that many px apart."""
    s, r = lg["cap"] / CAP, math.radians(lg.get("rot", 0))
    parts = list(lg["text"]) if lg.get("stack") else [lg["text"]]
    out = []
    for i, w in enumerate(parts):
        if w == " ":
            continue
        p = TextPath((0, 0), w, size=s, prop=FONT)
        e = p.get_extents()
        lx = p.vertices[:, 0] - (e.x0 + e.x1) / 2
        ly = s * CAP / 2 - p.vertices[:, 1] + (i - (len(parts) - 1) / 2) * lg.get("stack", 0)
        out.append(Path(np.c_[lg["c"][0] + lx * math.cos(r) + ly * math.sin(r),
                              lg["c"][1] - lx * math.sin(r) + ly * math.cos(r)], p.codes))
    return out


def coverage(paths, k=2, ss=4):
    """The outlines' cover on a grid of k px a page px (its px i, j at page (j / k, i / k)), ss x ss samples a px:
    (i0, j0, cover)."""
    v = np.vstack([p.vertices for p in paths])
    j0, i0 = (np.floor(v.min(0) * k) - 1).astype(int)
    j1, i1 = (np.ceil(v.max(0) * k) + 2).astype(int)
    o = ((np.arange(ss) + 0.5) / ss - 0.5) / k
    yy, xx = np.mgrid[i0:i1, j0:j1] / k
    sx = (xx[..., None, None] + o[None, None, None, :] + 0 * o[None, None, :, None]).ravel()
    sy = (yy[..., None, None] + o[None, None, :, None] + 0 * o[None, None, None, :]).ravel()
    pts = np.c_[sx, sy]
    hit = np.zeros(len(pts), bool)
    for p in paths:
        hit |= p.contains_points(pts)
    return i0, j0, hit.reshape(i1 - i0, j1 - j0, ss * ss).mean(axis=2)


def print_ink(ink, cov, inside):
    """Which of the drawing's ink is print (its art, the outlines and hoses, is not): each patch of ink (k = 2 px a page px) at most MARK page px across (a position mark, a dot, a figure), or a
    straight line along the page's axes (off its axis at most LINE page px) that comes within NEAR page px of a typeset
    legend (a title's bracket)."""
    lab, n = nd.label(ink, structure=np.ones((3, 3)))
    near = nd.binary_dilation(cov > 0, iterations=2 * NEAR)
    ok = np.zeros(n + 1, bool)
    for i, sl in enumerate(nd.find_objects(lab), 1):
        m = lab[sl] == i
        if not inside[sl][m].all() and not (near[sl][m].any() and np.ptp(np.nonzero(m)[1]) > 2 * MARK):
            continue  # (a title's bracket may run to the edge)
        ys, xs = np.nonzero(m)
        if max(np.ptp(ys), np.ptp(xs)) + 1 <= 2 * MARK:
            ok[i] = True
            continue
        pts = np.c_[xs, ys] / 2.0
        pts -= pts.mean(0)
        ax = np.linalg.svd(pts, full_matrices=False)[2][1]
        ok[i] = np.abs(pts @ ax).max() <= LINE and min(abs(ax[0]), abs(ax[1])) <= 0.05 and near[sl][m].any()
    return ok[lab]


MARK, LINE, NEAR = 10, 2.0, 5
# page px: ink no source reads, left blank: item 13A's maintenance code table, the rudder trim switch's placard on the
# throttle quadrant, the words down beside the oxygen regulator's two right levers, and the crumbs of the pressure gauge, the
# minutes counter, the FAST ERECT button and the LAT knob; and the panels' edge art (tabs, screws) within EDGE of an outline
BLANK = {"left": [(868, 1163, 1015, 1230), (1159, 720, 1187, 737)],
         "right": [(151, 326, 160, 338), (192, 326, 200, 341), (200, 283, 208, 298), (118, 505, 148, 523),
                   (120, 558, 147, 581), (216, 555, 232, 612)]}
EDGE = 8

def side_tex(side, g_page, rng):
    S = C[side]
    x0, y0, x1, y1 = S["crop"]
    g = g_page[2 * y0:2 * y1, 2 * x0:2 * x1]
    yy, xx = np.mgrid[2 * y0:2 * y1, 2 * x0:2 * x1] / 2.0  # (page px)
    img = np.zeros(g.shape + (3,)) + DECK
    pan = np.zeros(g.shape, bool)
    edge = np.zeros(g.shape, bool)
    for _, _, s in S["panels"] + [(i, n, {"rect": r}) for i, n, r in S.get("wall", []) if "VENT" not in n]:
        m = shape_mask(s, xx, yy)
        pan |= m
        edge |= m ^ nd.binary_erosion(m, iterations=1)
    img[pan] = PANEL
    edge = nd.binary_dilation(edge, iterations=6)
    a = np.clip((0.70 - g) / 0.25, 0, 1)[..., None]  # (tex.py's 0.75 / 0.45 read soft at the consoles' range)
    ink = (g < 0.6) & pan & ~edge
    inside = nd.distance_transform_edt(~edge) > 2 * EDGE
    for x0_, y0_, x1_, y1_ in BLANK.get(side, []):
        inside &= ~((xx >= x0_) & (xx <= x1_) & (yy >= y0_) & (yy <= y1_))
    hide = np.zeros(g.shape, bool)  # the drawn art the built parts stand on
    dark = np.zeros(g.shape, bool)
    dials = []
    for c in S["controls"] + S.get("wall_controls", []):
        k, px, py = c[0], c[1], c[2]
        if k in DISC:
            rx, ry, r = DISC[k]
            hide |= ((xx - px) / rx) ** 2 + ((yy - py) / ry) ** 2 <= 1
            dark |= (xx - px) ** 2 + (yy - py) ** 2 <= r * r
        elif k == "L":  # a lever in its slot: the slot dark
            m = (abs(xx - px) <= 6) & (abs(yy - py) <= 16)
            hide |= m
            dark |= m
        elif k == "B":
            m = (abs(xx - px) <= 11) & (abs(yy - py) <= 11)
            hide |= m
            dark |= m
        elif k == "X":  # a raised housing: its drawn outline under it
            hide |= (abs(xx - px) <= c[5] / 2 + 3) & (abs(yy - py) <= c[6] / 2 + 3)
        elif k == "V":
            m = (abs(xx - px) <= 18) & (abs(yy - py) <= 18)
            hide |= m
            dark |= m
        elif k == "w":
            hide |= (abs(xx - px) <= 11) & (abs(yy - py) <= 6)
        elif k == "d":
            dials.append((px, py, c[5]))
    if side == "left":
        # the throttle quadrant: the drawing's two grips (built: throttles) erased, the arms' slots dark
        hide |= (xx >= 1033) & (xx <= 1207) & (yy >= 585) & (yy <= 715)
        # (but not IDLE's detent marks either side of the left slot, drawn under the grip's corner)
        hide &= ~((((xx >= 1096) & (xx <= 1105)) | ((xx >= 1126) & (xx <= 1136))) & (yy >= 699) & (yy <= 706))
        for sx in S["throttle_px"]:
            dark |= (abs(xx - sx) <= 5) & (yy >= 540) & (yy <= 770)
    else:
        # the stowage lid: the oxygen hose and mask drawn over it (items 7, 11; not on the lid) erased
        hide |= (xx >= 300) & (xx <= 440) & (yy >= 1005) & (yy <= 1200)
    # the typeset legends: their cover on this crop, the scan's ink round them erased
    cov = np.zeros(g.shape)
    for lg in LEGENDS:
        if lg["side"] != side:
            continue
        i0, j0, cv = coverage(legend_paths(lg))
        i0, j0 = i0 - 2 * y0, j0 - 2 * x0
        sl = (slice(max(i0, 0), min(i0 + cv.shape[0], g.shape[0])), slice(max(j0, 0), min(j0 + cv.shape[1], g.shape[1])))
        cv = cv[sl[0].start - i0:sl[0].stop - i0, sl[1].start - j0:sl[1].stop - j0]
        cov[sl] = np.maximum(cov[sl], cv)
    erase = nd.binary_dilation(cov > 0, iterations=int(2 * ERASE))
    print(side, sum(lg["side"] == side for lg in LEGENDS), "legends")
    drawn = (ink & ~hide & ~erase)[..., None] * a  # the drawing's own white ink kept
    # (read on the whole ink: the parts hidden under controls and erased round legends cut the outlines into crumbs)
    drawn[..., 0] *= print_ink(ink & (a[..., 0] > 0.25), cov, inside)
    img = img * (1 - drawn) + WHITE * drawn
    img[dark] = BEZEL
    for x0_, y0_, x1_, y1_ in S.get("hazard", []):  # a pull handle's stripes: black on yellow, as tex.py's
        m = (xx >= x0_) & (xx <= x1_) & (yy >= y0_) & (yy <= y1_)
        bars = m & nd.binary_opening(g < 0.45, iterations=2)
        img[m] = YEL
        img[bars & ~erase] = BLACK  # (a black legend stands on the plain yellow)
        drawn[m] = 0
    for px, py, r in dials:  # the dials: black faces, their drawn ticks and figures white
        m = (xx - px) ** 2 + (yy - py) ** 2 <= r * r
        img[m] = BLACK
        drawn[m] = 0
        lg = m & (g < 0.6) & ~erase & ((xx - px) ** 2 + (yy - py) ** 2 <= (r - 2) ** 2)
        img = np.where(lg[..., None], BLACK * (1 - a) + WHITE * 0.85 * a, img)
        drawn[lg] = 0.85 * a[lg]
    amp, sig = MOTTLE
    mott = nd.gaussian_filter(rng.standard_normal(g.shape), 2 * sig)
    mott /= mott.std()
    img[pan] *= 1 + amp * mott[pan][:, None]
    return img, drawn[..., 0]


def main():
    rng = np.random.default_rng(15)
    (left, gl), (right, gr) = side_tex("left", page(sys.argv[1]), rng), side_tex("right", page(sys.argv[2]), rng)
    H = max(left.shape[0], right.shape[0])
    img = np.zeros((H, left.shape[1] + right.shape[1], 4)) + [*DECK, 0]
    img[:left.shape[0], :left.shape[1]] = np.dstack([left, gl])
    img[:right.shape[0], left.shape[1]:] = np.dstack([right, gr])
    out = (np.clip(img, 0, 1) * 255).astype(np.uint8)
    size = ["-size", f"{img.shape[1]}x{img.shape[0]}", "-depth", "8"]
    subprocess.run(["magick", *size, "rgb:-", os.path.join(HERE, "console_tex.png")], input=out[..., :3].tobytes(),
                   check=True)
    # the legends' layer: the white's grey, its cover as alpha (a grey + alpha PNG: an alpha keeps Godot from
    # compressing it, 2 bytes a texel; the faces' RGB stays compressed)
    la = np.dstack([np.full(img.shape[:2] + (3,), round(WHITE.mean() * 255), np.uint8), out[..., 3]])
    subprocess.run(["magick", *size, "rgba:-", "-define", "png:color-type=4", os.path.join(HERE, "console_legend.png")],
                   input=la.tobytes(), check=True)
    print("console_tex.png, console_legend.png", img.shape[1], "x", img.shape[0])


if __name__ == "__main__":
    main()
