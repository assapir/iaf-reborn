# Traces 69 Squadron's camouflage and fin art from two reference photos into the label maps setup paints from
# (crates/iaf-tools/src/raam_paint.rs; docs/f15i.md §7): each photo is laid onto the airframe's frame through a
# homography fitted on landmarks of our model, its pixels told apart into the paint's colours by their colour
# ratios, and the labels smoothed. The maps hold labels only (no photo pixel), at 2.5 cm over the plan view and 5 mm
# over the fin.
#
#   python3 -I tools/f15i/trace.py <F-15I.jpg (Commons, 2016 plan view)> <Hatzerim_240613_Raam.jpg (Commons, 232)>
#
# Writes crates/iaf-tools/data/raam/pattern_top.png and fin_art.png (8-bit grey, the label in each pixel).
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SAND, TAN, GREEN, BLACK, BADGE_DARK, BADGE_GOLD, UNKNOWN = 0, 1, 2, 3, 4, 5, 255


def read(path, width):
    raw = subprocess.run(["magick", path, "-resize", f"{width}x", "-depth", "8", "rgb:-"], capture_output=True,
                         check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(-1, width, 3).astype(np.float32)


def homography(pairs):
    """Model (a, b) -> photo (u, v), least squares over the landmark pairs."""
    rows = []
    for (a, b), (u, v) in pairs:
        rows += [[a, b, 1, 0, 0, 0, -u * a, -u * b, -u], [0, 0, 0, a, b, 1, -v * a, -v * b, -v]]
    return np.linalg.svd(np.array(rows))[2][-1].reshape(3, 3)


def sample(photo, H, A, B):
    q = H @ np.vstack([A.ravel(), B.ravel(), np.ones(A.size)])
    u, v = (q[0] / q[2]).reshape(A.shape), (q[1] / q[2]).reshape(A.shape)
    h, w, _ = photo.shape
    ok = (u >= 0) & (u < w - 1) & (v >= 0) & (v < h - 1)
    out = np.zeros(A.shape + (3,), np.float32)
    out[ok] = photo[v[ok].astype(int), u[ok].astype(int)]
    return out, ok


def majority(lab, n, r=2, passes=2):
    for _ in range(passes):
        cnt = np.stack([sum(np.roll(np.roll((lab == k).astype(np.float32), dy, 0), dx, 1)
                            for dy in range(-r, r + 1) for dx in range(-r, r + 1)) for k in range(n)], -1)
        lab = np.where(cnt.max(-1) > 0, cnt.argmax(-1), UNKNOWN)
    return lab


def fill(lab):
    """Unknown cells take the most common known label round them, growing out a cell a pass (blobs, not streaks)."""
    lab = lab.copy()
    n = int(lab[lab != UNKNOWN].max()) + 1
    while (lab == UNKNOWN).any():
        cnt = np.stack([sum(np.roll(np.roll((lab == k).astype(np.float32), dy, 0), dx, 1)
                            for dy in (-1, 0, 1) for dx in (-1, 0, 1)) for k in range(n)], -1)
        grow = (lab == UNKNOWN) & (cnt.max(-1) > 0)
        if not grow.any():
            break
        lab = np.where(grow, cnt.argmax(-1), lab)
    return lab


def write(path, lab):
    h, w = lab.shape
    subprocess.run(["magick", "-size", f"{w}x{h}", "-depth", "8", "gray:-", path], input=lab.astype(np.uint8).tobytes(),
                   check=True)


# The plan view: rows from y 10.3 (nose) aft, columns from x -6.8 (left) right, 2.5 cm. Landmarks on the 1400 px wide
# photo: the nose tip, the canopy's aft end, the nozzles' exits, the intakes' outer lips.
TOP_STEP = 0.025
TOP_PAIRS = [((0, 10.13), (118, 440)), ((0, 2.83), (575, 442)), ((0.72, -7.85), (1180, 425)),
             ((-0.72, -7.85), (1180, 505)), ((1.64, 4.33), (455, 353)), ((-1.64, 4.33), (455, 530))]


def top(path):
    photo = read(path, 1400)
    X = np.arange(-6.8, 6.8, TOP_STEP)
    Y = np.arange(10.3, -9.6, -TOP_STEP)
    A, B = np.meshgrid(X, Y)
    c, ok = sample(photo, homography(TOP_PAIRS), A, B)
    r, g, b = c[..., 0] + 1, c[..., 1] + 1, c[..., 2] + 1
    gr, br, lum = g / r, b / r, c.mean(-1)
    lab = np.where(gr > 0.95, GREEN, np.where(gr < 0.80, TAN, SAND))
    other = (br > 0.95) | (lum < 40) | (lum > 215) | ~ok  # sky, radome, glass, roundels, shadows: from neighbours
    lab = np.where(other, UNKNOWN, lab)
    return fill(majority(lab, 3, r=3))


# The left fin's outer face on 232 (side on, 64 px/m on the photo scaled to 1400 px, its nose tip at x 92 and the
# wheels' foot at y 408 of the strip from y 500 of the 2400 px original): rows from z 3.45 down, columns from
# y -4.3 aft, 5 mm.
FIN_STEP = 0.005
FIN_Y = (-4.3, -8.3)
FIN_Z = (3.45, 0.1)


# The squadron's badge, too small on the photo for the colours: its shapes (y, z) read off it.
BADGE = [
    (BADGE_DARK, [(-7.050, 3.093), (-7.228, 3.159), (-7.390, 3.093), (-7.359, 2.956), (-7.237, 2.799), (-7.104, 2.92)]),
    (BADGE_GOLD, [(-7.069, 3.081), (-7.228, 3.142), (-7.373, 3.083), (-7.341, 2.96), (-7.237, 2.823), (-7.120, 2.926)]),
    (BADGE_DARK, [(-7.069, 3.081), (-7.214, 3.14), (-7.223, 3.193), (-7.242, 3.065), (-7.325, 2.92), (-7.266, 2.926),
                  (-7.249, 2.83), (-7.226, 2.92), (-7.162, 2.92), (-7.200, 2.963), (-7.116, 3.03)]),
]


def box(mask, r):
    """How many cells of a mask lie within r of each cell, in a square."""
    c = np.pad(mask.astype(np.int32), ((r + 1, r), (r + 1, r))).cumsum(0).cumsum(1)
    k = 2 * r + 1
    return c[k:, k:] - c[:-k, k:] - c[k:, :-k] + c[:-k, :-k]


def inside(a, b, outline):
    """Whether each point (a, b) lies in the outline (even-odd rule)."""
    out = np.zeros(a.shape, bool)
    for (a0, b0), (a1, b1) in zip(outline, outline[1:] + outline[:1]):
        if b0 != b1:
            out ^= ((b0 > b) != (b1 > b)) & (a < (a1 - a0) * (b - b0) / (b1 - b0) + a0)
    return out


def fin(path):
    photo = read(path, 4800)  # enlarged, so that the labels' edges are smooth
    k = 4800 / 1400
    H = np.array([[-64 * k, 0, (92 + 10.13 * 64) * k], [0, -64 * k, (408 - 2.28 * 64) * k + 1000], [0, 0, 1.0]])
    Y = np.arange(FIN_Y[0], FIN_Y[1], -FIN_STEP)
    Z = np.arange(FIN_Z[0], FIN_Z[1], -FIN_STEP)
    A, B = np.meshgrid(Y, Z)
    c, ok = sample(photo, H, A, B)
    r, g, b = c[..., 0] + 1, c[..., 1] + 1, c[..., 2] + 1
    gr, br, lum = g / r, b / r, c.mean(-1)
    lab = np.full(lum.shape, TAN)
    lab = np.where((lum > 140) & (br > 0.68), SAND, lab)
    lab = np.where((gr > 0.95) & (br > 0.8) & (lum <= 160), GREEN, lab)
    lab = np.where((r > 150) & (gr > 0.75) & (br < 0.45) & (lum > 110), BADGE_GOLD, lab)
    lab = np.where(lum < 70, BLACK, lab)
    lab = majority(lab, 6, r=2, passes=1)
    # Keep the art where it is (read off the map): the eagle's head, the badge near the tip's leading edge, the green
    # tip band and the camouflage at the root; elsewhere the field's brown (the tail number is the game's, drawn on).
    # The head's box reaches the beak and cheek (from y -5.80) but stays 30 cm inside the fin's leading edge
    # (raam_paint.rs ART_FIN) and above the photo's tail number (under z 0.87 ahead of y -6.3), so neither the fin's
    # shaded edge nor the number is taken for its black detail.
    eagle = (A <= -5.80) & (A <= -4.441 - 0.7136 * B - 0.30) & (A >= -7.65) & (B <= 3.08) & (B >= 0.66)
    eagle &= ~((A >= -6.30) & (B < 0.87))
    eagle &= ~((A <= -6.76) & (A >= -6.98) & (B < 1.17))  # the rudder's joint
    # The tip's green begins over a wavy edge; between the head's cream and black lie thin blends of the two.
    edge = np.interp(-A, (6.37, 6.63, 6.97, 7.3, 7.67), (2.53, 2.65, 2.77, 2.83, 2.90))
    eagle &= (B < edge - 0.1) | (A < -6.76)
    lab = np.where(eagle & (lab == GREEN), np.where(lum < 105, BLACK, SAND), lab)
    lab = np.where(eagle & (lab == TAN) & (lum > 118) & (br > 0.6), SAND, lab)
    tan = lab == TAN
    wide = box(box(tan, 5) == 121, 6) > 0
    lab = np.where(eagle & tan & ~wide, np.where(lum < 100, BLACK, SAND), lab)
    lab = np.where(eagle, lab, TAN)
    lab = np.where(B > edge, GREEN, lab)
    for label, outline in BADGE:
        lab = np.where(inside(A, B, outline), label, lab)
    lab = majority(lab, 6, r=1, passes=1)
    return fill(np.where(ok, lab, UNKNOWN))


if __name__ == "__main__":
    out = os.path.join(HERE, "..", "..", "crates", "iaf-tools", "data", "raam")
    write(os.path.join(out, "pattern_top.png"), top(sys.argv[1]))
    write(os.path.join(out, "fin_art.png"), fin(sys.argv[2]))
