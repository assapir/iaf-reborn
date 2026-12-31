# The F-16D Barak layer over the F-16 base (base.py; f16d.glb, docs/aircraft-models.md §1): the Block 40's GE F110
# nozzle, the F-16D's three spine vents and the paint of F-16D 034 of 109 Squadron: its camouflage and small details
# (sufa_paint.py with this file's pattern); the game draws each jet's squadron art and number.
import os

import bpy
import kit
from mathutils import Matrix

import base
import sufa_paint
from base import fg, inside, spine_top
from sufa_paint import belly_side, nose_side, triangle, unread

# The vents on each side of the dorsal spine ahead of the fin (centre y, width; below the spine's top; height; m).
SPINE_VENTS = ([(-2.80, 0.12), (-3.03, 0.12), (-3.26, 0.12)], 0.18, 0.14)


def nozzle():
    # F-16.xml's GE_nozzle: its file's own offset taken out (translate -7.74, -1.4827, 1.25336), scaled 0.82 across,
    # then placed 4.61285 m aft, onto the fuselage's nozzle ring.
    noz_m = Matrix.Translation((0, -4.61285, 0)) @ Matrix.Diagonal((0.82, 1.0, 0.82, 1.0)) @ \
        Matrix.Translation(fg((-7.74, -1.4827, 1.25336)))
    noz = kit.import_ac(os.path.join(base.M, "nozzle-GE.ac"), matrix=noz_m, prefix="noz_")
    bpy.data.objects.remove(noz.pop("InNozzleROpen"))
    return noz


def fg_parts(body):
    pass


def own_parts(body):
    pass


# The paint (sufa_paint.py; docs/aircraft-models.md §1.7): the factory pattern, traced as smooth curves from
# photographs laid flat on our model. Left: F-16D 034, checked on 656; right: 027, checked on 678
# (SOURCES.md). The wings and stabilators wear the Sufa's pattern (sufa_paint.TOP): 678's right wing shows the same.
# Colours: FS 30219, 33531 and 34424 faded, a little lighter than the Sufa's. Hue and saturation measured beside each
# jet's own grey on photographs in full sun (656, 027, 684), and set stronger here by what the sky's shine takes away in
# the game.
FIELD = {"t": (0.690, 0.475, 0.265), "s": (0.875, 0.755, 0.555), "g": (0.745, 0.780, 0.605)}
LEFT = [
    ("t", [(5.4, 0.75), (4.97, 0.27), (4.72, 0.24), (4.30, 0.27), (4.08, 0.07), (3.98, -0.10), (3.90, -0.3),
           (2.5, -0.3), (2.42, -0.07), (2.38, 0.10), (2.24, 0.23), (1.90, 0.30), (1.55, 0.27), (1.33, 0.18),
           (1.13, 0.19), (0.93, 0.23), (0.65, 0.30), (0.38, 0.37), (-0.15, 0.46), (-0.40, 0.54), (-0.52, 0.66), (-0.56, 0.90),
           (-0.52, 1.4), (1.2, 1.6), (4.6, 1.5)]),  # the nose's top, the cockpit's side, the spine behind it
    ("g", [(2.5, -0.3), (2.42, -0.07), (2.38, 0.10), (2.24, 0.23), (1.90, 0.30), (1.55, 0.27), (1.33, 0.18),
           (1.13, 0.19), (0.93, 0.23), (0.65, 0.30), (0.38, 0.37), (-0.15, 0.46), (-0.40, 0.54), (-0.52, 0.66),
           (-0.56, 0.90), (-0.52, 1.4), (-1.55, 1.4), (-1.60, 0.88), (-1.50, 0.72), (-1.20, 0.61), (-0.90, 0.53),
           (-0.60, 0.43), (-0.25, 0.27), (0.02, 0.10), (0.05, -0.3)]),  # below the tan, back and up onto the spine
    ("t", [(-0.02, -0.3), (-0.08, -0.02), (-0.23, 0.17), (-0.53, 0.30), (-1.17, 0.38), (-1.70, 0.40), (-2.50, 0.45),
           (-2.97, 0.53), (-3.23, 0.61), (-3.30, 0.75), (-3.25, 1.4), (-4.5, 1.4), (-4.55, 0.87), (-4.50, 0.67),
           (-4.70, 0.55), (-5.10, 0.50), (-7.6, 0.5), (-7.6, -0.6), (-0.02, -0.6)]),  # up to the fin's root
    ("s", [(-3.36, 0.23), (-3.70, 0.29), (-4.10, 0.20), (-4.35, 0.04), (-4.40, -0.2), (-3.40, -0.2), (-3.30, 0.08)]),
]
RIGHT = [
    ("t", [(5.4, 0.75), (4.97, 0.38), (4.67, 0.40), (4.27, 0.36), (4.07, 0.23), (3.93, 0.03), (3.85, -0.3),
           (0.47, -0.3), (0.47, 0.13), (0.20, 0.30), (-0.07, 0.50), (-0.33, 0.70), (-0.43, 0.87), (-0.45, 1.4),
           (1.2, 1.6), (4.6, 1.5)]),
    ("g", [(0.50, -0.3), (0.53, 0.05), (0.67, 0.24), (0.93, 0.35), (1.20, 0.37), (1.50, 0.30), (1.66, 0.15),
           (1.75, -0.3)]),
    ("t", [(-0.15, -0.3), (-0.13, 0.07), (-0.33, 0.25), (-0.60, 0.37), (-0.83, 0.57), (-0.98, 0.87), (-1.0, 1.4),
           (-2.18, 1.4), (-2.20, 0.87), (-2.23, 0.63), (-2.17, 0.50), (-1.93, 0.37), (-1.75, 0.27), (-1.80, 0.05),
           (-1.80, -0.3)]),
    ("g", [(-1.80, -0.3), (-1.80, 0.08), (-1.73, 0.27), (-1.93, 0.37), (-2.17, 0.50), (-2.23, 0.63), (-2.20, 0.90),
           (-2.18, 1.4), (-2.75, 1.4), (-2.75, 0.80), (-2.85, 0.50), (-3.30, 0.30), (-3.70, 0.23), (-4.30, 0.15),
           (-4.30, -0.3)]),
    ("t", [(-3.08, 1.4), (-3.10, 0.87), (-3.00, 0.63), (-3.07, 0.43), (-3.30, 0.30), (-3.70, 0.23), (-4.30, 0.15),
           (-5.00, 0.12), (-5.60, 0.05), (-7.6, 0.05), (-7.6, 1.4)]),
    ("s", [(-4.65, 1.4), (-4.65, 0.90), (-4.52, 0.75), (-4.55, 0.57), (-4.75, 0.46), (-5.10, 0.45), (-5.30, 0.55),
           (-7.6, 0.55), (-7.6, 1.4)]),  # the fin's foot and the tail box
]
# The fin (and rudder) as F-16D 034 of 109 Squadron wears it (Wikimedia Commons, F-16D--Our-IDF-2018-IZE-239.jpg,
# its left side; 027's right side the same: RamatDavid 020517 Barak 02.jpg), measured on the photo laid onto our fin
# (y forward, z up, m; docs/aircraft-models.md §1.6): tan, grey-green over the top from about 2.8 m up at the leading
# edge, dipping under the badge's aft half to 2.45 m at the trailing edge, and a sand dome on the root's aft half.
# The squadron's art and the number are the game's (f16d.tail.json), so each jet shows its own squadron's.
FIN = [
    ("s", [(-4.98, 0.6), (-5.0, 0.95), (-5.1, 1.08), (-5.3, 1.16), (-5.55, 1.19), (-5.8, 1.15), (-6.0, 1.06),
           (-6.15, 0.95), (-6.3, 0.6)]),
    ("g", [(-5.2, 3.4), (-5.53, 2.83), (-5.9, 2.78), (-6.1, 2.68), (-6.3, 2.62), (-6.6, 2.55), (-6.9, 2.45),
           (-7.2, 2.4), (-7.2, 3.4)]),
]


def fin_art(yz):
    """The fin's camouflage at the points (y, z) of either side, over tan: (mask, colour), the sand first."""
    return [(inside(yz, poly), FIELD[c]) for c, poly in FIN]


def side(s, d):
    """The small details of a side drawing (sufa_paint.Sheet, `d` +1 the left side): places read off 034 and 656 (left),
    027 and 678 (right), laid flat."""
    belly_side(s, d)
    # The red frame on the intake's side, its small print; the letter by the number on the right.
    y, z = 0.14, -0.60
    s.stroke([(y + 0.24, z - 0.10), (y + 0.20, z + 0.10), (y - 0.20, z + 0.10), (y - 0.16, z - 0.10)], 0.016,
             (0.78, 0.20, 0.13), 0.85, close=True)
    unread(s, y + 0.02, z + 0.055, 0.016, (0.26,))
    if d > 0:  # the small louvres on the strake
        for i in range(4):
            s.stroke([(0.30 - 0.035 * i, 0.10), (0.285 - 0.035 * i, 0.155)], 0.009, (0.10, 0.09, 0.085), 0.85)
    else:
        s.text(0.72, -0.49, 0.045, ["E"], (0.10, 0.10, 0.11), 0.9, anchor="middle")
    nose_side(s, d, warning=d > 0)  # 027 and 678 have no such plate on the right
    # The flat blister of the nose's sensor: bare grey, screwed round its edge.
    b = [(4.88, 0.10), (4.83, 0.165), (4.66, 0.185), (4.50, 0.155), (4.43, 0.10), (4.50, 0.045), (4.68, 0.02),
         (4.83, 0.04)]
    s.fill(b, (0.50, 0.53, 0.55), 1, True)
    s.stroke(b, 0.009, (0.30, 0.31, 0.32), 0.7, True, True)
    s.fill(b, (0.62,) * 3, 1, True, s.hgt)
    s.fill(b, (0.62,) * 3, 1, True, s.gloss)
    for p in b:
        s.dot((4.655 + (p[0] - 4.655) * 0.88, 0.10 + (p[1] - 0.10) * 0.82), 0.006, (0.14, 0.14, 0.14), 0.75, 0.35)
    triangle(s, 1.12 if d > 0 else 1.46, 0.36, 0.20)
    # The joint of the upper skin behind the canopy.
    s.line([(0.60, 1.0), (0.60, 0.42), (-0.62, 0.37), (-0.72, 0.05)], 0.7, width=0.006)
    s.screws([(0.57, 0.95), (0.57, 0.45), (-0.60, 0.40)], 0.045)
    # The spine: frames with their screws, two small round grilles, covers.
    for y in (0.10, -0.40, -0.92, -1.45, -1.98, -2.52, -3.52, -4.05):
        s.line([(y, 1.0), (y, 0.52)], 0.5)
        s.screws([(y - 0.022, 0.86), (y - 0.022, 0.56)], 0.040)
    for y in (-0.52, -2.26):
        s.dot((y, 0.68), 0.032, (0.30, 0.29, 0.27), 0.5)
        for i in (-1, 0, 1):
            s.stroke([(y + 0.016 * i + 0.012, 0.655), (y + 0.016 * i - 0.012, 0.705)], 0.008, (0.08, 0.08, 0.08), 0.9)
    s.line([(0.45, 0.60), (-0.9, 0.545), (-4.4, 0.545), (-5.3, 0.52)], 0.4)
    s.screws([(-0.9, 0.57), (-4.4, 0.57)], 0.05)
    for y, z, w, h in ((-1.20, 0.72, 0.30, 0.16), (-1.72, 0.70, 0.28, 0.18), (-3.78, 0.71, 0.30, 0.17),
                       (-4.35, 0.70, 0.24, 0.16), (-5.55, 0.72, 0.34, 0.18)):
        s.panel(y, z, w, h, 0.025, a=0.34)
    # The shoulder below it: rows of covers, the joints of the frames, the engine bay's front.
    for y, z, w, h, t in ((-1.05, 0.24, 0.30, 0.13, 0.04), (-1.45, 0.25, 0.26, 0.14, -0.04),
                          (-1.85, 0.25, 0.26, 0.14, 0.03),
                          (-2.25, 0.26, 0.26, 0.14, -0.03), (-2.70, 0.27, 0.30, 0.14, 0.04),
                          (-3.20, 0.27, 0.34, 0.14, 0),
                          (-3.95, 0.36, 0.26, 0.13, -0.03), (-4.42, 0.36, 0.20, 0.14, 0.03),
                          (-4.75, 0.26, 0.2, 0.14, 0)):
        s.panel(y, z, w, h, 0.045, a=0.32, tone=t)
    s.line([(1.05, 0.40), (1.02, 0.02)], 0.35)
    s.line([(-3.52, 0.52), (-3.52, 0.05)], 0.4)
    s.line([(-5.06, 0.5), (-5.02, 0.3), (-5.05, 0.0), (-5.0, -0.4)], 0.5)
    s.screws([(-5.09, 0.48), (-5.05, 0.3), (-5.08, 0.0), (-5.03, -0.4)], 0.04)


class Paint:
    """What sufa_paint.paint takes from the jet (its own `Paint` is the Sufa's)."""
    left, right, field, tanks, intake_lines = LEFT, RIGHT, FIELD, False, False
    half_relief = True
    blade = (-3.1, -2.4)
    side = staticmethod(side)


def paint(livery, skin):
    return sufa_paint.paint(livery, skin, kit.value_noise, None if base.FAST else base.bake_ao, fin_art,
                            spine_top(-3.4), Paint)
