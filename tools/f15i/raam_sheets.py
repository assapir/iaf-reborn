# The F-15I Ra'am's flat drawings (docs/f15i.md §7.1): the camouflage's course on the sides and the fins' inner faces,
# and the small details (joints, screws, latches, stencils, grilles) of the sides, the top and the fins, in metres on the
# airframe's frame. Places and wording are read off photographs laid flat on setup's model (201, 217, 232, 250 and the
# 2016 plan view: shared/extra/planes/f15i/CREDITS.md). Print no photograph shows the words of is a row of dashes.
#   python3 tools/f15i/raam_sheets.py    # writes crates/iaf-tools/data/raam/sheet_*.png (rsvg-convert, magick, numpy)
# Each sheet: sheet_<name>.png the details' colour with alpha, sheet_<name>_relief.png their height (red: grey 128 the
# skin, darker cut) and shine (green: lighter smoother); sheet_<name>_field.png the camouflage as labels, 2.5 cm a cell
# (0 none: the plan view's; 1 sand, 2 tan, 3 green). Setup reads them (crates/iaf-tools/src/raam_paint.rs).
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "f16"))
from sufa_paint import Sheet, unread  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "crates", "iaf-tools", "data", "raam")
FIELD_PX = 40  # px a metre of the label maps
SAND, TAN, GREEN = (1, 0, 0), (0, 1, 0), (0, 0, 1)  # the labels' masks: red 1, green 2, blue 3
INK = (0.20, 0.20, 0.22)  # the stencils, faded
FAINT = (0.42, 0.44, 0.46)  # the older print under them (217's conformal tank)
DARK = (0.10, 0.10, 0.11)
RED, YELLOW, SLATE = (0.66, 0.13, 0.15), (0.86, 0.63, 0.10), (0.20, 0.23, 0.28)
STRIP = (0.42, 0.40, 0.33)  # the formation lights, off
GREY = (0.61, 0.645, 0.672)  # raam_paint.rs UNDER
DISC = (0.60, 0.66, 0.70)
FONT = "Heebo"

# The camouflage on the sides, (y, z), smooth closed curves painted in order. The left: 232's, its green behind the
# cockpit as 201 shows it from nearer; the right: 201's. Where nothing is painted the plan view goes on.
LEFT = [
    (SAND, [(8.3, -1.0), (8.3, 0.75), (7.0, 0.9), (6.0, 1.3), (3.0, 1.3), (1.0, 1.05), (0.95, 0.6), (0.9, -1.0)]),
    (TAN, [(8.4, -0.6), (8.4, 0.9), (7.2, 1.1), (6.85, 0.90), (6.62, 0.76), (6.42, 0.66), (6.15, 0.585), (5.8, 0.55),
           (5.55, 0.47), (5.44, 0.32), (5.42, 0.1), (5.45, -0.6)]),
    (GREEN, [(4.82, -0.6), (4.84, 0.2), (4.85, 0.42), (4.78, 0.60), (4.60, 0.75), (4.3, 0.85), (3.9, 0.89),
             (3.4, 0.92), (2.9, 0.93), (2.4, 0.92), (1.9, 0.86), (1.45, 0.78), (1.25, 0.66), (1.25, 0.4), (1.3, -0.6)]),
]
RIGHT = [
    (SAND, [(8.3, -1.0), (8.3, 0.75), (7.0, 0.9), (6.0, 1.3), (3.0, 1.3), (2.75, 1.1), (2.7, -1.0)]),
    (TAN, [(7.58, -0.6), (7.57, 0.2), (7.50, 0.36), (7.38, 0.50), (7.20, 0.63), (7.05, 0.75), (6.9, 0.95),
           (6.2, 0.95), (6.05, 0.74), (5.85, 0.71), (5.68, 0.62), (5.52, 0.49), (5.42, 0.33), (5.38, 0.2),
           (5.38, -0.6)]),
    (GREEN, [(4.86, -0.6), (4.87, 0.3), (4.87, 0.48), (4.80, 0.66), (4.66, 0.82), (4.40, 0.92), (3.9, 0.98),
             (3.3, 1.02), (2.6, 1.05), (2.5, 0.4), (2.6, -0.6)]),
]
# The intakes' and conformal tanks' outer sides, on their own sheet ("cowl"): the left one's, then the right one's.
COWL_LEFT = [
    (SAND, [(4.6, -1), (4.6, 0.9), (1.5, 0.9), (0.2, 0.8), (0.1, 0.4), (0.2, -1)]),
    (TAN, [(4.8, 0.9), (3.86, 0.8), (3.80, 0.60), (3.82, 0.50), (3.90, 0.40), (3.98, 0.25), (4.8, 0.2)]),
]
COWL_RIGHT = [
    (TAN, [(4.8, -1), (4.8, 0.9), (2.2, 0.9), (2.28, 0.6), (2.35, 0.4), (2.4, -1)]),
    (GREEN, [(2.30, -1), (2.34, 0.4), (2.26, 0.62), (2.2, 0.9), (0.5, 0.9), (0.3, 0.6), (0.2, 0.3), (0.1, -1)]),
]


def words(s, u, v, h, title, lines, colour=INK, a=0.8, lead=1.5):
    """A stencil centred on u: its title, larger, over its lines."""
    if title:
        s.text(u, v, h * 1.7, [title], colour, a, anchor="middle", font=FONT, squash=0.95)
        v -= h * 1.7
    s.text(u, v, h, lines, colour, a, anchor="middle", font=FONT, squash=0.85, lead=lead)


def caution(s, u, v, widths, title="CAUTION", h=0.014, a=0.8):
    """A stencil whose title alone can be read."""
    s.text(u, v, h * 1.9, [title], INK, a, anchor="middle", font=FONT, squash=0.95)
    unread(s, u, v - h * 1.7, h, widths)


def triangle(s, u, v, w):
    """The red ejection-seat triangle, its point down, DANGER along its three sides; (u, v) its top edge's middle."""
    h = w * 0.98
    d = -1 if s.flip else 1
    s.fill([(u - w / 2, v), (u + w / 2, v), (u, v - h)], RED)
    s.stroke([(u - w * 0.42, v - 0.006), (u + w * 0.42, v - 0.006)], 0.003, (0.8, 0.4, 0.4), 0.5)
    for x, z, turn in ((u, v + h * 0.08, 0), (u - d * w * 0.45, v - h * 0.5, 62), (u + d * w * 0.45, v - h * 0.5, -62)):
        s.text(x, z, h * 0.12, ["DANGER"], RED if turn else INK, 0.85, turn, anchor="middle", font=FONT, squash=1.1)


def latch(s, y, z, lean=0.035):
    """A door's latch: a slim oval ring and its dark bolt at the top."""
    s.stroke([(y, z), (y - 0.008, z - 0.04), (y + lean - 0.012, z - 0.10), (y + lean, z - 0.115),
              (y + lean + 0.012, z - 0.10), (y + 0.018, z - 0.035)], 0.0035, INK, 0.6, True, True)
    s.dot((y + 0.002, z), 0.008, DARK, 0.8, 0.3)
    s.stroke([(y + lean, z - 0.115), (y + lean - 0.004, z - 0.17)], 0.010, INK, 0.10)  # its run-down dirt


def seam(s, pts, a=0.45):
    """A door's joint with its close rows of screws on both sides."""
    s.line(pts, a)
    for o in (0.012, -0.012):
        s.screws([(u, v + o) for u, v in pts], 0.028, 0.003, a=0.32)


def warning(s, u, v):
    words(s, u, v, 0.016, "WARNING", ["THIS AIRCRAFT CONTAINS A CARTRIDGE-", "ACTUATED EMERGENCY ESCAPE SYSTEM",
                                      "EQUIPPED WITH EXPLOSIVE CHARGES", "SEE TO 1S1F-15I-2-9", "FOR COMPLETE INSTRUCTIONS"])


def nose(s, left):
    """What both sides of the nose share: the radome's joint, the doors' joints, the latches, the formation light."""
    s.line([(8.08, z / 10) for z in range(-7, 9)], 0.8, width=0.008)
    s.stroke([(8.062, z / 10) for z in range(-7, 9)], 0.010, (0.80, 0.80, 0.76), 0.55)
    s.screws([(8.035, z / 10) for z in range(-6, 8)], 0.05, 0.004)
    s.line([(6.72, -0.6), (6.70, 0.1), (6.68, 0.45), (6.66, 0.70)], 0.30)
    seam(s, [(6.70, 0.03), (5.25, 0.0)])
    s.line([(6.70, -0.52), (5.35, -0.54), (3.72, -0.52)], 0.35)
    seam(s, [(8.02, 0.44), (7.4, 0.52), (6.85, 0.595)], 0.4)
    for y in (7.95, 7.40, 6.92, 6.78, 6.30, 5.80, 5.42) if left else (7.92, 7.42, 6.92, 6.78, 6.02, 5.60):
        latch(s, y, -0.40)
    for y in (4.87, 4.56, 4.03, 3.74) if left else (5.37, 4.87, 4.31, 3.79):
        latch(s, y, -0.33)
    y0, y1 = (6.36, 5.46) if left else (6.56, 5.70)
    c = s.rrect((y0 + y1) / 2, -0.115, y0 - y1, 0.068, 0.004)
    s.fill(c, STRIP)
    s.fill(c, (0.70,) * 3, layer=s.gloss)
    s.line(c, 0.55, close=True, width=0.005)
    s.fill([(5.62, -0.09), (y1, -0.09), (y1, -0.145), (5.62, -0.145)], (0.55, 0.54, 0.47), 0.35 if left else 0)
    # The canopy's sill: the joint under its rail, the screws of the windscreen's frame.
    s.line([(6.05, 0.735), (4.6, 0.86), (3.02, 1.01)], 0.75, width=0.007)
    s.screws([(6.85, 0.80), (6.3, 0.755), (6.0, 0.765)], 0.04, 0.0035)
    s.screws([(5.9, 0.775), (4.4, 0.905), (3.1, 1.03)], 0.06, 0.0035)
    s.line([(5.42, -0.02), (5.50, -0.2), (5.56, -0.42), (5.56, -0.55)], 0.35)
    s.line([(3.72, -0.03), (3.72, -0.35), (3.76, -0.50)], 0.40)
    s.line([(3.28, 0.98), (3.27, 0.70)], 0.35)
    s.line([(2.82, 1.02), (2.82, 0.66)], 0.35)
    s.screws([(2.80, 1.0), (2.80, 0.68)], 0.04)
    for du, dv in ((0, 0), (0.032, 0.022), (-0.032, 0.022), (0.026, -0.024), (-0.026, -0.024)):
        s.dot((2.90 + du, 0.83 + dv), 0.0085, DARK, 0.85, 0.25)
    for y, z in ((3.36, 0.90), (3.26, 0.90), (2.18, 0.63), (2.02, 0.63)):
        s.text(y, z, 0.022, ["12L" if y > 3 else "72L"] if left else ["12R" if y > 3 else "72R"], INK, 0.6, font=FONT)


def left_side(s):
    nose(s, True)
    # The armament panel's black outline low behind the radome.
    p = [(7.92, -0.32), (7.46, -0.34), (7.50, -0.51), (7.98, -0.50)]
    s.stroke(p, 0.011, INK, 0.85, close=True)
    s.text(7.70, -0.385, 0.022, ["ARMAMENT"], INK, 0.7, anchor="middle", font=FONT)
    caution(s, 7.12, -0.38, (0.17, 0.14, 0.18, 0.12))
    words(s, 6.38, 0.205, 0.013, "CAUTION", ["PROBE TO BE HANDLED BY", "AUTHORIZED PERSONNEL ONLY"])
    # The boarding steps: the black line down to STEP and the step's door.
    s.stroke([(4.99, 0.835), (4.975, 0.70), (4.955, 0.47)], 0.032, SLATE, 0.95, True)
    s.text(4.955, 0.425, 0.030, ["STEP"], INK, 0.75, anchor="middle", font=FONT)
    s.panel(4.95, 0.355, 0.145, 0.095, 0.012, a=0.6)
    s.panel(5.15, 0.645, 0.175, 0.155, 0.008, a=0.3)
    s.panel(5.15, 0.645, 0.12, 0.105, 0.008, False, a=0.3)
    triangle(s, 4.72, 0.795, 0.125)
    triangle(s, 3.85, 0.880, 0.125)
    warning(s, 4.27, 0.825)
    # The canopy's outside handle: its positions on an arc, the arrow, the handle in its well.
    s.text(4.665, 0.638, 0.024, ["HOLD"], INK, 0.8, anchor="middle", font=FONT)
    s.text(4.565, 0.670, 0.024, ["UP"], INK, 0.8, anchor="middle", font=FONT)
    s.text(4.745, 0.585, 0.024, ["DOWN"], INK, 0.8, anchor="middle", font=FONT)
    s.text(4.785, 0.422, 0.024, ["LOCK"], INK, 0.8, anchor="middle", font=FONT)
    for u, v, du, dv in ((4.565, 0.650, 0.004, 0.022), (4.615, 0.632, 0.010, 0.020), (4.668, 0.592, 0.016, 0.016),
                         (4.692, 0.435, 0.016, 0.004)):
        s.stroke([(u - du / 2, v - dv / 2), (u + du / 2, v + dv / 2)], 0.015, SLATE, 0.9)
    s.stroke([(4.692, 0.475), (4.695, 0.52), (4.690, 0.545)], 0.013, SLATE, 0.9, True)
    s.fill([(4.712, 0.540), (4.670, 0.540), (4.686, 0.578)], SLATE, 0.9)
    well = [(4.685, 0.425), (4.68, 0.45), (4.60, 0.475), (4.555, 0.49), (4.54, 0.47), (4.55, 0.445), (4.62, 0.42),
            (4.665, 0.41)]
    s.line(well, 0.8, True, True, 0.006)
    s.fill(well, (0.66,) * 3, 1, True, s.hgt)
    s.stroke(s.rrect(4.60, 0.452, 0.022, 0.024, 0.004), 0.004, INK, 0.7, close=True)
    s.text(4.575, 0.393, 0.019, ["PUSH"], INK, 0.65, anchor="middle", font=FONT)
    s.text(4.63, 0.355, 0.024, ["CANOPY"], INK, 0.8, font=FONT)
    s.text(4.63, 0.308, 0.024, ["CONTROL HANDLE"], INK, 0.8, font=FONT)
    # The rescue arrow (its word Hebrew) to the canopy's jettison handle, its plate and print.
    tail, tip = np.array((4.60, 0.335)), np.array((4.955, 0.045))
    d = (tip - tail) / np.hypot(*(tip - tail))
    n = np.array((-d[1], d[0]))
    size = np.hypot(*(tip - tail))
    at = lambda t, o: tuple(tail + d * t * size + n * o)
    arrow = [at(0.0, 0.045), at(0.08, 0.0), at(0.0, -0.045), at(0.66, -0.045), at(0.62, -0.085), at(1, 0),
             at(0.62, 0.085), at(0.66, 0.045)]
    s.fill(arrow, YELLOW)
    s.stroke(arrow, 0.010, INK, 0.95, close=True)
    s.text(*at(0.36, -0.020), 0.055, ["הצלה"], INK, 1, -np.degrees(np.arctan2(-d[1], d[0])), anchor="middle", font=FONT)
    words(s, 5.03, 0.165, 0.016, "", ["PULL &quot;T&quot; HANDLE", "SECURE CABLE 1 FT AWAY", "PULL TO JETTISON", "CANOPY"])
    plate = s.rrect(5.04, -0.015, 0.140, 0.100, 0.012)
    s.fill(plate, YELLOW)
    s.line(plate, 0.6, close=True)
    s.text(5.04, 0.010, 0.016, ["PUSH TO"], INK, 0.85, anchor="middle", font=FONT)
    unread(s, 5.04, -0.018, 0.012, (0.10, 0.08, 0.10))
    s.dot((5.00, 0.075), 0.009, DARK, 0.9, 0.2)
    s.stroke([(5.19, -0.105), (4.89, -0.105), (4.89, -0.195), (5.19, -0.195)], 0.004, INK, 0.7, close=True)
    unread(s, 5.12, -0.125, 0.013, (0.10, 0.12, 0.10))
    unread(s, 4.96, -0.140, 0.012, (0.10, 0.10))
    s.text(5.00, -0.435, 0.085, ["E"], INK, 0.95, anchor="middle", font=FONT, squash=1.25)
    unread(s, 5.00, -0.465, 0.011, (0.09, 0.08))
    seam(s, [(4.92, 0.0), (3.72, -0.03)])
    s.line([(4.92, 0.0), (4.90, -0.25), (4.90, -0.50)], 0.4)
    # Under the intake's lip: small print, a drain.
    caution(s, 3.60, -0.325, (0.16, 0.18, 0.17))
    caution(s, 3.27, -0.325, (0.19, 0.17, 0.19))
    caution(s, 3.30, -0.500, (0.18, 0.16))
    caution(s, 3.85, -0.560, (0.17,), a=0.7)
    caution(s, 4.20, -0.535, (0.20,), "DANGER", a=0.7)
    s.panel(3.03, -0.42, 0.10, 0.17, 0.005, False, a=0.4)
    s.fill([(3.55, -0.545), (3.49, -0.548), (3.47, -0.60), (3.51, -0.61)], DARK, 0.85, True)
    spine(s)
    s.text(1.60, 0.61, 0.065, ["2."], INK, 0.8, font=FONT)


def right_side(s):
    nose(s, False)
    words(s, 6.46, 0.185, 0.014, "CAUTION", ["PROBE TO BE HANDLED BY", "AUTHORIZED PERSONNEL ONLY"])
    words(s, 6.27, -0.250, 0.014, "WARNING", ["ONLY QUALIFIED PERSONNEL", "ARE AUTHORIZED TO SERVICE", "OXYGEN SYSTEM"])
    caution(s, 7.15, -0.395, (0.27, 0.29, 0.26, 0.22))
    s.panel(7.58, 0.005, 0.33, 0.255, 0.004, a=0.3)
    triangle(s, 4.65, 0.790, 0.135)
    triangle(s, 3.80, 0.870, 0.135)
    warning(s, 4.24, 0.820)
    # The rescue plate: "rescue", then "the canopy's jettison handle is on the other side" (201).
    plate = [(5.32, 0.335), (4.93, 0.335), (4.955, 0.110), (5.35, 0.110)]
    s.fill(plate, (0.13, 0.12, 0.11))
    s.fill([(5.285, 0.322), (4.965, 0.322), (4.975, 0.232), (5.295, 0.232)], YELLOW)
    s.text(5.13, 0.250, 0.060, ["הצלה"], (0.13, 0.12, 0.11), 1, anchor="middle", font=FONT, squash=1.0)
    s.text(5.14, 0.180, 0.032, ["ידית השלכת חופה", "בצד שני"], YELLOW, 0.95, anchor="middle", font=FONT, squash=0.9)
    seam(s, [(5.42, -0.02), (3.72, -0.04)])
    caution(s, 3.62, -0.10, (0.18, 0.17, 0.18))
    caution(s, 3.30, -0.10, (0.20, 0.18, 0.20))
    caution(s, 3.12, -0.455, (0.26, 0.28))
    s.fill([(3.26, -0.555), (3.20, -0.545), (2.95, -0.59), (3.0, -0.60)], DARK, 0.8, True)
    spine(s)


def spine(s):
    """The spine's side behind the canopy, the rear fuselage under the wing and the boom's fairing, both sides."""
    # The cooling air's grille behind the canopy: dark, with pale ribs.
    g = [(2.67, 1.115), (2.42, 1.045), (2.44, 0.985), (2.64, 1.02)]
    s.fill(g, DARK)
    s.fill(g, (0.25,) * 3, layer=s.hgt)
    for i in range(9):
        t = i / 9 + 0.05
        s.stroke([(2.67 - 0.25 * t, 1.110 - 0.07 * t), (2.64 - 0.20 * t, 1.022 - 0.035 * t)], 0.009, (0.72, 0.70, 0.64), 0.9)
    s.dot((2.87, 1.01), 0.018, DARK, 0.85, 0.2)
    s.ring(2.87, 1.01, 0.026, 0.026, 0.005, INK, 0.5)
    for y in (2.25, 1.15, 0.05, -1.05):
        s.line([(y, 1.2), (y, 0.60)], 0.35)
        s.screws([(y - 0.02, 1.05), (y - 0.02, 0.62)], 0.04)
    caution(s, 1.80, 0.78, (0.20, 0.17, 0.12), h=0.012, a=0.6)
    # Under the wing's rear and on the boom's fairing ahead of the stabilator.
    for y in (-2.60, -3.60, -4.55):
        s.line([(y, 0.15), (y, -0.75)], 0.38)
        s.screws([(y + 0.022, 0.12), (y + 0.022, -0.70)], 0.045)
    s.line([(-2.6, -0.02), (-4.55, -0.02)], 0.28)
    s.panel(-3.10, -0.20, 0.34, 0.20, 0.03, a=0.35)
    s.panel(-4.05, -0.18, 0.30, 0.22, 0.03, a=0.35)
    for y in (-5.10, -5.30, -5.48):  # three pale plates between rivet rows (201), dark slots at dusk (232)
        s.fill(s.rrect(y, -0.14, 0.13, 0.085, 0.004), (0.76, 0.79, 0.80), 0.45)
        s.line(s.rrect(y, -0.14, 0.13, 0.085, 0.004), 0.4, close=True)
    for y in (-5.00, -5.20, -5.39, -5.58):
        s.screws([(y, 0.10), (y, -0.36)], 0.04, 0.0045)
    caution(s, -4.80, -0.13, (0.10, 0.09), "WARNING", 0.010, 0.6)
    s.line([(-4.95, 0.2), (-4.98, -0.2), (-4.9, -0.45)], 0.4, True)
    s.line([(-5.75, 0.05), (-5.80, -0.45)], 0.35)


def cowl(s, left):
    """The intake's and the conformal tank's outer side."""
    # The scuffed lip.
    lip = lambda z: 4.12 + (z - 0.38) * 1.882
    for o, a in ((0.02, 0.30), (0.05, 0.18), (0.085, 0.10)):
        s.stroke([(lip(z) - o, z) for z in (0.55, 0.2, -0.1, -0.5)], 0.04, (0.50, 0.49, 0.47), a)
    s.screws([(lip(z) - 0.12, z) for z in (0.55, 0.2, -0.1, -0.5)], 0.045, 0.0045)
    s.line([(3.30, 0.66), (3.30, 0.40)], 0.35)
    # The plate at the tank's front, left in grey (201 and 217, both sides).
    p = [(3.04, 0.70), (2.52, 0.70), (2.52, 0.41), (3.14, 0.41), (3.20, 0.60)] if left else \
        [(3.10, 0.70), (2.72, 0.70), (2.72, 0.41), (3.40, 0.40), (3.18, 0.60)]
    s.fill(p, GREY)
    s.line(p, 0.35, close=True)
    if left:
        words(s, 3.42, 0.405, 0.014, "", ["SERVICE THIS AIRCRAFT WITH GRADE", "JP-8 FUEL, REF TO 2481-1-1A"], a=0.7)
    unread(s, 3.44, 0.51, 0.018, (0.05, 0.07))
    inlet = ["THE INLET DUCT AND", "A 25 FOOT ADJACENT AREA", "MUST BE FREE OF ALL LOOSE", "OBJECTS PRIOR TO AND",
             "DURING ENGINE OPERATION"]
    words(s, 3.18 if left else 3.50, 0.205 if left else 0.295, 0.0155, "CAUTION", inlet, a=0.75)
    # The conformal tank: the sealant along its front joint and under its shoulder, print worn faint, its number.
    joint = [(3.06, 0.39), (3.00, 0.20), (2.90, -0.02), (2.74, -0.25), (2.52, -0.47)] if left else \
        [(3.28, 0.38), (3.18, 0.18), (3.04, -0.02), (2.88, -0.20), (2.60, -0.45)]
    s.stroke(joint, 0.030, (0.50, 0.46, 0.39), 0.80, True)
    s.stroke(joint, 0.040, (0.62,) * 3, 1, True, layer=s.hgt)
    s.stroke([(u + 0.012, v) for u, v in joint], 0.005, DARK, 0.45, True)
    s.screws([(u - 0.05, v) for u, v in joint], 0.05, 0.004)
    shoulder = [(3.06, 0.39), (2.6, 0.29), (2.1, 0.235), (1.5, 0.23), (0.9, 0.20)]
    s.stroke(shoulder, 0.018, (0.45, 0.40, 0.33), 0.60, True)
    s.stroke(shoulder, 0.024, (0.40,) * 3, 1, True, layer=s.hgt)
    words(s, 2.60 if left else 2.76, 0.185 if left else 0.150, 0.0155, "CAUTION", inlet, FAINT, 0.55)
    words(s, 2.24 if left else 2.31, 0.045 if left else 0.0, 0.0150, "WARNING",
          ["WHEN WORKING", "IN THIS AREA", "1. DO NOT APPLY HYDRAULIC", "POWER TO AIRPLANE", "2. INSTALL HYDRAULIC SYSTEM",
           "GROUND SAFETY LOCK ON POPPET", "&quot;A&quot; OF RLS VALVE IN DOOR 89"], FAINT, 0.50)
    if left:
        s.text(1.95, -0.16, 0.040, ["S/N BY.-.45.-.0035L"], INK, 0.9, font=FONT, squash=0.75)
        s.text(1.66, -0.285, 0.030, ["בכ"], INK, 0.85, anchor="middle", font=FONT)
        s.dot((1.66, -0.335), 0.021, RED, 0.9)
    for y in (0.62, 0.45, 0.28):
        s.stroke([(y + 0.05, 0.34), (y, 0.34)], 0.006, DARK, 0.4)
    s.dot((1.25, -0.36), 0.030, (0.50, 0.53, 0.55), 1, 0.4)
    s.ring(1.25, -0.36, 0.030, 0.030, 0.005, INK, 0.7)
    s.stroke([(1.25, -0.39), (1.22, -0.55)], 0.03, INK, 0.08)
    for y in (2.05, 0.95, -0.30, -1.55, -2.45):
        s.line([(y, 0.22), (y - 0.02, -0.1), (y - 0.01, -0.62)], 0.30, True)
        s.screws([(y - 0.022, 0.18), (y - 0.042, -0.1), (y - 0.032, -0.60)], 0.05, 0.004, a=0.28)
    s.line([(2.4, -0.52), (0.5, -0.60), (-3.0, -0.60)], 0.30, True)
    s.text(1.75, 0.42, 0.024, ["127"], INK, 0.7, font=FONT)
    s.panel(1.15, 0.47, 0.20, 0.09, 0.012, a=0.3)
    if not left:  # the tank's cooling air scoop (201 wears a plug in it)
        hole = [(2.62, 0.375), (2.48, 0.42), (2.30, 0.415), (2.22, 0.37), (2.30, 0.30), (2.50, 0.31)]
        s.fill(hole, (0.06, 0.06, 0.06), 1, True)
        s.fill(hole, (0.15,) * 3, 1, True, s.hgt)
        s.stroke(hole, 0.012, (0.55, 0.52, 0.45), 0.8, True, True)
    # The wing's root: the red position light and the bare strip behind it.
    s.fill(s.rrect(0.60, 0.262, 0.105, 0.036, 0.008), (0.62, 0.10, 0.12))
    s.fill(s.rrect(0.60, 0.262, 0.105, 0.036, 0.008), (0.95,) * 3, layer=s.gloss)


def top(s):
    """The upper side, (x, y), from the 2016 plan view."""
    grille = lambda x, y, w, h, n, along=True: _grille(s, x, y, w, h, n, along)
    for d in (-1, 1):
        # The intakes' ramps: the hinge, the lip's joint, the louvres and doors behind.
        s.line([(d * 0.74, 3.30), (d * 1.62, 3.30)], 0.85, width=0.012)
        s.line([(d * 0.72, 4.38), (d * 1.54, 4.38)], 0.55)
        s.screws([(d * 0.74, 4.33), (d * 1.52, 4.33)], 0.04)
        s.screws([(d * 0.76, 3.36), (d * 1.60, 3.36)], 0.04)
        s.line([(d * 0.74, 2.62), (d * 1.62, 2.62)], 0.42)
        s.line([(d * 0.76, 0.62), (d * 1.55, 0.62)], 0.42)
        for i in range(9):  # the ramp's bleed holes
            s.stroke([(d * 0.95 - 0.115, 3.22 - i * 0.024), (d * 0.95 + 0.115, 3.22 - i * 0.024)], 0.007, DARK, 0.55,
                     dash="0.012 0.008")
        grille(d * 1.15, 1.28, 0.50, 0.135, 26)
        s.panel(d * 1.15, 1.65, 0.54, 0.36, 0.012, a=0.35)
        unread(s, d * 1.15, 1.71, 0.026, (0.20, 0.24, 0.22))
        s.line([(d * 0.50, 0.20), (d * 0.50, -0.60), (d * 0.47, -2.10), (0, -2.12)], 0.75, width=0.010)  # speed brake
        s.screws([(d * 0.46, 0.15), (d * 0.46, -0.60), (d * 0.43, -2.06), (0, -2.08)], 0.05)
        unread(s, d * 0.36, -1.10, 0.030, (0.10, 0.13, 0.13, 0.10))
        s.panel(d * 0.42, 0.95, 0.24, 0.36, 0.01, a=0.35)
        for y in (-4.16, -4.25, -4.34):
            s.dot((d * 0.21, y), 0.020, DARK, 0.85, 0.2)
        for y in (-1.05, -2.62, -3.35, -4.45):
            s.line([(d * 0.52, y), (d * 1.95, y)], 0.40)
            s.screws([(d * 0.55, y + 0.022), (d * 1.90, y + 0.022)], 0.05)
        s.line([(d * 1.50, 0.6), (d * 1.50, -4.9)], 0.38)
        s.line([(d * 0.62, -2.15), (d * 0.72, -5.95)], 0.34)
        for i in range(14):  # the pairs of short marks along the fuselage's length
            for x in (0.60, 1.46):
                s.stroke([(d * x - 0.02, 2.2 - i * 0.52), (d * x + 0.02, 2.2 - i * 0.52)], 0.011, INK, 0.55)
        # The wing: the formation light strips at its leading edge, spars, ribs, the walkway's print.
        for x, y, w, h in ((2.33, 0.42, 0.30, 0.13), (4.62, -1.88, 0.18, 0.13)):
            c = [(d * (x + (a - b) * 0.7071), y - (a + b) * 0.7071) for a, b in
                 ((-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2))]
            s.fill(c, (0.45, 0.51, 0.56) if x < 3 else (0.62, 0.69, 0.74))
            s.fill(c, (0.70,) * 3, layer=s.gloss)
            s.line(c, 0.4, close=True)
        le = lambda x: 1.30 - (x - 1.55)
        for o, a in ((0.22, 0.45), (1.35, 0.30)):
            s.line([(d * 2.15, le(2.15) - o), (d * 5.85, le(5.85) - o * (0.9 if o > 1 else 1))], a)
        s.screws([(d * 2.15, le(2.15) - 0.245), (d * 5.85, le(5.85) - 0.245)], 0.045)
        s.line([(d * 2.05, -4.05), (d * 3.90, -4.05), (d * 5.95, -4.42)], 0.48)
        s.screws([(d * 2.05, -4.02), (d * 3.90, -4.02), (d * 5.95, -4.39)], 0.05)
        for x in (2.85, 3.90, 4.95, 5.70):
            s.line([(d * x, le(x) - 0.22), (d * x, -4.05 - max(0, x - 3.9) * 0.18)], 0.30)
        for x, y in ((2.9, -2.72), (3.15, -3.14), (3.2, -1.20), (4.0, -4.24), (2.55, -4.24), (4.6, -2.05), (4.65, -4.35),
                     (5.15, -4.70), (5.85, -4.70), (5.35, -5.05), (6.30, -3.60), (6.05, -3.05), (2.2, -3.55), (3.25, -4.82)):
            unread(s, d * x, y, 0.026, (0.13, 0.17, 0.13))
        s.panel(d * 3.9, -3.70, 0.52, 0.42, 0.02, a=0.28)
        s.panel(d * 4.55, -3.75, 0.30, 0.34, 0.02, a=0.28)
        s.stroke([(d * 5.05, -4.45), (d * 5.25, -4.36)], 0.022, DARK, 0.8)
        # The stabilators.
        for x, y in ((3.70, -8.38), (3.80, -9.05), (3.05, -9.30), (3.45, -7.1), (2.45, -8.93)):
            unread(s, d * x, y, 0.028, (0.13, 0.17, 0.13))
        s.line([(d * 3.55, -7.65), (d * 3.55, -9.2)], 0.3)
    s.line([(-2.05, -6.72), (-2.58, -7.08), (-2.63, -7.90), (-2.10, -7.72)], 0.8, width=0.012)  # the left one's walkway
    for y in (-6.95, -7.35, -7.65):
        unread(s, -2.33, y, 0.026, (0.16, 0.20))
    grille(0.0, 2.27, 0.56, 0.22, 9, False)
    for x, y, r in ((0.0, 1.92, 0.125), (0.0, -3.32, 0.19)):  # the round aerials
        s.dot((x, y), r, DISC, 1, 0.62)
        s.ring(x, y, r, r, 0.008, INK, 0.75)
        s.ring(x, y, r * 0.8, r * 0.8, 0.003, INK, 0.35)
    s.dot((-0.28, 2.63), 0.022, DARK, 0.85, 0.2)
    unread(s, 0.05, 0.66, 0.030, (0.12, 0.20, 0.20, 0.12))
    unread(s, 0.0, -1.95, 0.030, (0.14, 0.18, 0.14))
    s.dot((1.22, -0.88), 0.038, DARK, 1, 0.1)
    s.text(1.60, -2.24, 0.085, ["2"], INK, 0.85, anchor="middle", font=FONT)
    s.panel(-1.10, -3.75, 0.40, 0.30, 0.02, a=0.3)
    s.panel(1.10, -3.75, 0.40, 0.30, 0.02, a=0.3)
    grille(1.85, 1.70, 0.15, 0.17, 8)
    grille(1.87, 0.47, 0.30, 0.34, 14)
    # The refuelling door's black guide marks on the left conformal tank: an H, then a box round at its aft end.
    f, m, b = 1.73, 1.38, 0.57
    x0, x1 = -2.00, -1.58
    for y in (f, m):
        s.stroke([(x0, y), (x1, y)], 0.026, DARK, 0.95)
    s.stroke([(-1.80, f), (-1.80, m)], 0.024, DARK, 0.95)
    s.stroke([(x0, m), (x0, b + 0.10), (x0 + 0.04, b + 0.02), (x0 + 0.13, b), (x1 - 0.13, b), (x1 - 0.04, b + 0.04),
              (x1, b + 0.22), (x1, m)], 0.026, DARK, 0.95)


def _grille(s, x, y, w, h, n, along):
    c = [(x - w / 2, y - h / 2), (x + w / 2, y - h / 2), (x + w / 2, y + h / 2), (x - w / 2, y + h / 2)]
    s.fill(c, (0.09, 0.09, 0.095))
    s.fill(c, (0.32,) * 3, layer=s.hgt)
    s.stroke(c, 0.008, (0.45, 0.42, 0.36), 0.8, close=True)
    for i in range(1, n):
        t = i / n - 0.5
        p = [(x + w * t, y - h / 2), (x + w * t, y + h / 2)] if along else [(x - w / 2, y + h * t), (x + w / 2, y + h * t)]
        s.stroke(p, 0.006, (0.26, 0.25, 0.24), 0.9)
        s.stroke(p, 0.006, (0.6,) * 3, layer=s.hgt)


FIN_LE, FIN_TE = (-4.672, -0.792), (-7.882, -0.042)  # raam_paint.rs FIT


def on_fin(c, z):
    le, te = FIN_LE[0] + FIN_LE[1] * z, FIN_TE[0] + FIN_TE[1] * z
    return le - c * (le - te), z


def fin(s):
    """The joints of a fin's face, both faces: the rudder and its three hinges (201)."""
    s.line([on_fin(0.735, 1.92), on_fin(0.75, 0.55)], 0.75, width=0.008)
    s.line([on_fin(0.735, 1.92), on_fin(1.0, 1.92)], 0.6, width=0.007)
    s.stroke([on_fin(0.735, 1.935), on_fin(1.0, 1.935)], 0.010, (0.80, 0.79, 0.74), 0.7)
    s.screws([on_fin(0.715, 1.90), on_fin(0.73, 0.55)], 0.04, 0.0045)
    for z in (1.83, 1.30, 0.78):
        y = on_fin(0.74, z)[0]
        for r, a in ((0.11, 0.05), (0.075, 0.07), (0.045, 0.10)):
            s.fill(s.rrect(y - 0.02, z - 0.04, r * 1.4, r * 2.4, r * 0.6), (0.20, 0.17, 0.13), a)
        s.fill(s.rrect(y, z, 0.022, 0.085, 0.006), DARK, 0.9)
        unread(s, y + 0.13, z + 0.05, 0.012, (0.07, 0.07))
    p = [on_fin(0.715, 0.80), on_fin(0.80, 0.80), on_fin(0.79, 0.66), on_fin(0.755, 0.55)]
    s.stroke(p, 0.012, INK, 0.7)
    s.line([on_fin(0.06, 0.60), on_fin(0.09, 3.1)], 0.45)
    s.screws([on_fin(0.075, 0.60), on_fin(0.115, 3.1)], 0.045, 0.004)
    s.line([on_fin(0.40, 2.10), on_fin(0.46, 3.15)], 0.28)
    s.line([on_fin(0.0, 3.12), on_fin(1.0, 3.12)], 0.45)
    s.screws([on_fin(0.02, 3.09), on_fin(0.98, 3.09)], 0.035, 0.004)
    s.line([on_fin(0.09, 1.25), on_fin(0.74, 1.25)], 0.22)


FIN_IN = [
    (TAN, [(-4.0, 0.0), (-6.0, 3.6), (-9.0, 3.6), (-9.0, 0.0)]),
    (GREEN, [on_fin(-0.30, 2.30), on_fin(0.05, 2.42), on_fin(0.16, 2.50), on_fin(0.38, 2.69), on_fin(0.66, 2.75),
             on_fin(1.0, 2.72), on_fin(1.4, 2.72), on_fin(1.4, 3.7), on_fin(-0.4, 3.7)]),
    (SAND, [on_fin(1.4, 2.04), on_fin(1.0, 2.04), on_fin(0.80, 2.06), on_fin(0.64, 1.91), on_fin(0.47, 1.77),
            on_fin(0.42, 1.58), on_fin(0.45, 1.29), on_fin(0.44, 1.04), on_fin(0.38, 0.83), on_fin(0.37, 0.62),
            on_fin(0.38, 0.45), on_fin(0.40, 0.1), on_fin(1.4, 0.1)]),
]


# What the plan view's trace has wrong: the stabilators, and the left conformal tank (its sand in shade reads as tan).
TOP_FIELD = [
    (SAND, [(-2.3, 3.2), (-1.53, 3.2), (-1.53, 0.45), (-2.3, 0.45)]),
    (SAND, [(-1.75, -5.7), (-1.75, -9.6), (-5.0, -9.6), (-5.0, -5.7)]),
    (TAN, [(-1.6, -5.6), (-2.62, -6.3), (-2.66, -7.0), (-2.80, -7.5), (-2.78, -8.0), (-3.0, -8.4), (-3.2, -8.8),
           (-3.34, -9.4), (-1.6, -9.6)]),
    (GREEN, [(-4.6, -8.3), (-4.35, -8.5), (-4.05, -8.72), (-3.85, -9.0), (-3.66, -9.4), (-4.4, -9.6), (-5.0, -9.0)]),
    (SAND, [(1.75, -5.7), (1.75, -9.6), (5.0, -9.6), (5.0, -5.7)]),
    (TAN, [(2.66, -6.3), (2.86, -7.0), (3.15, -7.3), (3.34, -7.7), (3.40, -8.2), (3.50, -8.6), (3.66, -9.1), (3.9, -9.6),
           (5.2, -9.5), (5.0, -7.0), (3.0, -5.7)]),
    (GREEN, [(1.5, -8.2), (2.05, -8.28), (2.12, -8.5), (2.06, -8.9), (2.0, -9.4), (1.5, -9.4)]),
]


def sheets():
    """name -> (sheet, its camouflage)."""
    out = {}
    side = lambda flip: Sheet(320, -6.5, 8.3, -0.9, 1.25, flip)
    for name, flip, draw, field in (("left", True, left_side, LEFT), ("right", False, right_side, RIGHT),
                                    ("cowl_left", True, lambda s: cowl(s, True), COWL_LEFT),
                                    ("cowl_right", False, lambda s: cowl(s, False), COWL_RIGHT)):
        s = side(flip)
        draw(s)
        out[name] = s, field
    s = Sheet(200, -6.8, 6.8, -9.6, 10.3)
    top(s)
    out["top"] = s, TOP_FIELD
    s = Sheet(200, -8.4, -4.3, 0.3, 3.45, True)
    fin(s)
    out["fin"] = s, FIN_IN
    return out


def write(path, a):
    h, w, k = a.shape
    subprocess.run(["magick", "-size", f"{w}x{h}", "-depth", "8", {1: "gray:-", 3: "rgb:-", 4: "rgba:-"}[k], "-strip",
                    path], input=a.tobytes(), check=True)


def write_all(drawn, out):
    """The files of every sheet in `drawn` (name -> (sheet, its labels' outlines)) into the folder `out`."""
    b8 = lambda a: (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    for name, (s, field) in drawn.items():
        path = os.path.join(out, f"sheet_{name}")
        write(path + ".png", b8(s.raster(s.col, None)))
        relief = [s.raster(i, "#808080", b)[..., 0] for i, b in ((s.hgt, 0.0), (s.gloss, 0.004))]
        write(path + "_relief.png", b8(np.dstack([*relief, np.zeros_like(relief[0])])))
        f = Sheet(FIELD_PX, s.u0, s.u1, s.v0, s.v1, s.flip)
        for c, pts in field:
            f.fill(pts, c, 1, len(pts) > 4)
        m = f.raster(f.col, "#000000")[..., :3]
        write(path + "_field.png", np.where(m.max(-1) > 0.4, m.argmax(-1) + 1, 0).astype(np.uint8)[..., None])


if __name__ == "__main__":
    write_all(sheets(), OUT)
