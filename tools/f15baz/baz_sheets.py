# The F-15C Baz's flat drawings (modern-iaf/docs/research/f15baz.md §2.4): the darker grey's course and the small details
# (joints, screws, latches, stencils, grilles, stains) of the sides, the top and the fins, in metres on the airframe's
# frame. Places and wording are read off photographs laid flat on setup's model: 802 for the left side, 560, 583 and 818
# for the right, 673 from above (shared/extra/planes/f15c/CREDITS.md). Print no photograph shows the words of is a row
# of dashes. Drawn with the Ra'am's tools; the two jets are one airframe, so the fin's joints are shared.
#   python3 tools/f15baz/baz_sheets.py    # writes crates/iaf-tools/data/baz/sheet_*.png (rsvg-convert, magick, numpy)
# The files are raam_sheets.py's; in sheet_<name>_field.png label 1 is the darker grey. Setup reads them
# (crates/iaf-tools/src/baz_paint.rs).
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "f15i"))
from raam_sheets import (DARK, FONT, INK, Sheet, _grille, fin, latch, on_fin, seam, triangle, unread,  # noqa: E402
                         write_all)

OUT = os.path.join(HERE, "..", "..", "crates", "iaf-tools", "data", "baz")
GREY = (1, 0, 0)  # the darker grey's label
BLACK = (0.09, 0.09, 0.10)
RED, FADED_RED = (0.68, 0.14, 0.13), (0.55, 0.25, 0.25)
YELLOW, OCHRE = (0.84, 0.66, 0.12), (0.72, 0.52, 0.22)
STRIP = (0.73, 0.68, 0.46)  # the formation lights, off
WHITE = (0.88, 0.88, 0.86)
PALE = (0.76, 0.77, 0.74)  # the bare band behind the intake's lip
SCUFF, GRIME = (0.40, 0.36, 0.30), (0.20, 0.17, 0.14)
METAL, SOOT = (0.60, 0.54, 0.46), (0.13, 0.12, 0.12)

# The darker grey, (y, z), smooth closed curves: down the nose behind the radome, over the number, under the roundel and
# up to the canopy's handle (802; 560's right side is its mirror image), then along the spine.
SIDE = [(GREY, [(8.4, 1.4), (8.4, -1.1), (7.72, -1.1), (7.68, -0.55), (7.62, -0.34), (7.42, -0.06), (7.15, 0.16),
                (6.80, 0.22), (6.46, 0.17), (6.20, 0.07), (5.90, 0.045), (5.65, 0.06), (5.40, 0.16), (5.20, 0.27),
                (4.95, 0.35), (4.70, 0.36), (4.20, 0.36), (3.0, 0.42), (1.0, 0.42), (-2.0, 0.38), (-5.0, 0.35),
                (-5.2, 1.4)])]
COWL = [(GREY, [(4.9, 0.50), (4.2, 0.47), (3.7, 0.40), (3.42, 0.17), (3.25, -0.10), (3.10, -0.50), (2.9, -1.1),
                (1.0, -1.1), (0.2, -0.75), (-0.6, -0.35), (-2.8, -0.15), (-2.8, 1.4), (4.9, 1.4)])]


def mirrored(pts):
    return pts + [(-x, y) for x, y in reversed(pts)]


# From above, (x, y): the wings' and stabilators' leading edges, tips, flaps and ailerons stay in the lighter grey (673).
TOP = [
    (GREY, mirrored([(0.0, 8.4), (0.7, 8.3), (0.75, 5.0), (1.0, 4.6), (1.62, 4.3), (1.75, 2.0), (2.15, 0.62),
                     (3.0, -0.35), (4.4, -1.75), (5.55, -2.95), (5.80, -3.35), (5.78, -3.80), (5.45, -4.32), (4.85, -4.22),
                     (3.9, -4.00), (2.6, -4.08), (2.1, -4.25), (1.5, -5.2), (1.2, -6.6), (0.0, -6.7)])),
    *((GREY, [(d * x, y) for x, y in ((2.35, -7.20), (2.85, -7.12), (3.45, -7.75), (3.95, -8.42), (3.70, -8.68),
                                      (3.05, -8.45), (2.40, -8.25))]) for d in (-1, 1)),
]
FIN = [(GREY, [on_fin(0.22, 0.2), on_fin(0.30, 1.2), on_fin(0.36, 2.2), on_fin(0.40, 2.95), on_fin(0.66, 2.95),
               on_fin(0.70, 2.0), on_fin(0.72, 1.0), on_fin(0.72, 0.2)])]


def stain(s, pts, w, colour=GRIME, a=0.10):
    """A soft smear along a line."""
    q = [s.uv(p) for p in pts]
    w *= s.k
    box = [f(c) for f in (min, max) for c in zip(*q)]
    n = f"soft{len(s.col)}"
    s.col.append('<filter id="%s" filterUnits="userSpaceOnUse" x="%.1f" y="%.1f" width="%.1f" height="%.1f">'
                 '<feGaussianBlur stdDeviation="%.2f"/></filter><g filter="url(#%s)">'
                 % (n, box[0] - 2 * w, box[1] - 2 * w, box[2] - box[0] + 4 * w, box[3] - box[1] + 4 * w, w * 0.32, n))
    s.stroke(pts, w / s.k * 0.6, colour, min(1, a * 1.7), True)
    s.col.append("</g>")


def small(s, u, v, h, lines, colour=INK, a=0.8, lead=1.5):
    s.text(u, v, h, lines, colour, a, anchor="middle", font=FONT, squash=0.9, lead=lead)


def light(s, u, v, w, h, cuts):
    """A formation light in its screwed frame, in `cuts` lengths."""
    s.line(s.rrect(u, v, w + 0.045, h + 0.045, 0.012), 0.5, close=True)
    s.screws(s.rrect(u, v, w + 0.024, h + 0.024, 0.006), 0.045, 0.003, close=True)
    c = s.rrect(u, v, w, h, 0.004)
    s.fill(c, STRIP)
    s.fill(c, (0.70,) * 3, layer=s.gloss)
    s.line(c, 0.35, close=True)
    for i in range(1, cuts):
        x = u - w / 2 + w * i / cuts
        s.line([(x, v - h / 2), (x, v + h / 2)], 0.35, width=0.003)


def nose(s, left):
    """What both sides of the nose share."""
    s.line([(8.08, z / 10) for z in range(-7, 9)], 0.75, width=0.007)
    s.screws([(8.045, z / 10) for z in range(-6, 8)], 0.05, 0.0035)
    s.line([(8.0, -0.6), (8.0, 0.55)], 0.18)
    seam(s, [(7.95, 0.445), (7.4, 0.53), (6.80, 0.612)], 0.5)
    s.line([(6.77, 0.65), (6.77, -0.28), (6.74, -0.44), (6.66, -0.53)], 0.5, True)
    seam(s, [(6.77, 0.05), (5.33, 0.03)])
    s.line([(5.33, 0.03), (5.31, -0.08), (5.40, -0.28), (5.40, -0.41), (5.28, -0.44)], 0.4)
    seam(s, [(4.98, 0.035), (3.72, 0.002)])
    s.line([(6.66, -0.53), (5.35, -0.55), (4.6, -0.49), (3.2, -0.50)], 0.35)
    s.line([(4.94, -0.20), (4.90, -0.42), (4.82, -0.49)], 0.35, True)
    s.line([(3.72, 0.0), (3.72, -0.33), (3.60, -0.50)], 0.35, True)
    for y in (7.84, 7.34, 6.83, 6.70, 6.40, 5.92, 5.54):
        latch(s, y, -0.40)
    for y in (4.95, 4.62, 4.08, 3.74):
        latch(s, y, -0.30)
    light(s, 6.03, -0.09, 0.93, 0.070, 3)
    # The windscreen's foot and the canopy's sill: the joint, its screws, the dirt that runs down from it.
    s.line([(6.05, 0.755), (4.6, 0.875), (3.02, 1.00)], 0.75, width=0.007)
    s.screws([(6.95, 0.80), (6.3, 0.745), (6.0, 0.735)], 0.04, 0.0035)
    s.screws([(5.9, 0.745), (4.4, 0.870), (3.1, 0.975)], 0.06, 0.0035)
    stain(s, [(5.55, 0.74), (4.9, 0.79), (4.2, 0.85)], 0.09, a=0.18)
    for y, z, h in ((5.42, 0.66, 0.16), (5.28, 0.60, 0.22), (4.42, 0.66, 0.20), (4.25, 0.55, 0.30), (4.1, 0.28, 0.24)):
        stain(s, [(y, z), (y - 0.03, z - h)], 0.07, a=0.13)
    stain(s, [(4.35, 0.20), (3.95, 0.12), (3.7, -0.05)], 0.22, a=0.14)
    stain(s, [(4.9, -0.46), (4.0, -0.44), (3.1, -0.46)], 0.10, SCUFF, 0.14)
    s.fill([(3.37, -0.515), (3.32, -0.50), (3.20, -0.565), (3.23, -0.59)], DARK, 0.9, True)  # a drain
    stain(s, [(3.22, -0.575), (2.7, -0.60)], 0.03, DARK, 0.25)
    # The probes' feet: the total temperature probe, the angle of attack vane.
    for y, z, r in ((6.62, 0.22, 0.045), (6.98, -0.19, 0.050)):
        s.ring(y, z, r, r, 0.005, INK, 0.6)
        s.screws([(y + r * 0.8, z + r * 0.8), (y - r * 0.8, z + r * 0.8), (y - r * 0.8, z - r * 0.8)], 0.03, 0.003)
        stain(s, [(y - r, z), (y - 0.35, z - 0.03)], 0.03, a=0.16)
    spine(s, left)


def left_side(s):
    nose(s, True)
    s.panel(7.53, 0.037, 0.34, 0.265, 0.006, a=0.25)
    s.stroke([(7.81, -0.165), (7.43, -0.165), (7.45, -0.38), (7.83, -0.38)], 0.012, BLACK, 0.9, close=True)
    small(s, 7.63, -0.245, 0.026, ["ARMAMENT"])
    for y, z, t in ((7.92, -0.31, "1"), (7.71, -0.455, "3L"), (6.53, -0.495, "6L"), (3.79, -0.425, "10L")):
        small(s, y, z, 0.021, [t], a=0.75)
    # The boarding steps, the red triangle, the canopy's outside handle with its positions on an arc.
    s.stroke([(4.99, 0.835), (4.975, 0.70), (4.965, 0.50)], 0.028, BLACK, 0.92, True)
    small(s, 4.975, 0.452, 0.031, ["STEP"])
    s.line([(5.06, 0.435), (4.92, 0.435)], 0.45)
    s.panel(5.215, 0.716, 0.16, 0.085, 0.006, a=0.35)
    s.fill(s.rrect(5.215, 0.716, 0.062, 0.030, 0.002), BLACK, 0.95)
    s.line([(5.31, 0.598), (5.13, 0.598)], 0.45)
    s.line([(5.02, 0.40), (5.08, 0.05)], 0.22)
    triangle(s, 4.845, 0.800, 0.125)
    for y, z, t in ((4.65, 0.700, "HOLD"), (4.535, 0.750, "UP"), (4.750, 0.645, "DOWN"), (4.825, 0.458, "LOCK")):
        small(s, y, z, 0.025, [t], a=0.85)
    for u, v, du, dv in ((4.545, 0.684, 0.006, 0.022), (4.612, 0.663, 0.012, 0.018), (4.682, 0.622, 0.016, 0.014),
                         (4.742, 0.470, 0.018, 0.004)):
        s.stroke([(u - du / 2, v - dv / 2), (u + du / 2, v + dv / 2)], 0.016, BLACK, 0.92)
    s.stroke([(4.737, 0.505), (4.733, 0.55), (4.722, 0.572)], 0.013, BLACK, 0.92, True)
    s.fill([(4.744, 0.565), (4.703, 0.572), (4.712, 0.606)], BLACK, 0.92)
    well = [(4.715, 0.478), (4.70, 0.498), (4.62, 0.520), (4.565, 0.537), (4.548, 0.520), (4.56, 0.500), (4.63, 0.475),
            (4.69, 0.465)]
    s.line(well, 0.75, True, True, 0.005)
    s.fill(well, (0.64,) * 3, 1, True, s.hgt)
    s.fill(s.rrect(4.618, 0.500, 0.022, 0.018, 0.003), BLACK, 0.9)
    small(s, 4.605, 0.440, 0.017, ["PUSH"], a=0.7)
    s.text(4.705, 0.375, 0.026, ["CANOPY"], INK, 0.85, font=FONT)
    s.text(4.715, 0.332, 0.026, ["CONTEROL HAND"], INK, 0.85, font=FONT)  # as painted on 802
    small(s, 5.33, 0.340, 0.0145, ["CANOPY UNLOCK"], a=0.75)
    small(s, 5.33, 0.302, 0.0145, ["BEFORE UNLOCK ROTATE", "CANOPY CONTROL", "HANDELE TO &quot;UP&quot;"], a=0.75, lead=1.6)
    s.dot((5.15, 0.270), 0.012, (0.75,) * 3, 0.9, 0.3)
    s.stroke([(5.168, 0.288), (5.15, 0.294), (5.132, 0.288)], 0.007, BLACK, 0.85, True)
    # The canopy's jettison: its print, the yellow plate over the handle, the arrow.
    small(s, 5.135, 0.166, 0.016, ["PULL &quot;T&quot; HANDLE", "EXTEND CABLE 8 FT &amp;", "PULL TO JETTISON", "CANOPY"], a=0.8,
          lead=1.6)
    plate = s.rrect(5.15, 0.010, 0.155, 0.100, 0.010)
    s.fill(plate, YELLOW)
    s.line(plate, 0.6, close=True)
    unread(s, 5.15, 0.040, 0.012, (0.07, 0.10))
    unread(s, 5.15, -0.008, 0.012, (0.13, 0.13))
    arrow = [(4.800, 0.200), (4.985, 0.092), (5.000, 0.118), (5.045, 0.036), (4.955, 0.040), (4.969, 0.064), (4.780, 0.166)]
    s.fill(arrow, YELLOW)
    s.stroke(arrow, 0.008, BLACK, 0.9, close=True)
    s.text(4.888, 0.119, 0.030, ["RESCUE"], BLACK, 0.95, -30, anchor="middle", font=FONT)
    s.stroke([(5.02, -0.084), (5.32, -0.084), (5.32, -0.180)], 0.004, INK, 0.75)
    s.line([(5.32, -0.180), (5.02, -0.180)], 0.3)
    small(s, 5.23, -0.112, 0.016, ["CAUTION"])
    unread(s, 5.21, -0.128, 0.011, (0.19, 0.17))
    unread(s, 5.09, -0.150, 0.011, (0.10, 0.10))
    s.text(5.035, -0.375, 0.078, ["E"], YELLOW, 1, anchor="middle", font=FONT, squash=1.3)
    unread(s, 5.16, -0.375, 0.012, (0.05, 0.04))
    small(s, 3.86, -0.505, 0.018, ["DANGER"], FADED_RED, 0.8)
    red_print(s, 3.86, -0.522, 0.010, (0.28, 0.30, 0.27))
    s.panel(3.0, -0.375, 0.12, 0.09, 0.004, False, a=0.35)
    # Under the wing: "improved Baz", and the fin's serial (its digits worn).
    s.text(-3.95, -0.115, 0.060, ["בז משופר"], INK, 0.85, anchor="middle", font=FONT, squash=1.0)


def right_side(s):
    nose(s, False)
    triangle(s, 4.60, 0.795, 0.125)
    # The rescue plate, its black half's print worn.
    s.fill(s.rrect(5.36, 0.270, 0.215, 0.135, 0.006), BLACK)
    s.fill(s.rrect(5.36, 0.303, 0.200, 0.055, 0.003), YELLOW)
    small(s, 5.36, 0.286, 0.040, ["RESCUE"], BLACK, 0.95)
    for z, w in ((0.250, 0.17), (0.222, 0.13)):
        s.stroke([(5.36 - w / 2, z), (5.36 + w / 2, z)], 0.012, YELLOW, 0.8, dash="0.020 0.006")
    unread(s, 5.30, -0.36, 0.013, (0.12, 0.10, 0.11))
    unread(s, 4.35, -0.43, 0.013, (0.14, 0.12))
    unread(s, 7.55, -0.36, 0.014, (0.18, 0.15, 0.16))
    s.text(-3.95, -0.115, 0.060, ["בז משופר"], INK, 0.85, anchor="middle", font=FONT, squash=1.0)


def red_print(s, u, v, h, widths):
    for i, w in enumerate(widths):
        z = v - i * h * 1.6
        s.stroke([(u - w / 2, z), (u + w / 2, z)], h * 0.65, FADED_RED, 0.7, dash="0.014 0.005")


def spine(s, left):
    """Behind the canopy, then the rear fuselage: the engine bay's metal, the boom under the fin."""
    g = [(2.52, 1.165), (2.27, 1.090), (2.29, 1.035), (2.50, 1.085)]
    s.fill(g, DARK)
    s.fill(g, (0.25,) * 3, layer=s.hgt)
    for i in range(9):
        t = i / 9 + 0.05
        s.stroke([(2.52 - 0.25 * t, 1.16 - 0.075 * t), (2.50 - 0.21 * t, 1.087 - 0.05 * t)], 0.009, (0.62, 0.56, 0.48), 0.9)
    if left:
        s.dot((2.76, 1.08), 0.018, DARK, 0.9, 0.2)
        s.ring(2.76, 1.08, 0.027, 0.027, 0.005, INK, 0.5)
        s.stroke([(1.60, 0.905), (1.53, 0.900), (1.535, 0.865), (1.56, 0.840), (1.55, 0.822), (1.52, 0.822)], 0.011, YELLOW,
                 0.95, True)
    else:  # the round vent and its slats (560, 583, 818)
        s.dot((2.98, 0.82), 0.090, BLACK, 0.95, 0.2)
        s.ring(2.98, 0.82, 0.095, 0.095, 0.008, INK, 0.5)
        for i in range(-2, 3):
            s.stroke([(2.98 + i * 0.030, 0.75), (2.98 + i * 0.030, 0.89)], 0.010, (0.40, 0.38, 0.35), 0.9)
    y0 = 3.12 if left else 3.25
    for du, dv in ((0, 0), (0.035, 0.015), (-0.035, 0.015), (0.0, 0.033), (0.0, -0.022)):
        s.dot((y0 + du, 0.92 + dv), 0.009, YELLOW, 0.95)
    unread(s, y0, 1.01, 0.018, (0.03, 0.03))
    unread(s, 2.63, 1.04, 0.020, (0.07, 0.07))
    unread(s, 2.15, 1.04, 0.018, (0.05, 0.05))
    s.line([(2.92, 1.1), (2.82, 1.0), (2.80, 0.66)], 0.35)
    for y in (2.0, 1.42, 0.72, 0.05, -1.05):
        s.line([(y, 1.15), (y, 0.60)], 0.32)
        s.screws([(y - 0.02, 1.05), (y - 0.02, 0.62)], 0.04)
    s.fill([(1.17, 0.912), (1.06, 0.915), (1.05, 0.895), (1.10, 0.888)], OCHRE, 0.9)
    s.stroke([(1.22, 0.925), (1.15, 0.910)], 0.008, DARK, 0.7)
    stain(s, [(1.05, 0.90), (0.75, 0.86)], 0.03, SCUFF, 0.35)
    stain(s, [(2.3, 0.98), (1.9, 0.90), (1.3, 0.84)], 0.10, a=0.10)
    # The rear fuselage: grey, then the engine bay's bare metal behind y -3.9, its joints, its soot.
    for y in (-2.66, -3.22, -4.48, -5.08):
        s.line([(y, 0.15), (y, -0.25)], 0.38)
        s.screws([(y + 0.022, 0.12), (y + 0.022, -0.23)], 0.045)
    s.line([(-2.6, -0.02), (-3.3, -0.02)], 0.28)
    s.line([(-2.5, -0.275), (-4.7, -0.285), (-5.0, -0.31), (-7.0, -0.33)], 0.75, width=0.010)
    stain(s, [(-3.0, -0.31), (-5.0, -0.33), (-6.9, -0.35)], 0.07, a=0.30)
    s.fill(s.rrect(-4.12, 0.02, 0.20, 0.055, 0.002), OCHRE, 0.6)
    s.stroke([(-4.72, -0.055), (-4.46, -0.055)], 0.040, INK, 0.55, dash="0.030 0.022")  # the jet's number, unread
    s.stroke(s.rrect(-3.46, -0.435, 0.21, 0.155, 0.02), 0.007, FADED_RED, 0.8, close=True)
    unread(s, -3.46, -0.41, 0.014, (0.08, 0.06))
    bay = [(-3.88, -0.30), (-6.42, -0.34), (-6.42, -1.0), (-3.90, -1.0)]
    s.fill(bay, METAL, 0.80)
    s.fill([(-3.90, -0.31), (-4.50, -0.32), (-4.50, -0.70), (-3.92, -0.70)], (0.68, 0.64, 0.57), 0.75)
    s.stroke(s.rrect(-4.21, -0.52, 0.45, 0.29, 0.004), 0.007, FADED_RED, 0.85, close=True)
    red_print(s, -4.21, -0.43, 0.014, (0.30, 0.22, 0.18, 0.10))
    for y in (-3.89, -4.52, -5.15, -5.72, -6.42):
        s.line([(y, -0.32), (y - 0.02, -0.85)], 0.55)
        s.screws([(y + 0.02, -0.33), (y, -0.83)], 0.045)
    for y, a in ((-4.75, 0.18), (-5.45, 0.13), (-6.0, 0.20)):
        stain(s, [(y + 0.35, -0.36), (y, -0.50), (y - 0.45, -0.62)], 0.16, a=a)
    stain(s, [(-3.9, -0.76), (-5.0, -0.74), (-6.4, -0.66)], 0.16, a=0.28)
    s.stroke([(-2.03, -0.625), (-2.62, -0.645)], 0.045, DARK, 0.9)  # the fin slot of the missile under the bay
    # The boom under the fin: the formation light in two lengths, the hook's warning.
    for y, w, n in ((-5.09, 0.20, 1), (-5.45, 0.42, 2)):
        light(s, y, 0.165, w, 0.062, n)
    s.fill(s.rrect(-5.43, 0.020, 0.36, 0.165, 0.002), WHITE)
    small(s, -5.43, 0.040, 0.030, ["DANGER"], RED, 0.95)
    small(s, -5.43, -0.018, 0.026, ["ARRESTING HOOK"], RED, 0.95)
    s.fill([(-5.41, -0.022), (-5.45, -0.022), (-5.45, -0.045), (-5.462, -0.045), (-5.43, -0.075), (-5.398, -0.045),
            (-5.41, -0.045)], RED, 0.95)
    small(s, -5.10, 0.045, 0.016, ["WARNING"], a=0.6)
    unread(s, -5.10, 0.030, 0.010, (0.13,))
    s.line([(-5.22, 0.24), (-5.22, -0.12)], 0.4)
    s.line([(-4.95, 0.2), (-4.95, -0.12)], 0.35)
    s.line([(-5.75, 0.05), (-5.80, -0.25)], 0.35)


def cowl(s, left):
    """The intake's outer side."""
    lip = lambda z: 4.12 + (z - 0.38) * 1.882
    s.stroke([(lip(z) - 0.008, z) for z in (0.55, 0.2, -0.1, -0.5)], 0.020, (0.62, 0.63, 0.62), 0.55)
    s.screws([(lip(z) - 0.06, z) for z in (0.55, 0.2, -0.1, -0.5)], 0.045, 0.004)
    # The bare band from the roof down to the lip's foot, with its print; the grille ahead of it.
    band = [(2.97, 0.66), (2.55, 0.66), (2.57, -0.285), (2.65, -0.285)]
    s.fill(band, PALE)
    s.line([(2.55, 0.62), (2.57, -0.285), (2.65, -0.285)], 0.45)
    s.screws([(2.53, 0.58), (2.55, -0.27)], 0.045)
    stain(s, [(2.62, 0.1), (2.61, -0.25)], 0.06, SCUFF, 0.25)
    for u, w in ((2.80, 0.11), (2.66, 0.07)):
        unread(s, u, 0.595, 0.020, (w, w, w * 0.8))
    g = [(3.10, 0.285), (2.88, 0.270), (2.835, 0.130), (3.065, 0.160)]
    s.fill(g, (0.22, 0.23, 0.25))
    s.fill(g, (0.34,) * 3, layer=s.hgt)
    s.line(g, 0.7, close=True)
    for i in range(1, 10):
        t = i / 10
        s.stroke([(3.10 - 0.22 * t, 0.285 - 0.015 * t), (3.065 - 0.23 * t, 0.160 - 0.030 * t)], 0.008, (0.50, 0.53, 0.56), 0.9)
    for y in (3.42, 3.58):
        s.screws([(y, 0.62), (y, 0.52)], 0.022, 0.0045, a=0.6)
    s.line([(3.30, 0.66), (3.30, 0.32)], 0.30)
    unread(s, 2.43, 0.265, 0.020, (0.14,))
    s.line([(2.33, 0.30), (2.33, -0.20)], 0.35)
    s.line([(2.06, 0.55), (2.06, 0.05)], 0.25)
    s.panel(2.225, -0.265, 0.31, 0.195, 0.006, a=0.35)
    if left:
        for y, z, t in ((3.66, 0.565, "11L"), (2.625, -0.390, "22L"), (2.535, -0.390, "22L"), (2.33, -0.355, "46L"),
                        (2.33, -0.405, "46L")):
            small(s, y, z, 0.028, [t], a=0.85)
    else:
        for y, z in ((3.66, 0.575), (2.625, -0.380), (2.535, -0.380), (2.33, -0.345), (2.33, -0.395)):
            unread(s, y, z, 0.024, (0.05,))
    s.line([(2.55, -0.40), (2.45, -0.52), (2.2, -0.66), (0.3, -0.70), (-2.6, -0.70)], 0.45)
    s.dot((1.97, -0.53), 0.010, WHITE, 0.9)
    s.line([(1.02, -0.135), (0.45, -0.145)], 0.45)
    for y in (0.45, -0.72, -1.55, -2.45):
        s.line([(y, 0.22), (y, -0.68)], 0.32)
        s.screws([(y - 0.022, 0.18), (y - 0.022, -0.66)], 0.05, 0.004, a=0.28)
    small(s, -0.37, -0.360, 0.024, ["DANGER"], FADED_RED, 0.9)
    red_print(s, -0.37, -0.385, 0.015, (0.26, 0.27, 0.25, 0.27, 0.24, 0.26, 0.13))
    for y, z in ((-1.12, -0.550), (-1.20, -0.37), (-1.45, -0.37), (-1.45, -0.55)):
        unread(s, y, z, 0.020, (0.08,))
    s.stroke([(-2.03, -0.625), (-2.62, -0.645)], 0.045, DARK, 0.9)
    # The launchers' fittings along the lower corner.
    for y, r in ((1.49, 0.042), (0.90, 0.026), (0.70, 0.034), (0.52, 0.020), (0.27, 0.060), (-1.10, 0.022), (-1.55, 0.030),
                 (-2.10, 0.045), (-2.45, 0.022)):
        s.dot((y, -0.735), r, DARK, 0.92, 0.15)
        s.ring(y, -0.735, r * 1.3, r * 1.3, 0.005, (0.55, 0.53, 0.48), 0.5)
    s.fill(s.rrect(0.775, -0.738, 0.045, 0.06, 0.003), PALE, 0.8)
    small(s, 1.13, -0.745, 0.030, ["1093"], a=0.7)
    s.panel(0.87, -0.738, 1.30, 0.075, 0.01, a=0.4)
    stain(s, [(1.52, -0.67), (0.9, -0.69), (0.2, -0.67), (-1.2, -0.69), (-2.5, -0.68)], 0.09, a=0.30)
    for y in (0.40, 0.05, -0.65, -1.35, -2.1):
        stain(s, [(y, -0.10), (y - 0.05, -0.40), (y - 0.15, -0.66)], 0.05, a=0.16)
    stain(s, [(0.42, 0.20), (0.34, 0.02), (0.30, -0.14)], 0.02, DARK, 0.5)


def top(s):
    """The upper side, (x, y), from 673 in a turn."""
    le = lambda x: 1.30 - (x - 1.55)
    for d in (-1, 1):
        # The intakes' roofs: the ramp's joint and slot, the pale worn band, the louvres.
        s.line([(d * 0.74, 3.30), (d * 1.55, 3.30)], 0.85, width=0.010)
        s.fill(s.rrect(d * 0.90, 3.24, 0.20, 0.075, 0.01), DARK, 0.9)
        s.fill([(d * 0.74, 2.95), (d * 1.60, 2.95), (d * 1.60, 2.55), (d * 0.74, 2.55)], PALE, 0.70)
        for x, y, w, a in ((0.95, 2.80, 0.16, 0.30), (1.32, 2.72, 0.20, 0.26), (1.12, 2.35, 0.24, 0.16), (1.45, 2.05, 0.16, 0.12)):
            stain(s, [(d * x, y), (d * (x + 0.08), y - 0.16)], w, SCUFF, a)
        s.line([(d * 0.74, 2.55), (d * 1.60, 2.55)], 0.40)
        s.screws([(d * 0.76, 2.98), (d * 1.58, 2.98)], 0.04)
        _grille(s, d * 1.13, 1.43, 0.49, 0.165, 24, True)
        stain(s, [(d * 1.13, 1.33), (d * 1.12, 0.9)], 0.40, a=0.10)
        unread(s, d * 1.10, 1.84, 0.026, (0.20, 0.24, 0.16))
        s.line([(d * 0.76, 0.62), (d * 1.55, 0.62)], 0.42)
        s.line([(d * 0.50, 0.20), (d * 0.50, -0.60), (d * 0.47, -2.10), (0, -2.12)], 0.70, width=0.008)  # the speed brake
        s.screws([(d * 0.46, 0.15), (d * 0.46, -0.60), (d * 0.43, -2.06), (0, -2.08)], 0.05)
        for y in (0.10, -0.62, -1.43):
            s.dot((d * 0.40, y), 0.036, OCHRE, 0.65)
        s.dot((d * 1.43, -2.03), 0.036, OCHRE, 0.65)
        s.dot((d * 0.71, -0.62), 0.055, RED, 0.30)
        for i in range(9):  # the fastenings along the wing's root
            s.dot((d * 1.42, 0.10 - i * 0.29), 0.020, DARK, 0.65, 0.3)
        for y in (-1.05, -2.62, -3.35, -4.45):
            s.line([(d * 0.52, y), (d * 1.95, y)], 0.40)
            s.screws([(d * 0.55, y + 0.022), (d * 1.90, y + 0.022)], 0.05)
        s.line([(d * 1.50, 0.6), (d * 1.50, -4.9)], 0.38)
        # The wing: its joints, the walkway's dashed boxes along the flap and the aileron.
        s.line([(d * 2.15, le(2.15) - 0.22), (d * 5.85, le(5.85) - 0.22)], 0.40)
        s.screws([(d * 2.15, le(2.15) - 0.245), (d * 5.85, le(5.85) - 0.245)], 0.045)
        s.line([(d * 2.15, le(2.15) - 1.35), (d * 5.0, le(5.0) - 1.25)], 0.22)
        for x in (2.85, 3.90, 4.95):
            s.line([(d * x, le(x) - 0.22), (d * x, -3.3 - max(0, x - 3.0) * 0.2)], 0.22)
        fore = [(d * 2.02, -3.13), (d * 2.77, -3.15), (d * 3.97, -3.43), (d * 4.87, -3.74), (d * 5.6, -3.98)]
        aft = [(d * 2.02, -4.28), (d * 2.9, -4.14), (d * 3.89, -4.02), (d * 4.87, -4.27), (d * 5.60, -4.44)]
        s.line(fore, 0.45)
        s.line(aft, 0.70, width=0.009)
        for line in (fore, aft):
            s.screws([(x, y + 0.03) for x, y in line], 0.05)
        for box in ([(3.20, -3.53), (3.56, -3.55), (3.54, -3.92), (3.18, -3.90)], [(4.30, -3.66), (4.72, -3.80), (4.88, -4.12), (4.42, -4.02)],
                    [(3.92, -3.45), (3.90, -4.0)], [(2.77, -3.16), (2.77, -3.36)], [(2.40, -3.14), (2.40, -3.34)]):
            p = [(d * x, y) for x, y in box]
            s.stroke(p, 0.022, INK, 0.55, close=len(p) > 2, dash="0.055 0.020")
        stain(s, [(d * 4.66, -4.02), (d * 4.66, -4.62)], 0.20, a=0.32)
        stain(s, [(d * 4.66, -4.10), (d * 4.52, -4.18)], 0.10, DARK, 0.6)
        s.stroke([(d * 5.54, -4.45), (d * 5.54, -5.1)], 0.016, DARK, 0.85)
        s.line([(d * 3.89, -4.02), (d * 3.89, -4.85)], 0.6, width=0.008)
        # Its stains: the smudge behind the leading edge, the scuffed root.
        k = 1 if d < 0 else 0.6
        for w, a in ((0.34, 0.28), (0.18, 0.30)):
            stain(s, [(d * 4.12, -1.72), (d * 3.92, -1.55), (d * 3.80, -1.42)], w, a=a * k)
        stain(s, [(d * 2.92, -1.0), (d * 3.0, -1.35)], 0.14, a=0.22 * k)
        stain(s, [(d * 1.90, -1.55), (d * 2.06, -2.0), (d * 2.08, -2.7), (d * 1.95, -3.2)], 0.30, a=0.34 * k)
        stain(s, [(d * 1.62, -2.30), (d * 1.92, -2.45), (d * 1.96, -3.05), (d * 1.86, -3.55)], 0.12, a=0.14)
        for x, y in ((2.9, -2.72), (3.2, -1.90), (2.55, -4.40), (4.65, -4.70), (5.35, -3.2), (5.85, -4.55), (2.3, -0.6)):
            unread(s, d * x, y, 0.026, (0.13, 0.17, 0.13))
        tip = [(d * 6.33, -3.88), (d * 6.27, -3.86), (d * 6.08, -4.34), (d * 6.14, -4.36)]
        s.fill(tip, STRIP)
        s.line(tip, 0.4, close=True)
        # The stabilators.
        s.line([(d * 3.55, -7.65), (d * 3.55, -9.0)], 0.3)
        s.line([(d * 2.2, -8.75), (d * 4.0, -8.95)], 0.35)
        for x, y in ((3.70, -8.80), (3.05, -9.05), (2.45, -8.60)):
            unread(s, d * x, y, 0.028, (0.13, 0.17, 0.13))
        # The bare metal ahead of the nozzles, stained brown, its joints.
        s.fill([(d * 0.10, -5.80), (d * 1.30, -5.80), (d * 1.30, -6.40), (d * 0.10, -6.40)], (0.60, 0.55, 0.49), 0.85)
        for x, w, a in ((0.35, 0.25, 0.30), (0.75, 0.20, 0.16), (1.10, 0.25, 0.30)):
            stain(s, [(d * x, -5.85), (d * x, -6.40)], w, (0.42, 0.30, 0.22), a)
        s.fill([(d * 0.10, -6.38), (d * 1.32, -6.38), (d * 1.32, -7.3), (d * 0.10, -7.3)], SOOT, 0.80)
        for y in (-5.80, -6.05, -6.40):
            s.line([(d * 0.10, y), (d * 1.32, y)], 0.6)
            s.screws([(d * 0.12, y + 0.02), (d * 1.30, y + 0.02)], 0.05)
    _grille(s, 0.0, 2.46, 0.55, 0.18, 9, False)
    s.fill([(-0.45, 7.06), (-0.28, 7.10), (-0.26, 7.02), (-0.40, 6.98)], (0.72, 0.30, 0.18), 0.85)  # 802's chipped primer
    s.line([(0, 8.05), (0, 7.2)], 0.25)
    s.dot((0.0, -1.82), 0.036, OCHRE, 0.65)
    unread(s, 0.05, 0.66, 0.030, (0.12, 0.20, 0.20, 0.12))
    unread(s, 0.0, -1.62, 0.030, (0.14, 0.18, 0.14))
    s.dot((1.13, -0.80), 0.036, DARK, 1, 0.1)
    for y, w in ((0.9, 0.5), (-0.4, 0.4), (-3.0, 0.5), (-4.8, 0.5)):
        stain(s, [(0.25, y), (0.15, y - 0.8)], w, a=0.06)


def fin_face(s):
    fin(s)
    for z0, z1 in ((0.45, 1.2), (1.1, 2.0)):  # the runs under the hinges
        stain(s, [on_fin(0.76, z1), on_fin(0.80, z0)], 0.08, a=0.12)
    stain(s, [on_fin(0.05, 0.5), on_fin(0.05, 3.0)], 0.05, SCUFF, 0.15)
    s.stroke([(-5.65, 0.86), (-5.81, 0.86)], 0.022, INK, 0.45, dash="0.016 0.007")  # the serial, too faint to read


def sheets():
    """name -> (sheet, the darker grey's outlines)."""
    out = {}
    for name, flip, draw, field in (("left", True, left_side, SIDE), ("right", False, right_side, SIDE),
                                    ("cowl_left", True, lambda s: cowl(s, True), COWL),
                                    ("cowl_right", False, lambda s: cowl(s, False), COWL)):
        s = Sheet(320, -6.5, 8.3, -0.9, 1.25, flip)
        draw(s)
        out[name] = s, field
    s = Sheet(200, -6.8, 6.8, -9.6, 10.3)
    top(s)
    out["top"] = s, TOP
    s = Sheet(200, -8.4, -4.3, 0.3, 3.45, True)
    fin_face(s)
    out["fin"] = s, FIN
    return out


if __name__ == "__main__":
    write_all(sheets(), OUT)
