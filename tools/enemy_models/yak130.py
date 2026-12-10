# The Yak-130 in the Islamic Republic of Iran Air Force's paint (modern-iaf/docs/campaign-plan.md §16.2, §16.11) as
# our own low-poly model: true size (11.48 m long to the fin's tip, the wing 9.72 m across and the wingtip stations
# 9.84 m; 4.56 m high, read off the RIAT side view: published 4.76 m), its parts lofted and placed after photographs looked at only (Wikimedia Commons: the RIAT 2012 side view
# and the MAKS views; the IRIAF's own of 7-9701 on the apron and in the hangar, 2023, and of an armed one in flight,
# 2024): the long drooped nose with its dark radome, the stepped tandem canopy, the long leading-edge extensions over
# the two engine nacelles with their intakes under them, the shoulder wing swept 31° with three pylons a side and the
# wingtip stations, the swept fin, the all-moving tailplane, the dorsal air brake, the trailing-link gear with its
# green hubs. The paint: white, the dark grey radome, saffron orange along the top of the nose and on the outer wings,
# teal green on the back, the leading-edge extensions and in two bands on each wing, the fin orange over green with
# its dark cap and the Iranian flag, the roundel on the tail, IRIAF and 7-9701 on the nose (the markings
# tools/enemy_models/yak130_markings.png, ours, drawn with ImageMagick).
#
# The parts and helpers are named as the 1998 game's models (docs/part-animation.md, docs/aircraft-models.md §1.1) so
# that aircraft::describe_glb and AircraftModel move them: every part a direct child of the root `yak130`, placed by
# its translation alone, its origin on its hinge, its `<part>1/2` helpers on the hinge line (the axis runs from the
# helper nearer the origin to the farther one). The gear swings forward (inferred: no source states it) with the
# angles a new type code gets (LdgL +g, LdgR -g, LdgF -g, model_pose.rs part_pose): the helpers are placed for that.
# The wells are painted dark; LdgDrUp's shut doors cover them with the gear up, LdgDr's open nose doors hang beside its
# leg.
#
# Built like tools/enemy_models/targets.py's models (its Kit, its glb clean-up): the parts are unwrapped onto one
# 2,048 px atlas, Cycles bakes each texel's place, normal and part into it, the paint is drawn from those (numpy) and
# multiplied by the baked occlusion. The canopy's glass is its own material. Nose along -Z (glTF), the origin at the
# middle of the length on the engines' axis. Run once by hand, then committed:
#
#   blender -b --factory-startup -P tools/enemy_models/yak130.py -- shared/extra/models
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from targets import SRC, Kit, _bare_jpegs, _img_pixels, _select, flat, tris  # noqa: E402

LENGTH = 11.49  # published (Wikipedia; the MAKS 2009 board): drawn 11.48 m to the fin's tip, the tailplanes 11.35 m
SPAN = 9.72  # the wing (the MAKS 2009 board)
TIPS = 9.84  # over the wingtip stations (Wikipedia; inferred: the 0.12 m is the stations')
HEIGHT = 4.56  # the fin's top over the ground, read off the RIAT 2012 side view (published: 4.76)
NOSE = LENGTH / 2  # the nose's s = 0 at y = +NOSE
AXIS_H = 1.35  # the origin's height over the ground, gear down (the nacelles' axis, inferred)
ATLAS = 2048
MARKINGS = os.path.join(HERE, "yak130_markings.png")
# The markings' boxes in yak130_markings.png (1024 x 512 px): u0, v0 (top left), u1, v1.
M_TITLE = (0, 0, 640, 180)
M_SERIAL = (0, 200, 640, 330)
M_ROUNDEL = (700, 0, 956, 256)
M_FLAG = (700, 280, 1000, 451)

# sRGB paints, read off the IRIAF's photographs of 2023-2024 (the shades inferred: the light differs between them).
WHITE = (0.90, 0.91, 0.92)
ORANGE = (0.91, 0.42, 0.12)
GREEN = (0.13, 0.55, 0.50)
RADOME = (0.20, 0.21, 0.23)
CAP = (0.24, 0.25, 0.26)
INSIDE = (0.09, 0.09, 0.10)
PAINT = {  # the parts' plain paints (the skin's is drawn: livery)
    "nozzle": (0.34, 0.32, 0.30),
    "intake": (0.06, 0.06, 0.065),
    "gear": (0.64, 0.66, 0.64),
    "rubber": (0.07, 0.07, 0.07),
    "tread": (0.07, 0.07, 0.07),
    "pylon": (0.84, 0.85, 0.86),
    "frame": (0.20, 0.21, 0.22),
    "seat": (0.14, 0.14, 0.15),
    "suit": (0.33, 0.35, 0.26),
    "helmet": (0.86, 0.86, 0.83),
    "glass": (0.05, 0.07, 0.08),
}
CLASSES = ["skin", "hub"] + list(PAINT)
# The parts' groups, for the paint (an object's pass index).
FUS, WING, FIN, STAB, OTHER = 1, 2, 3, 4, 5


def P(x, s, h):
    """Blender's frame from the drawings' (x right, s back from the nose, h over the ground with the gear down)."""
    return Vector((x, NOSE - s, h - AXIS_H))


# ---------------------------------------------------------------------------------------------------------------
# Shapes


def ring(kit, x, s, h, hw, hh, p, n, half=False):
    """A superellipse section across the fuselage at `s` (its middle at x, h; half-width hw, half-height hh)."""
    out = []
    for i in range(n + (1 if half else 0)):
        a = (math.pi * i / n) if half else (2 * math.pi * i / n)
        c, sn = math.cos(a), math.sin(a)
        out.append(kit.bm.verts.new(P(x + hw * math.copysign(abs(c) ** (2 / p), c), s,
                                      h + hh * math.copysign(abs(sn) ** (2 / p), sn))))
    return out


def bridge(kit, a, b, src, closed=True):
    m = kit.mi(src)
    n = len(a)
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        f = kit.bm.faces.new([a[i], b[i], b[j], a[j]])
        f.material_index = m


def cap(kit, r, src):
    f = kit.bm.faces.new(r)
    f.material_index = kit.mi(src)


def loft(kit, secs, src, n=20, half=False, close0=True, close1=True):
    """A body through sections (s, x, h, hw, hh, p); hw 0 is a point. Returns the first and last rings."""
    rings = []
    for s, x, h, hw, hh, p in secs:
        rings.append([kit.bm.verts.new(P(x, s, h))] if hw == 0 else ring(kit, x, s, h, hw, hh, p, n, half))
    m = kit.mi(src)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 or len(b) == 1:
            pt, rg = (a[0], b) if len(a) == 1 else (b[0], a)
            for i in range(len(rg)):
                f = kit.bm.faces.new([pt, rg[i], rg[(i + 1) % len(rg)]])
                f.material_index = m
        else:
            bridge(kit, a, b, src, closed=not half)
    if close0 and len(rings[0]) > 1 and not half:
        cap(kit, rings[0], src)
    if close1 and len(rings[-1]) > 1 and not half:
        cap(kit, rings[-1], src)
    return rings[0], rings[-1]


def foil(f, t):
    """NACA 4-digit half thickness at chord fraction f, t the thickness ratio."""
    return 5 * t * (0.2969 * math.sqrt(f) - 0.126 * f - 0.3516 * f * f + 0.2843 * f ** 3 - 0.1036 * f ** 4)


FRACS = [0.0, 0.025, 0.08, 0.18, 0.32, 0.5, 0.72, 0.75, 0.86, 1.0]


def panel(kit, root, tip, f0, f1, src, up=(0, 0, 1), t=(0.09, 0.08)):
    """A lifting surface's piece between chord fractions f0..f1: root and tip are (le, te) points (Vector, Blender's
    frame); thickness ratio t (root, tip) along `up`."""
    fr = [f0] + [f for f in FRACS if f0 < f < f1] + [f1]
    up = Vector(up)
    secs = []
    for (le, te), tt in zip((root, tip), t):
        c = (te - le).length
        top = [le + (te - le) * f + up * foil(f, tt) * c for f in fr]
        bot = [le + (te - le) * f - up * foil(f, tt) * c for f in reversed(fr)]
        if f0 == 0.0:
            bot = bot[:-1]
        if f1 == 1.0:
            bot = bot[1:]
        secs.append([kit.bm.verts.new(v) for v in top + bot])
    a, b = secs
    m = kit.mi(src)
    n = len(a)
    for i in range(n):
        j = (i + 1) % n
        f = kit.bm.faces.new([a[i], a[j], b[j], b[i]])
        f.material_index = m
    for r in (a, b):
        f = kit.bm.faces.new(r)
        f.material_index = m


# ---------------------------------------------------------------------------------------------------------------
# The airframe (s, h, x in metres): s read off the Bangladesh Air Force side view at 100.6 px a metre, h off the RIAT
# 2012 one at 102.4 (the other is banked); the MAKS views for the rest; inferred where they do not show it.

# (s, h middle, half-width, half-height, squareness)
FUSELAGE = [  # (s, top h, bottom h, half-width, squareness)
    (0.0, 1.22, 1.22, 0, 2), (0.3, 1.33, 1.10, 0.14, 2), (0.65, 1.42, 1.02, 0.22, 2), (1.2, 1.56, 0.95, 0.32, 2.1),
    (1.8, 1.74, 0.90, 0.42, 2.3), (2.6, 1.80, 0.86, 0.48, 2.5), (3.6, 1.86, 0.84, 0.52, 2.6),
    (4.6, 2.02, 0.82, 0.54, 2.6), (5.3, 2.40, 0.80, 0.55, 2.6), (6.0, 2.45, 0.80, 0.55, 2.6),
    (7.0, 2.40, 0.82, 0.54, 2.6), (8.3, 2.10, 0.92, 0.50, 2.5), (9.6, 1.85, 1.08, 0.42, 2.3),
    (10.6, 1.72, 1.25, 0.34, 2.2), (11.25, 1.62, 1.40, 0.16, 2.0)]
NACELLE_X = 0.62
# (s, h middle, half-width, half-height, squareness)
# (s, h middle, half-width, half-height, squareness): the intakes under the extensions, the nozzles under the tail
NACELLE = [(5.0, 1.22, 0.34, 0.44, 3.5), (5.6, 1.22, 0.35, 0.44, 3.5), (7.2, 1.22, 0.35, 0.42, 3.2),
           (9.0, 1.20, 0.32, 0.34, 2.8), (9.8, 1.17, 0.29, 0.29, 2.3), (10.05, 1.16, 0.27, 0.27, 2.0)]
# The canopy: (s, sill h, top h, half-width at the sill)
CANOPY = [(1.75, 1.72, 1.76, 0.40), (2.2, 1.76, 2.18, 0.42), (2.65, 1.79, 2.45, 0.43), (3.3, 1.82, 2.58, 0.43),
          (3.93, 1.86, 2.70, 0.43), (4.5, 1.95, 2.73, 0.42), (5.0, 2.10, 2.60, 0.38), (5.23, 2.25, 2.42, 0.30)]
FRAMES = (2.62, 3.90)  # the windscreen's and the front canopy's rear arches

WING_H = 1.66  # the wing's root, x = 0.9
ANHEDRAL = math.radians(2.0)  # inferred from the MAKS 2021 front views
SWEEP = math.tan(math.radians(31.0))


def wing_le(x):
    return 5.8 + (x - 1.0) * SWEEP


def wing_te(x):
    return 8.8 + (x - 1.0) * 0.109


def wing_h(x):
    return WING_H - (x - 0.9) * math.tan(ANHEDRAL)


def chord(x, k):
    return P(k * x, wing_le(x), wing_h(x)), P(k * x, wing_te(x), wing_h(x))


STAB_PIVOT = (0.7, 10.2, 1.32)


def stab_chord(x, k):
    if x <= 0.85:
        le, te = 9.75, 10.95
    else:
        f = (x - 0.85) / (2.30 - 0.85)
        le, te = 9.75 + f * (10.85 - 9.75), 10.95 + f * (11.35 - 10.95)
    return P(k * x, le, STAB_PIVOT[2]), P(k * x, te, STAB_PIVOT[2])


# The fin's root and tip chords (s, h of the leading and trailing edges): its tip edge rises to the back, its trailing
# edge is swept too (the Bangladesh Air Force side view for s, the RIAT one for h).
FIN_ROOT = ((8.15, 2.08), (10.44, 1.76))
FIN_TIP = ((10.34, 4.20), (11.48, HEIGHT))


def fin_chord(u):
    """The fin's chord a fraction u from its root to its tip."""
    (a, b), (c, d) = FIN_ROOT, FIN_TIP
    return (P(0, a[0] + u * (c[0] - a[0]), a[1] + u * (c[1] - a[1])),
            P(0, b[0] + u * (d[0] - b[0]), b[1] + u * (d[1] - b[1])))


RUDDER = (0.08, 0.85, 0.70)  # from, to (fractions root to tip); its hinge's chord fraction
FLAP = (1.0, 2.95, 0.72)  # x from, to; chord fraction
AILERON = (2.95, 4.6, 0.75)
PYLONS = (1.75, 2.6, 3.45)  # x (inferred: evenly spaced, as in the photographs)
NOSE_WHEEL = (0.0, 2.85, 0.23, 0.16)  # x, s, radius, width
MAIN_WHEEL = (1.32, 6.77, 0.32, 0.20)  # track 2.64 m: measured on the MAKS 2009 front view, the height its scale
NOSE_PIVOT = (0.0, 2.62, 0.90)
MAIN_PIVOT = (1.15, 6.35, 0.92)
NOSE_WELL = (0.17, 2.3, 3.2)  # half-width, s from, to
MAIN_WELL = (0.42, 0.95, 5.6, 6.6)  # x from, to; s from, to


class Model:
    def __init__(self):
        self.parts = {}  # name -> (object, pivot)
        self.helpers = {}  # name -> location (Blender's frame)

    def part(self, name, kit, pivot, group):
        bmesh.ops.recalc_face_normals(kit.bm, faces=list(kit.bm.faces))
        o = kit.obj(name)
        o.data.transform(Matrix.Translation(-pivot))
        o.location = pivot
        o.pass_index = group
        self.parts[name] = o
        return o

    def hinge(self, name, a, b):
        self.helpers[name + "1"] = a
        self.helpers[name + "2"] = b


def fuselage(kit):
    secs = [(s, 0.0, (a + b) / 2, w, (a - b) / 2, p) for s, a, b, w, p in FUSELAGE]
    loft(kit, secs, "skin", n=24)
    # The leading-edge extensions: thin plates from the nose's sides to the wing's root, over the nacelles.
    edge = [(0.40, 3.0), (0.62, 3.8), (0.80, 4.6), (0.96, 5.3), (1.10, 5.95), (1.10, 6.9)]
    for k in (-1, 1):
        pts = [(0.30, 3.0)] + edge + [(0.30, 6.9)]
        if k < 0:
            pts = pts[::-1]
        top = [kit.bm.verts.new(P(k * x, s, 1.70)) for x, s in pts]
        bot = [kit.bm.verts.new(P(k * x, s, 1.65)) for x, s in pts]
        n = len(top)
        for vs in (top, bot[::-1]):
            f = kit.bm.faces.new(vs)
            f.material_index = kit.mi("skin")
        for i in range(n):
            j = (i + 1) % n
            f = kit.bm.faces.new([bot[i], bot[j], top[j], top[i]])
            f.material_index = kit.mi("skin")
    # The nacelles: the intake's lip, its dark duct, the nozzle's lip and its dark inside.
    for k in (-1, 1):
        secs = [(s, k * NACELLE_X, h, w, hh, p) for s, h, w, hh, p in NACELLE]
        front, back = loft(kit, secs, "skin", n=20, close0=False, close1=False)
        s0, h0, w0, hh0, p0 = NACELLE[0]
        lip = ring(kit, k * NACELLE_X, s0 + 0.03, h0, w0 * 0.86, hh0 * 0.86, p0, 20)
        bridge(kit, front, lip, "skin")
        duct = ring(kit, k * NACELLE_X, s0 + 0.5, h0, w0 * 0.8, hh0 * 0.8, p0, 20)
        bridge(kit, lip, duct, "intake")
        cap(kit, duct, "intake")
        s1, h1, w1, hh1, p1 = NACELLE[-1]
        rim = ring(kit, k * NACELLE_X, s1, h1, w1 * 0.86, hh1 * 0.86, p1, 20)
        bridge(kit, back, rim, "nozzle")
        inner = ring(kit, k * NACELLE_X, s1 - 0.35, h1, w1 * 0.8, hh1 * 0.8, p1, 20)
        bridge(kit, rim, inner, "nozzle")
        cap(kit, inner, "intake")
    # The canopy's frames: two arches and the sills' rails.
    for s in FRAMES:
        for a, b in ((s, s + 0.07),):
            ra = canopy_ring(kit, a, 1.025)
            rb = canopy_ring(kit, b, 1.025)
            bridge(kit, ra, rb, "frame", closed=False)
            bridge(kit, rb, canopy_ring(kit, b, 0.99), "frame", closed=False)
            bridge(kit, canopy_ring(kit, a, 0.99), ra, "frame", closed=False)
    # The wingtip stations and the pylons.
    for k in (-1, 1):
        h = wing_h(SPAN / 2)
        kit.box(Vector((min(k * SPAN / 2, k * TIPS / 2), NOSE - 9.0, h - 0.05 - AXIS_H)),
                Vector((max(k * SPAN / 2, k * TIPS / 2), NOSE - 7.6, h + 0.05 - AXIS_H)), "pylon")
    for k in (-1, 1):
        for x in PYLONS:
            le = wing_le(x)
            h = wing_h(x)
            kit.box(Vector((k * x - 0.04, NOSE - (le + 1.15), h - 0.32 - AXIS_H)),
                    Vector((k * x + 0.04, NOSE - (le + 0.15), h - 0.02 - AXIS_H)), "pylon")
    kit.box(Vector((-0.05, NOSE - 6.8, 0.62 - AXIS_H)), Vector((0.05, NOSE - 5.6, 0.86 - AXIS_H)), "pylon")


def canopy_ring(kit, s, scale, n=12):
    for (s0, b0, t0, w0), (s1, b1, t1, w1) in zip(CANOPY, CANOPY[1:]):
        if s0 <= s <= s1:
            f = (s - s0) / (s1 - s0)
            b, t, w = b0 + f * (b1 - b0), t0 + f * (t1 - t0), w0 + f * (w1 - w0)
            return ring(kit, 0.0, s, b - 0.08, w * scale, (t - b + 0.08) * scale, 2.4, n, half=True)
    raise ValueError(s)


def canopy(kit):
    rings = [canopy_ring(kit, s, 1.0) for s, _, _, _ in CANOPY]
    for a, b in zip(rings, rings[1:]):
        bridge(kit, a, b, "glass", closed=False)
    cap(kit, rings[0], "glass")
    cap(kit, rings[-1], "glass")


def pilot(kit, s, h):
    """A seated pilot: the seat's back, the torso, the helmet (s, h: the eye)."""
    kit.box(Vector((-0.26, NOSE - (s + 0.42), h - 0.75 - AXIS_H)), Vector((0.26, NOSE - (s + 0.30), h + 0.12 - AXIS_H)),
            "seat")
    kit.box(Vector((-0.21, NOSE - (s + 0.30), h - 0.70 - AXIS_H)), Vector((0.21, NOSE - (s + 0.05), h - 0.20 - AXIS_H)),
            "suit")
    kit.rings(P(0, s + 0.08, h - 0.16), (0, 0, 1), [(0, 0), (0.0, 0.11), (0.14, 0.135), (0.25, 0.10), (0.31, 0)], 10,
              ["helmet"] * 4)


def gear_leg(kit, k, pivot, wheel, hub):
    x0, s0, h0 = pivot
    x, s, r, w = wheel
    axle = P(k * x, s, r)
    knee = P(k * (x0 + (x - x0) * 0.6), s0 + 0.1, r + 0.18)
    kit.cyl(P(k * x0, s0, h0 + 0.05), knee, 0.055, "gear", n=8)
    kit.cyl(knee, axle, 0.04, "gear", n=8)
    if k == 0:
        kit.wheel(axle.x, axle.y, r, w, hub, 1, n=14, z=axle.z)
    else:
        kit.wheel(axle.x, axle.y, r, w, hub, k, n=16, z=axle.z)
        # the door on the leg, outboard of the wheel (the RIAT and PAS 2013 photographs)
        xo = k * (x + w / 2 + 0.05)
        kit.box(P(xo - 0.01, s + 0.20, r + 0.05), P(xo + 0.01, s0 - 0.05, h0 - 0.02), "skin")


def build():
    for c in CLASSES:
        flat(c, PAINT.get(c, (1.0, 1.0, 1.0)))
    m = Model()

    kit = Kit()
    fuselage(kit)
    m.part("body", kit, Vector((0, 0, 0)), FUS)

    for k, side in ((-1, "L"), (1, "R")):
        kit = Kit()
        # the wing's fixed parts: the inner box ahead of the flap, the stub under the extension, the outer box ahead of
        # the aileron, the tip behind it
        panel(kit, chord(0.9, k), chord(FLAP[1], k), 0.0, FLAP[2], "skin")
        panel(kit, chord(0.9, k), chord(FLAP[0], k), FLAP[2], 1.0, "skin")
        panel(kit, chord(FLAP[1], k), chord(SPAN / 2, k), 0.0, AILERON[2], "skin", t=(0.085, 0.08))
        panel(kit, chord(AILERON[1], k), chord(SPAN / 2, k), AILERON[2], 1.0, "skin", t=(0.08, 0.08))
        m.part("wing" + side, kit, Vector((0, 0, 0)), WING)
        for name, (x0, x1, f) in (("Flap" + side, FLAP), ("Ailer" + side, AILERON)):
            kit = Kit()
            panel(kit, chord(x0, k), chord(x1, k), f, 1.0, "skin")
            a = chord(x0, k)
            b = chord(x1, k)
            h0 = a[0] + (a[1] - a[0]) * f
            h1 = b[0] + (b[1] - b[0]) * f
            m.part(name, kit, h0.copy(), WING)
            m.hinge(name, h0, h1)  # inboard (nearer) -> outboard
        # the tailplane, all moving about its pivot
        kit = Kit()
        panel(kit, stab_chord(0.85, k), stab_chord(2.30, k), 0.0, 1.0, "skin", t=(0.06, 0.05))
        x, s, h = STAB_PIVOT
        piv = P(k * x, s, h)
        m.part("Eleva" + side, kit, piv, STAB)
        m.hinge("Eleva" + side, piv, P(k * 2.0, s, h))

    # the fin and its rudder
    kit = Kit()
    up = (1, 0, 0)
    panel(kit, fin_chord(0), fin_chord(1), 0.0, RUDDER[2], "skin", up=up, t=(0.045, 0.04))
    panel(kit, fin_chord(0), fin_chord(RUDDER[0]), RUDDER[2], 1.0, "skin", up=up, t=(0.045, 0.045))
    panel(kit, fin_chord(RUDDER[1]), fin_chord(1), RUDDER[2], 1.0, "skin", up=up, t=(0.04, 0.04))
    m.part("fin", kit, Vector((0, 0, 0)), FIN)
    kit = Kit()
    panel(kit, fin_chord(RUDDER[0]), fin_chord(RUDDER[1]), RUDDER[2], 1.0, "skin", up=up, t=(0.045, 0.04))
    a, b = fin_chord(RUDDER[0]), fin_chord(RUDDER[1])
    h0, h1 = a[0] + (a[1] - a[0]) * RUDDER[2], b[0] + (b[1] - b[0]) * RUDDER[2]
    m.part("Rudde", kit, h0.copy(), FIN)
    m.hinge("Rudde", h0, h1)  # bottom (nearer) -> top

    # the dorsal air brake, hinged at its front
    kit = Kit()
    sb = (5.6, 6.6, 2.44)
    kit.box(P(-0.24, sb[1], sb[2]), P(0.24, sb[0], sb[2] + 0.03), "skin")
    piv = P(0, sb[0], sb[2])
    m.part("SpdbrU", kit, piv, FUS)
    # Its axis to the left (as the MiG-29's): with the angle +sb it opens up.
    m.hinge("SpdbrU", piv + Vector((-0.05, 0, 0)), piv + Vector((-1.05, 0, 0)))

    # the canopy: one part over both seats, hinged on the right sill (the real canopies open to the right)
    kit = Kit()
    canopy(kit)
    piv = P(0.43, 4.6, 1.93)
    m.part("canopy", kit, piv, FUS)
    # rear (nearer the origin) -> front: the axis forward (-Z in glTF)
    m.hinge("canopy", P(0.43, 5.1, 2.08), P(0.43, 2.3, 1.68))
    for name, s, h in (("pilot", 3.10, 2.25), ("pilotB", 4.55, 2.45)):
        kit = Kit()
        pilot(kit, s, h)
        m.part(name, kit, P(0, s, h), OTHER)

    # the gear: each leg with its wheel turns about its pivot; the angle (a new type's, part_pose) +g for LdgL, -g for
    # LdgR and LdgF; the helpers set the axes so that each swings forward. Only the line's direction counts, so a
    # pair may straddle the middle.
    kit = Kit()
    gear_leg(kit, 0, NOSE_PIVOT, NOSE_WHEEL, "hub")
    piv = P(*NOSE_PIVOT)
    m.part("LdgF", kit, piv, OTHER)
    m.hinge("LdgF", piv + Vector((-0.05, 0, 0)), piv + Vector((-1.05, 0, 0)))  # -X: -g about it swings forward
    for k, side in ((-1, "L"), (1, "R")):
        kit = Kit()
        gear_leg(kit, k, MAIN_PIVOT, MAIN_WHEEL, "hub")
        x, s, h = MAIN_PIVOT
        piv = P(k * x, s, h)
        m.part("Ldg" + side, kit, piv, OTHER)
        # LdgL: +X (+g about it swings forward); LdgR: -X (-g about -X is +g about +X): nearer the origin on its own
        # side, farther on the other
        m.hinge("Ldg" + side, P(k * 0.2, s, h), P(-k * 0.8, s, h))
    # the doors: open (gear down or moving) and shut (gear up)
    kit = Kit()
    w, s0, s1 = NOSE_WELL
    # the nose leg's two small side doors (the PAS 2013 photographs); the main legs carry their own door
    for k in (-1, 1):
        kit.box(P(k * w - 0.01, 2.9, 0.56), P(k * w + 0.01, 2.45, 0.76), "skin")
    m.part("LdgDr", kit, Vector((0, 0, 0)), OTHER)
    kit = Kit()
    kit.box(P(-w, s1, 0.745), P(w, s0, 0.755), "skin")
    for k in (-1, 1):
        x0, x1, s0m, s1m = MAIN_WELL
        kit.box(P(min(k * x0, k * x1), s1m, 0.835), P(max(k * x0, k * x1), s0m, 0.845), "skin")
    m.part("LdgDrUp", kit, Vector((0, 0, 0)), OTHER)

    # helpers: stations (A the left tip .. I the right tip), the eye, the tips, the wheels' ground, the nozzles
    tip_s = 8.3
    st = {"A": P(-TIPS / 2, tip_s, wing_h(SPAN / 2) - 0.05), "I": P(TIPS / 2, tip_s, wing_h(SPAN / 2) - 0.05)}
    for letter, k, x in (("B", -1, PYLONS[2]), ("C", -1, PYLONS[1]), ("D", -1, PYLONS[0]),
                         ("F", 1, PYLONS[0]), ("G", 1, PYLONS[1]), ("H", 1, PYLONS[2])):
        st[letter] = P(k * x, wing_le(x) + 0.65, wing_h(x) - 0.32)
    st["E"] = P(0, 6.2, 0.62)
    for letter, v in st.items():
        m.helpers["Station" + letter] = v
    m.helpers["StationCha"] = P(-0.3, 10.2, 0.98)  # inferred: the dispensers' place is not seen in the photographs
    m.helpers["StationFla"] = P(0.3, 10.2, 0.98)
    m.helpers["Camera"] = P(0, 3.10, 2.25)
    m.helpers["EndWingL"] = P(-TIPS / 2, tip_s, wing_h(SPAN / 2))
    m.helpers["EndWingR"] = P(TIPS / 2, tip_s, wing_h(SPAN / 2))
    m.helpers["height"] = P(-MAIN_WHEEL[0], MAIN_WHEEL[1], 0.0)
    s1, h1, w1, hh1, _ = NACELLE[-1]
    for k, side in ((-1, "L"), (1, "R")):
        m.helpers["Engine" + side] = P(k * NACELLE_X, s1, h1)
        m.helpers["Engine%s1" % side] = P(k * NACELLE_X, s1, h1 + hh1 * 0.86)
    return m


# ---------------------------------------------------------------------------------------------------------------
# The paint, baked: each texel's place, normal and part (Cycles' emission bakes), then the livery drawn from them.


def emit_graph(m, mode):
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    if mode in ("pos", "nrm"):
        g = nt.nodes.new("ShaderNodeNewGeometry")
        nt.links.new(g.outputs["Position" if mode == "pos" else "Normal"], em.inputs["Color"])
    else:
        oi = nt.nodes.new("ShaderNodeObjectInfo")
        cx = nt.nodes.new("ShaderNodeCombineXYZ")
        for i, sock in ((0, "Material Index"), (1, "Object Index")):
            d = nt.nodes.new("ShaderNodeMath")
            d.operation = "DIVIDE"
            d.inputs[1].default_value = 32.0
            nt.links.new(oi.outputs[sock], d.inputs[0])
            nt.links.new(d.outputs[0], cx.inputs[i])
        nt.links.new(cx.outputs[0], em.inputs["Color"])
    t = nt.nodes.new("ShaderNodeTexImage")
    t.name = "bake_target"
    nt.nodes.active = t
    return t


def bake_maps(objs):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    sc.world.light_settings.distance = 0.6
    mats = {m for o in objs for m in o.data.materials}
    for m in mats:
        m.pass_index = CLASSES.index(m.name)
    # one atlas over every part
    for o in objs:
        uv = o.data.uv_layers.new(name="bake")
        o.data.uv_layers.active = uv
        uv.active_render = True
    _select(objs, objs[0])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.002, area_weight=0.0,
                             scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.002, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    out = {}
    for mode in ("pos", "nrm", "cls", "ao"):
        im = bpy.data.images.new("bake_" + mode, ATLAS, ATLAS, alpha=False, float_buffer=True)
        im.colorspace_settings.name = "Non-Color"
        for m in mats:
            emit_graph(m, "pos" if mode == "ao" else mode).image = im
        _select(objs, objs[0])
        sc.cycles.samples = 48 if mode == "ao" else 1
        bpy.ops.object.bake(type="AO" if mode == "ao" else "EMIT", margin=4)
        out[mode] = _img_pixels(im)[:, :, :3].copy()
    return out


def lin(c):
    c = np.asarray(c, np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def markings():
    im = bpy.data.images.load(MARKINGS)
    a = _img_pixels(im)[::-1]  # rows from the top, as the boxes
    bpy.data.images.remove(im)
    return a


def stamp(col, mask, u, v, mk, box):
    """Draws the markings' box over the texels `mask` at (u, v) 0..1 within the box (v up)."""
    u0, v0, u1, v1 = box
    inside = mask & (u >= 0) & (u < 1) & (v >= 0) & (v < 1)
    px = (u0 + u[inside] * (u1 - u0)).astype(int).clip(u0, u1 - 1)
    py = (v1 - 1 - v[inside] * (v1 - v0)).astype(int).clip(v0, v1 - 1)
    src = mk[py, px]
    a = src[:, 3:4]
    col[inside] = col[inside] * (1 - a) + src[:, :3] * a


def livery(maps):
    pos, nrm, cls, ao = maps["pos"], maps["nrm"], maps["cls"], maps["ao"]
    x, s, h = pos[..., 0], NOSE - pos[..., 1], pos[..., 2] + AXIS_H
    nx, nz = nrm[..., 0], nrm[..., 2]
    ci = np.rint(cls[..., 0] * 32).astype(int)
    grp = np.rint(cls[..., 1] * 32).astype(int)
    ax = np.abs(x)
    col = np.empty(pos.shape, np.float32)
    col[:] = WHITE
    for c, rgb in PAINT.items():
        col[ci == CLASSES.index(c)] = rgb
    skin = ci == CLASSES.index("skin")
    # the hubs: green within the rim, the tyre's sidewall round them
    hub = ci == CLASSES.index("hub")
    col[hub] = PAINT["rubber"]
    for wx, ws, r, _ in (NOSE_WHEEL, MAIN_WHEEL):
        d = np.hypot(s - ws, h - r)
        col[hub & (np.abs(ax - wx) < 0.25) & (d < 0.62 * r)] = (0.26, 0.40, 0.27)

    # the fuselage group
    fus = skin & (grp == FUS)
    top = np.interp(s, [f[0] for f in FUSELAGE], [f[1] for f in FUSELAGE])
    band = np.interp(s, [0.65, 1.8, 5.4], [0.22, 0.26, 0.18])
    orange = fus & (s > 0.65) & (s < 5.4) & (h > top - band) & (nz > -0.2)
    col[orange] = ORANGE
    spine = fus & (s >= 5.3) & (s < 6.3) & (nz > 0.6) & (ax < 0.4)
    col[spine] = ORANGE
    gline = np.interp(s, [5.3, 10.9], [1.75, 1.42])
    green = fus & (s >= 5.3) & (h > gline) & ~spine
    lerx = fus & (nz > 0.5) & (ax > 0.42) & (s > 3.4) & (s < 7.0) & (h > 1.6)
    col[green | lerx] = GREEN
    inside = fus & (s > 1.95) & (s < 5.25) & (ax < 0.40) & (h > top - 0.16) & (nz > 0.3)
    col[inside] = INSIDE
    col[fus & (s < 0.8)] = RADOME
    col[fus & (nz < -0.55) & (s >= 1.25)] = WHITE
    # the wells (LdgDrUp covers them with the gear up)
    w, s0, s1 = NOSE_WELL
    col[fus & (nz < -0.7) & (ax < w) & (s > s0) & (s < s1)] = INSIDE
    x0, x1, s0, s1 = MAIN_WELL
    col[fus & (nz < -0.7) & (ax > x0) & (ax < x1) & (s > s0) & (s < s1)] = INSIDE

    # the wings: the outer part orange, two green bands across the inner part; white below
    wing = skin & (grp == WING)
    up = nz > 0.0
    d = ax + 0.6 * (s - 6.0)
    col[wing & up & (d > 3.4)] = ORANGE
    col[wing & up & (((d > 2.75) & (d < 3.1)) | ((d > 2.05) & (d < 2.4)))] = GREEN
    stab = skin & (grp == STAB)
    d = ax + 0.6 * (s - 10.0)
    col[stab & up & (d > 1.95)] = ORANGE
    col[stab & up & (d > 1.40) & (d < 1.70)] = GREEN

    # the fin: the dark cap, orange along the leading edge over a white line over green, a white foot
    fin = skin & (grp == FIN)
    (a, b), (c, d) = FIN_ROOT, FIN_TIP
    hn = (h - (a[1] + b[1]) / 2) / ((c[1] + d[1]) / 2 - (a[1] + b[1]) / 2)
    le = a[0] + hn * (c[0] - a[0])
    te = b[0] + hn * (d[0] - b[0])
    cn = (s - le) / np.maximum(te - le, 0.1)
    b = 0.18 + 0.48 * cn  # the white line: low at the leading edge, high at the trailing edge
    col[fin & (hn > b + 0.035)] = ORANGE
    col[fin & (hn < b - 0.035) & (hn > 0.12)] = GREEN
    col[fin & (h > c[1] + (s - c[0]) / (d[0] - c[0]) * (d[1] - c[1]) - 0.28)] = CAP  # along the tip

    mk = markings()
    side = np.sign(nx)
    # IRIAF and the serial on both sides of the nose, read from outside (towards the nose on the right side)
    for box, sc, hc, wd, ht in ((M_TITLE, 3.4, 1.32, 0.95, 0.27), (M_SERIAL, 3.1, 1.05, 0.88, 0.19)):
        u = (side * (sc - s)) / wd + 0.5
        v = (h - hc) / ht + 0.5
        stamp(col, fus & (np.abs(nx) > 0.45), u, v, mk, box)
    # the roundel on the tail's sides, the flag on the fin
    stamp(col, fus & (np.abs(nx) > 0.4), (s - 8.6) / 0.40 + 0.5, (h - 1.47) / 0.40 + 0.5, mk, M_ROUNDEL)
    fs, fh = 9.95, 2.58  # on the green, aft
    stamp(col, fin & (np.abs(nx) > 0.5), (side * (fs - s)) / 0.62 + 0.5, (h - fh) / 0.354 + 0.5, mk, M_FLAG)
    occl = ao[..., :1]
    return col * (0.3 + 0.7 * occl)


def finish(objs, col):
    im = bpy.data.images.new("yak130_colour", ATLAS, ATLAS, alpha=False)
    px = np.ones((ATLAS, ATLAS, 4), np.float32)
    px[..., :3] = np.clip(col, 0, 1)
    im.pixels.foreach_set(px.ravel())
    im.pack()
    paint = bpy.data.materials.new("yak130")
    paint.use_nodes = True
    nt = paint.node_tree
    b = nt.nodes["Principled BSDF"]
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = im
    nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.45
    paint.use_backface_culling = True
    glass = bpy.data.materials.new("canopy_glass")
    glass.use_nodes = True
    g = glass.node_tree.nodes["Principled BSDF"]
    g.inputs["Base Color"].default_value = (*lin(PAINT["glass"]), 1.0)
    g.inputs["Roughness"].default_value = 0.05
    g.inputs["Alpha"].default_value = 0.45
    glass.surface_render_method = "BLENDED"
    gi = CLASSES.index("glass")
    for o in objs:
        me = o.data
        has_glass = any(m.pass_index == gi for m in me.materials)
        old = [m.pass_index for m in me.materials]
        me.materials.clear()
        me.materials.append(paint)
        if has_glass:
            me.materials.append(glass)
        for p in me.polygons:
            p.material_index = 1 if has_glass and old[p.material_index] == gi else 0
        me.uv_layers.remove(me.uv_layers["src"])
        me.shade_smooth()
        me.set_sharp_from_angle(angle=math.radians(40))


# ---------------------------------------------------------------------------------------------------------------


def check(path):
    """The glb as aircraft::describe_glb reads it: one root, every part and helper its direct child, translations only;
    true size; the main wheels on `height`."""
    sys.path.insert(0, os.path.join(HERE, "..", "plane"))
    from glb_ktx2 import read_glb
    doc, blob = read_glb(path)
    nodes = doc["nodes"]
    roots = doc["scenes"][0]["nodes"]
    assert len(roots) == 1 and nodes[roots[0]]["name"] == "yak130", roots
    kids = {nodes[i]["name"]: nodes[i] for i in nodes[roots[0]]["children"]}
    need = ["AilerL", "AilerR", "FlapL", "FlapR", "ElevaL", "ElevaR", "Rudde", "SpdbrU", "LdgF", "LdgL", "LdgR",
            "LdgDr", "LdgDrUp", "canopy", "pilot", "pilotB", "Camera", "EndWingL", "EndWingR", "height", "EngineL",
            "EngineL1", "EngineR", "EngineR1", "StationCha", "StationFla"] + ["Station" + c for c in "ABCDEFGHI"]
    for n in ["AilerL", "AilerR", "FlapL", "FlapR", "ElevaL", "ElevaR", "Rudde", "SpdbrU", "LdgF", "LdgL", "LdgR",
              "canopy"]:
        need += [n + "1", n + "2"]
    missing = [n for n in need if n not in kids]
    assert not missing, missing
    for n, nd in kids.items():
        assert "rotation" not in nd and "scale" not in nd and not nd.get("children"), n
    # bounds over every mesh's accessor min/max, placed by its node's translation
    lo, hi = [1e9] * 3, [-1e9] * 3
    for nd in list(kids.values()) + [nodes[roots[0]]]:
        if "mesh" not in nd:
            continue
        t = nd.get("translation", [0, 0, 0])
        for prim in doc["meshes"][nd["mesh"]]["primitives"]:
            a = doc["accessors"][prim["attributes"]["POSITION"]]
            lo = [min(lo[i], a["min"][i] + t[i]) for i in range(3)]
            hi = [max(hi[i], a["max"][i] + t[i]) for i in range(3)]
    size = [hi[i] - lo[i] for i in range(3)]
    ground = kids["height"]["translation"][1]
    assert abs(size[0] - TIPS) < 0.02, size
    assert abs(size[2] - LENGTH) < 0.03, size
    assert abs(hi[1] - ground - HEIGHT) < 0.03, (hi[1], ground)
    assert abs(lo[1] - ground) < 0.01, (lo[1], ground)  # the lowest point is a tyre's on the ground
    print("CHECK %s: span %.2f, length %.2f, height %.2f m" % (os.path.basename(path), size[0], size[2],
                                                               hi[1] - ground))


def export(out_root):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SRC.clear()
    m = build()
    objs = list(m.parts.values())
    maps = bake_maps(objs)
    finish(objs, livery(maps))
    # The fixed airframe is the root's own mesh (a child the descriptor does not list is hidden, as the MiG-29's).
    fixed = [m.parts.pop(n) for n in ("body", "wingL", "wingR", "fin")]
    _select(fixed, fixed[0])
    bpy.ops.object.join()
    root = fixed[0]
    root.name = root.data.name = "yak130"
    for name, at in m.helpers.items():
        e = bpy.data.objects.new(name, None)
        e.location = at
        bpy.context.scene.collection.objects.link(e)
        e.parent = root
    for o in m.parts.values():
        o.parent = root
    objs = [root] + list(m.parts.values())
    out = os.path.join(out_root, "yak130")
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "yak130.glb")
    _select(list(bpy.context.scene.objects), root)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False,
                              export_cameras=False, export_lights=False, export_image_format="JPEG",
                              export_jpeg_quality=90)
    _bare_jpegs(path)
    with open(os.path.join(out, "license.txt"), "w") as f:
        f.write(LICENCE)
    print("MODEL yak130 tris %d (%s)" % (sum(tris(o) for o in objs),
                                        ", ".join("%s %d" % (o.name, tris(o)) for o in objs)))
    check(path)


LICENCE = """Model Information:
* title:\tYakovlev Yak-130 in the Islamic Republic of Iran Air Force's paint
* source:\tModern IAF, tools/enemy_models/yak130.py (modern-iaf/docs/campaign-plan.md section 16.2)
* author:\tModern IAF (our own model; the markings tools/enemy_models/yak130_markings.png ours)

Model License:
* the repository's licence (LICENSE)
"""

if __name__ == "__main__":
    export(sys.argv[sys.argv.index("--") + 1])
