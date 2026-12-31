# The F-35I Adir's flat drawings (docs/f35i.md §5.1): what photographs of real F-35Is show on the coating, in metres on
# the airframe's frame (x right, y forward, z up): the sealant and tape bands along the joints, the doors' and hatches'
# outlines, screws, latches, vents and the small print. Places and wording are read off photographs laid flat on our
# model (905, 926, 901, 930, 932; shared/extra/planes/f35i/CREDITS.md). Only words a photograph shows are written.
# surface.py lays the sheets on the skin.
#   python3 tools/f35i/skin_sheets.py <dir>   # the drawings alone, as PNGs (needs numpy, rsvg-convert, magick)
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "f16"))
from sufa_paint import Sheet  # noqa: E402

FONT = "Heebo"
PRINT = (0.54, 0.57, 0.60)  # rig.py's MARK_GREY: the small print is the numbers' pale grey
STEP = 8.23 / 255  # one step of the game's compressed textures: a grey between two steps comes out pink or green
COAT = (82 / 255, 85 / 255, 90 / 255)  # the coating's neutral-cool grey (docs/f35i.md §5.1), on such a step


def shade(n):
    """The coating's grey `n` steps lighter (or, below 0, darker)."""
    return tuple(c + n * STEP for c in COAT)


TAPE = shade(1)  # the sealant and tape: a little lighter than the coating
CUT = (0.10, 0.105, 0.115)  # a joint
VENT = (0.055, 0.06, 0.065)
WHITE = (0.70, 0.73, 0.75)
STRIP = (0.44, 0.49, 0.42)  # the formation lights, off
AMBER = (0.20, 0.13, 0.08)  # the sensor windows' coated glass


def tape(s, pts, width=0.07, close=False):
    """A band of tape or sealant: a little lighter than the coating, and duller, so sun on the coating leaves it dark."""
    s.stroke(pts, width, TAPE, 1, close=close)
    s.stroke(pts, width, (0.24,) * 3, 1, close=close, layer=s.gloss)
    s.stroke(pts, width, (0.56,) * 3, 1, close=close, layer=s.hgt)


def joint(s, pts, close=True, a=0.8, width=0.006, band=0.05):
    """A door's outline: its thin dark gap, and the slightly lighter sealant round it."""
    if band:
        tape(s, pts, band, close)
    s.stroke(pts, width, CUT, a, close=close)
    s.stroke(pts, width * 1.6, (0.18,) * 3, 1, close=close, layer=s.hgt)


def screws(s, pts, step=0.05, r=0.0045, close=False, a=0.45):
    s.screws(pts, step, r, close, a)


def zigzag(a, b, tooth=0.17, deep=0.06):
    """The saw-tooth edge from a to b."""
    (x0, y0), (x1, y1) = a, b
    d = ((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5
    n = max(2, round(d / tooth)) * 2
    nx, ny = -(y1 - y0) / d, (x1 - x0) / d
    return [(x0 + (x1 - x0) * i / n + nx * deep * (i % 2), y0 + (y1 - y0) * i / n + ny * deep * (i % 2))
            for i in range(n + 1)]


def text(s, u, v, h, lines, a=0.95, turn=0.0, lead=1.6, anchor="middle", colour=PRINT):
    s.text(u, v, h, lines, colour, a, turn, "bold", anchor, lead, 0.92, FONT)


def danger(s, u, v, w, lines):
    """The pale DANGER triangle, point down, its words the coating's own grey; (u, v) its top edge's middle."""
    h, d = w * 0.80, -1 if s.flip else 1
    s.fill([(u - w / 2, v), (u + w / 2, v), (u, v - h)], PRINT, 0.95)
    text(s, u, v - h * 0.24, h * 0.125, lines, colour=(0.27, 0.28, 0.30), lead=1.4)
    text(s, u, v + h * 0.07, h * 0.135, ["DANGER"])
    for k in (-1, 1):
        text(s, u + k * d * w * 0.41, v - h * 0.55, h * 0.13, ["DANGER"], turn=-60 * k)


def latch(s, u, v, turn=1):
    """A quarter-turn latch's mark: a small pale half disc round its dark screw."""
    s.fill([(u - 0.022, v), (u - 0.016, v + turn * 0.016), (u, v + turn * 0.023), (u + 0.016, v + turn * 0.016),
            (u + 0.022, v)], WHITE, 0.95)
    s.dot((u, v), 0.008, CUT, 0.9, 0.3)


def nose(s, left):
    # The radome's edge, stepped below the chine, and the band behind it.
    edge = [(7.44, 0.95), (7.50, 0.52), (7.54, 0.24), (7.62, 0.20), (7.58, 0.12), (7.68, 0.06), (7.64, -0.02), (7.74, -0.08),
            (7.76, -0.4)]
    s.stroke(edge, 0.005, CUT, 0.7)
    s.stroke(edge, 0.008, (0.25,) * 3, layer=s.hgt)
    tape(s, [(7.37, 0.95), (7.43, 0.50), (7.47, 0.26)], 0.08)
    # The avionics door with its saw-toothed front, the sensor windows, the probe's heated plate.
    door = [(7.42, 0.235), (6.80, 0.275), (6.70, 0.165), (6.79, 0.075), (6.72, -0.045), (6.98, -0.215), (7.30, -0.08),
            (7.43, 0.09), (7.40, 0.125), (7.425, 0.15), (7.40, 0.185)]
    joint(s, door)
    screws(s, [(7.38, 0.21), (6.82, 0.245), (6.735, 0.16), (6.825, 0.07), (6.755, -0.04), (6.97, -0.18)], 0.045)
    plate = [(7.31, -0.075), (7.08, -0.055), (6.98, -0.205), (7.21, -0.175)]
    joint(s, plate, band=0)
    text(s, 7.13, -0.155, 0.016, ["CAUTION-HOT"], turn=4 if left else -4)
    win = [(6.95, 0.105), (6.905, 0.065), (6.925, 0.005), (6.975, 0.01), (6.995, 0.07)]
    s.fill(win, AMBER, 1)
    s.fill(win, (0.85,) * 3, layer=s.gloss)
    win = [(7.62, -0.10), (7.55, -0.035), (7.43, -0.04), (7.35, -0.13)]
    s.fill(win, AMBER, 1)
    s.fill(win, (0.85,) * 3, layer=s.gloss)
    joint(s, win, band=0.03)
    for k in (-0.012, 0.012):
        s.ring(6.645 + k, 0.30, 0.009, 0.013, 0.004, PRINT, 0.9)
    # The canopy: its frame's joint, the warning along it.
    joint(s, [(6.86, 0.70), (6.80, 0.645), (5.79, 0.585), (5.00, 0.72), (4.33, 0.90), (4.17, 1.04), (4.02, 1.22)], False,
          0.85, 0.008, 0)
    text(s, 6.27, 0.685, 0.022, ["WARNING - DO NOT CUT CANOPY", "WITHIN 3 INCHES OF CANOPY FRAME"], turn=4 if left else -4)
    danger(s, 4.99, 0.565 if left else 0.60, 0.20, ["EJECTION", "SEAT"])
    danger(s, 4.66, -0.17, 0.22, ["JET", "INTAKE"])
    if left:
        s.stroke([(5.17, 0.685), (5.23, 0.36)], 0.024, WHITE, 0.95)
        arrow = [(5.12, 0.27), (4.975, 0.365), (4.975, 0.325), (4.63, 0.348), (4.63, 0.258), (4.975, 0.235), (4.975, 0.185)]
        s.stroke(arrow, 0.007, PRINT, 0.95, close=True)
        text(s, 4.80, 0.268, 0.050, ["RESCUE"], turn=-4)
        text(s, 4.775, 0.185, 0.021, ["TURN FWD MASTER LATCH", "AND AFT MASTER LATCH", "TO OPEN DOOR"], turn=-4)
        # The boarding ladder's door.
        ladder = [(5.40, 0.31), (5.20, 0.32), (5.05, 0.135), (5.155, -0.02), (5.03, -0.19), (5.17, -0.385), (5.44, -0.36),
                  (5.655, -0.17), (5.52, -0.045), (5.625, 0.11)]
        joint(s, ladder, band=0.07, width=0.007)
        screws(s, [(5.40, 0.345), (5.18, 0.355), (5.01, 0.135), (5.11, -0.02), (4.99, -0.19), (5.15, -0.42)], 0.05)
        for u, v in ((5.41, 0.215), (5.20, 0.14), (5.44, -0.055), (5.27, -0.27), (5.47, -0.285)):
            latch(s, u, v)
        text(s, 5.46, -0.215, 0.012, ["FWD MASTER", "LATCH (9/32 HEX)"], 0.8)
        text(s, 5.25, -0.195, 0.012, ["AFT MASTER", "LATCH (9/32 HEX)"], 0.8)
    else:
        s.stroke([(5.51, 0.375), (5.13, 0.36), (5.13, 0.275), (5.51, 0.29)], 0.006, PRINT, 0.95, close=True)
        text(s, 5.32, 0.302, 0.05, ["RESCUE"], turn=2)
        text(s, 5.32, 0.245, 0.025, ["EMERGENCY CANOPY", "RELEASE ON OTHER SIDE"], turn=2)


def side(left):
    s = Sheet(320, -7.2, 9.0, -1.3, 2.8, left)
    nose(s, left)
    # Behind the intake: the formation lights, the latched service door, the hatches along the weapon bay.
    for y in (4.05, 3.55):  # airframe.json exterior_lights "formation": the lit strips lie on these
        c = s.rrect(y, 0.10, 0.4, 0.07, 0.004)
        s.fill(c, STRIP, 0.95)
        s.line(c, 0.5, close=True)
    if left:
        hexa = [(2.99, 0.01), (2.93, 0.085), (2.80, 0.085), (2.74, 0.01), (2.80, -0.065), (2.93, -0.065)]
        joint(s, hexa, band=0.04)
        joint(s, [(2.72, 0.02), (2.42, 0.22), (1.0, 0.23), (0.62, 0.10)], False, band=0.045)
        joint(s, [(0.62, 0.10), (0.62, -0.20), (1.0, -0.31), (2.40, -0.31)], False, band=0.045)
    else:
        joint(s, [(0.97, 0.23), (2.27, 0.23), (2.42, -0.01), (2.22, -0.21), (0.52, -0.25), (0.40, -0.10)], band=0.045)
    door = [(3.27, -0.21), (3.13, -0.045), (2.58, -0.045), (2.44, -0.21), (2.55, -0.385), (3.12, -0.385)]
    joint(s, door, band=0.06, width=0.007)
    s.fill(door, shade(-1))
    for u in (2.62, 2.72, 2.92, 3.02):
        latch(s, u, -0.095, -1)
    for u in (2.60, 2.70, 2.82, 2.94, 3.04):
        latch(s, u, -0.345)
    for u in (3.17, 2.53):
        latch(s, u, -0.16, -1)
        latch(s, u, -0.27, 1)
    joint(s, [(1.68, -0.52), (1.60, -0.43), (0.42, -0.43), (0.33, -0.52), (0.42, -0.62), (1.58, -0.62)], band=0.045)
    joint(s, [(3.35, -0.43), (2.45, -0.46), (2.32, -0.56), (2.42, -0.70)], False, band=0.03)
    screws(s, [(2.38, 0.19), (1.02, 0.195)], 0.06, a=0.3)
    # Aft: the joint under the wing root, the two DANGER triangles, the hook's fairing.
    joint(s, [(-0.35, -0.42), (-1.9, -0.30), (-3.6, -0.18), (-5.0, -0.16)], False, 0.45, 0.005, 0.03)
    joint(s, [(-3.2, 0.10), (-3.6, -0.02), (-5.0, 0.02)], False, 0.45, 0.005, 0.03)
    danger(s, -3.58, 0.02, 0.18, ["JET", "EXHAUST"])
    danger(s, -1.75, -0.44, 0.18, ["ARRESTING", "HOOK"])
    text(s, -2.65, -0.79, 0.045, ["DANGER", "ARRESTING HOOK"])
    s.dot((-4.62, 0.12), 0.03, PRINT, 0.8)
    # The engine's grime where the skin ends.
    for i in (1, 2):
        s.fill([(-4.3 - 0.4 * i, 0.5), (-5.6, 0.5), (-5.6, -1.0), (-4.3 - 0.4 * i, -1.0)], shade(-i), 1, True)
    return s


def both(f):
    """Draws f(d) on the right (+1) and the left (-1)."""
    for d in (1, -1):
        f(lambda pts, d=d: [(d * x, y) for x, y in pts])


def wing(s, m, under):
    """A wing's and stabilator's joints and edge bands; the flaperon's joint lies on the model's own cut."""
    joint(s, m([(2.40, 0.47), (5.45, -1.50)]), False, 0.9, 0.016, 0.06)
    joint(s, m([(2.40, 0.47), (2.40, 0.80)]), False, 0.7, 0.008, 0)
    joint(s, m([(2.2, -2.73), (4.38, -2.73), (4.38, -3.06)]), False, 0.9, 0.016, 0.05)
    tape(s, m([(2.25, 0.89), (5.42, -1.21), (5.42, -2.71)]), 0.09)
    tape(s, m([(4.38, -2.98), (5.40, -2.72)]), 0.08)
    tape(s, m([(2.15, -3.49), (4.34, -2.96)]), 0.08)
    tape(s, m([(4.92, -1.72), (5.18, -1.92), (5.18, -2.62)]), 0.07)
    tape(s, m([(1.95, -4.10), (3.63, -5.33), (3.63, -6.20), (1.10, -6.80)]), 0.10)
    joint(s, m([(1.02, -5.38), (1.72, -5.50)]), False, 0.5, 0.006, 0.03)
    for x, y in ((2.7, -4.95), (3.4, -5.7), (2.0, -6.25), (1.35, -6.2), (3.5, -0.42), (4.4, -1.02)):  # hoisting marks
        s.stroke(m([(x - 0.05, y + 0.02), (x + 0.05, y - 0.02)]), 0.016, PRINT, 0.55)


def top():
    s = Sheet(250, -5.6, 5.6, -7.2, 9.0)
    both(lambda m: wing(s, m, False))

    def half(m):
        # The upper weapon bay's and the engine's hatches under stepped tape (901, 905 from above).
        for x in (-1.52, -0.70, -0.27):
            tape(s, m([(x, -0.42), (x, -2.52)]))
        for y in (-0.95, -1.52, -2.06):
            tape(s, m([(-1.52, y - 0.05), (-0.70, y), (-0.27, y)]), 0.065)
        for y, w in ((-0.36, 0.13), (-2.58, 0.10)):
            tape(s, m(zigzag((-1.55, y), (-0.27, y), 0.21, 0.09)), w)
        tape(s, m(zigzag((-1.33, 2.40), (-0.90, 2.40))), 0.07)
        tape(s, m([(-0.92, 2.46), (-0.92, 1.76)]), 0.07)
        tape(s, m(zigzag((-1.33, 1.88), (-0.90, 1.88))), 0.07)
        tape(s, m([(-1.26, 1.62), (-1.26, 1.26)]), 0.07)
        for y in (1.55, 0.92, 0.28):
            tape(s, m(zigzag((-1.26, y), (-0.64, y))), 0.08)
        tape(s, m([(-0.64, 1.84), (-0.64, 0.24)]), 0.08)
        tape(s, m([(-1.05, 0.92), (-1.05, 0.28)]), 0.06)
        # The bay behind the canopy.
        tape(s, m([(0.0, 3.86), (0.33, 3.86), (0.21, 3.27), (0.0, 3.27)]), 0.07)
        # The refuelling receptacle's marks and door, the arrowhead behind them.
        s.fill(m([(0.40, 2.46), (0.27, 2.44), (0.125, 1.64), (0.17, 1.64)]), WHITE, 0.9)
        s.fill(m([(0.27, 2.44), (0.16, 2.44), (0.085, 1.64), (0.125, 1.64)]), VENT, 0.9)
        s.fill(m([(0.165, 2.44), (0.0, 2.44), (0.0, 1.64), (0.09, 1.64)]), WHITE, 0.9)
        joint(s, m([(0.0, 1.62), (0.22, 1.62), (0.29, 1.52), (0.29, 0.93), (0.0, 0.70)]), False, band=0.07)
        s.fill(m([(0.0, 0.62), (0.20, 0.76), (0.35, 0.38), (0.0, 0.38)]), WHITE, 0.9)
        joint(s, m([(0.0, -0.42), (0.17, -0.42), (0.23, -0.52), (0.23, -1.12), (0.12, -1.28), (0.0, -1.28)]), False,
              band=0.05)
        # The air scoops' fairings on the shoulders, the bleed vents' small hoods by the fins.
        joint(s, m([(1.62, 3.6), (1.36, 3.45), (1.34, 0.85), (1.48, 0.45)]), False, 0.4, 0.005, 0.04)
        s.fill(m(s.rrect(1.55, -1.86, 0.09, 0.34, 0.03)), VENT, 0.75, True)
        tape(s, m(zigzag((0.05, -4.02), (0.62, -4.02), 0.16, 0.05)), 0.05)
        screws(s, m([(1.30, 3.4), (1.28, 0.9)]), 0.07, a=0.3)
        screws(s, m([(0.70, -2.72), (0.70, -3.9)]), 0.08, a=0.3)

    both(half)
    for y in (2.29, 2.0, 1.74):
        s.stroke([(-0.075, y), (0.075, y)], 0.04, VENT, 0.95)
    # The heat exchangers' outlets: one on the left, two saw-toothed ones on the right (901, 905).
    s.fill([(-1.64, 1.86), (-1.40, 1.86), (-1.40, 1.36), (-1.64, 1.36)], VENT, 0.92)
    for y0, y1 in ((2.42, 2.18), (1.98, 1.42)):
        s.fill([(1.40, y0), (1.48, y0 - 0.04), (1.56, y0), (1.64, y0 - 0.04), (1.64, y1 - 0.04), (1.56, y1), (1.48, y1 - 0.04),
                (1.40, y1)], VENT, 0.92)
    text(s, 0, -1.16, 0.055, ["NO STEP"])
    text(s, -1.48, 1.22, 0.045, ["NO STEP"])
    text(s, 1.48, 1.24, 0.045, ["NO STEP"])
    return s


def bottom():
    s = Sheet(250, -5.6, 5.6, -7.2, 9.0)
    both(lambda m: wing(s, m, True))

    def half(m):
        # The fastener blisters under the wing, sanded lighter (930's wingman from below).
        for x, y, a, b in ((3.16, -0.86, 0.44, 0.14), (2.90, -0.38, 0.13, 0.06), (4.43, -1.86, 0.21, 0.11),
                           (4.15, -1.27, 0.16, 0.05), (4.66, -1.27, 0.12, 0.05), (5.10, -1.88, 0.19, 0.08)):
            lens = m([(x, y + a), (x + b, y + a * 0.25), (x + b * 0.8, y - a * 0.4), (x, y - a), (x - b * 0.8, y - a * 0.4),
                      (x - b, y + a * 0.25)])
            s.fill(lens, shade(2), 1, True)
            s.fill(lens, (0.62,) * 3, 1, True, s.hgt)
            s.fill(lens, (0.35,) * 3, 1, True, s.gloss)
        # The weapon bay's doors, on the model's own cuts, their ends saw-toothed; the main gear's door.
        for x0, x1 in ((0.35, 0.85), (0.85, 1.35)):
            for y in (3.9, -0.4):
                joint(s, m(zigzag((x0, y), (x1, y), 0.17, 0.05)), False, 0.85, 0.008, 0.09)
        for x in (0.35, 0.85, 1.35):
            joint(s, m([(x, 3.9), (x, -0.4)]), False, 0.85, 0.008, 0.07)
        joint(s, m(zigzag((1.75, -0.42), (2.35, -0.42), 0.2, 0.06) + zigzag((2.35, -2.1), (1.75, -2.1), 0.2, 0.06)), True,
              0.8, 0.007, 0.08)
        joint(s, m([(0.35, -0.62), (0.62, -0.9), (1.45, -0.9)]), False, 0.6, 0.006, 0.05)
        joint(s, m([(0.45, -1.7), (1.3, -1.85), (1.3, -2.9), (0.6, -3.1)]), False, 0.5, 0.006, 0.05)
        joint(s, m([(0.62, 3.75), (0.62, 4.1), (0.95, 4.2)]), False, 0.6, 0.006, 0.05)
        s.dot(m([(1.55, -4.62)])[0], 0.035, PRINT, 0.7)

    both(half)
    hexa = [(0.0, 3.78), (0.17, 3.68), (0.17, 3.42), (0.0, 3.32), (-0.17, 3.42), (-0.17, 3.68)]
    joint(s, hexa, band=0.06)
    s.dot((0, 3.55), 0.05, shade(2), 1)
    s.fill(s.rrect(0.0, 1.13, 0.13, 0.17, 0.03), VENT, 0.9)
    for x in (-0.28, 0.28):
        s.fill(s.rrect(x, -1.08, 0.09, 0.36, 0.04), VENT, 0.85, True)
        # What drains there runs aft.
        s.fill([(x - 0.03, -1.2), (x + 0.03, -1.2), (x + 0.05, -2.9), (x - 0.05, -2.9)], shade(-1), 1, True)
    for i in (1, 2):
        s.fill([(-1.2, -4.3 - 0.4 * i), (1.2, -4.3 - 0.4 * i), (1.2, -5.6), (-1.2, -5.6)], shade(-i), 1, True)
    return s


FIN_LE = lambda z: -2.84 - (z - 0.52) * 0.90  # y of the leading edge at height z
FIN_TE = lambda z: -5.07 - (z - 0.58) * 0.527


def on_fin(c, z):
    return FIN_LE(z) + c * (FIN_TE(z) - FIN_LE(z)), z


def fin():
    """A fin, both faces: one surface in the model."""
    s = Sheet(320, -6.4, -2.6, 0.3, 2.8, True)
    tape(s, [on_fin(0.07, 0.62), on_fin(0.11, 2.56)], 0.20)  # the leading edge's own coating
    tape(s, [on_fin(0.17, 0.62), on_fin(0.27, 2.30), on_fin(0.60, 2.36)], 0.10)
    tape(s, [on_fin(0.665, 0.60), on_fin(0.56, 2.56)], 0.17)  # over the rudder's hinge
    s.stroke([on_fin(0.665, 0.60), on_fin(0.56, 2.56)], 0.025, shade(-1))
    tape(s, [on_fin(0.0, 0.57), on_fin(1.0, 0.62)], 0.09)
    tape(s, [on_fin(0.98, 0.62), on_fin(0.97, 2.58), on_fin(0.02, 2.58)], 0.05)
    screws(s, [on_fin(0.04, 0.70), on_fin(0.96, 0.75)], 0.05, a=0.35)
    return s


def sheets():
    return {"left": side(True), "right": side(False), "top": top(), "bottom": bottom(), "fin": fin()}


if __name__ == "__main__":
    for name, s in sheets().items():
        a = s.raster(s.col, "#575b61")[..., :3]
        subprocess.run(["magick", "-size", f"{s.w}x{s.h}", "-depth", "8", "rgb:-", os.path.join(sys.argv[1], name + ".png")],
                       input=(a * 255 + 0.5).astype("uint8").tobytes(), check=True)
