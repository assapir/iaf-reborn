# The prologue's missiles and drones and the David's Sling launcher as our own low-poly models
# (modern-iaf/docs/campaign-plan.md §16.2, §16.9): each missile a body of revolution with its fins and stages, each
# drone lofted, the launcher boxes on a semi-trailer; plain colours, one material per model (two materials meeting on
# one edge open a hairline crack in Godot, tools/eitam/eitam.py), each face's colour a texel of a small palette texture
# its corners all point at (Godot's glTF import leaves vertex colours off the material). True size where a source gives
# it, else read off the reference photographs (Wikimedia Commons, not shipped; docs/credits.md names them,
# campaign-plan.md §16.9 the sizes and their sources). A missile's or drone's nose along -Z (glTF), its origin at the
# middle of its length on its axis; the launcher's front along -Z, on the ground at its footprint's middle. Run once by
# hand, then committed:
#
#   blender -b --factory-startup -P tools/enemy_models/missiles.py -- shared/extra/models [name ...]
import math
import os
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

# sRGB.
PAINT = {
    "sand": (0.86, 0.79, 0.60),
    "black": (0.05, 0.05, 0.05),
    "white": (0.90, 0.90, 0.88),
    "grey": (0.62, 0.63, 0.63),
    "light_grey": (0.78, 0.79, 0.79),
    "red": (0.72, 0.08, 0.07),
    "dark_grey": (0.24, 0.22, 0.22),
    "nozzle": (0.10, 0.09, 0.09),
    "tan": (0.78, 0.70, 0.53),
    "cream": (0.86, 0.83, 0.73),
    "blue": (0.27, 0.43, 0.66),
    "tyre": (0.06, 0.06, 0.055),
    "dark": (0.12, 0.12, 0.11),
    "blue_grey": (0.60, 0.68, 0.67),
    "slate": (0.27, 0.31, 0.35),
    "fin_grey": (0.49, 0.57, 0.56),
    "silver": (0.80, 0.81, 0.80),
    "glass": (0.16, 0.12, 0.10),
    "orange": (0.72, 0.47, 0.30),
}
NAMES = list(PAINT)
CELL = 8  # palette pixels a colour: a face's corners share one UV (its cell's middle); the margin keeps the coarser
# mipmaps that a face's edge can sample (shared/util/gltf.gd filters with mipmaps) inside its own colour


def palette():
    """PAINT's colours side by side, CELL x CELL pixels each (sRGB)."""
    im = bpy.data.images.new("palette", CELL * len(NAMES), CELL)
    px = []
    for _ in range(CELL):
        for n in NAMES:
            px += [*PAINT[n], 1.0] * CELL
    im.pixels = px
    im.pack()
    return im


def material(name):
    """The one material of a model: its base colour from the palette at each face's UV."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = palette()
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


def piece(shape):
    """A primitive welded and its normals turned outwards on its own (two touching boxes welded together would make one
    shape with faces inside it): a "solid" (a body of revolution) by Blender's outside test, a "convex" one (a box, a
    fin's plate, a wheel) each face away from the piece's middle; a "flat" one (a disc) keeps the winding it is built
    with, as one face has no inside to test against."""

    def wrap(build):
        def run(self, *a, **k):
            self.bm.verts.ensure_lookup_table()
            self.bm.faces.ensure_lookup_table()
            nv, nf = len(self.bm.verts), len(self.bm.faces)
            build(self, *a, **k)
            self.bm.verts.ensure_lookup_table()
            if shape == "flat":
                return
            bmesh.ops.remove_doubles(self.bm, verts=list(self.bm.verts[nv:]), dist=1e-5)
            self.bm.faces.ensure_lookup_table()
            faces = list(self.bm.faces[nf:])
            if shape == "solid":
                bmesh.ops.recalc_face_normals(self.bm, faces=faces)
                return
            vs = {v for f in faces for v in f.verts}
            mid = sum((v.co for v in vs), Vector()) / len(vs)
            for f in faces:
                f.normal_update()
                if f.normal.dot(f.calc_center_median() - mid) < 0:
                    f.normal_flip()

        return run

    return wrap


class Part:
    """One mesh in Blender's frame (x right, y forward, z up), metres; each face painted one of PAINT through the
    palette (radars.py's Part paints by material; one material here)."""

    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def face(self, pts, paint, smooth=False):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        f.smooth = smooth
        uv = ((NAMES.index(paint) + 0.5) / len(NAMES), 0.5)
        for lp in f.loops:
            lp[self.uv].uv = uv
        return f

    @piece("solid")
    def revolve(self, profile, n=16, axis_z=0.0, x0=0.0):
        """A body of revolution about the y axis: `profile` [(y, r, paint)] from the nose back, each band painted
        its fore station's paint (a pair: the right half, x > 0, and the left); the ends closed where r > 0. A
        fourth value moves that station's ring up (m; a drooped nose)."""
        rings = []
        for y, r, *rest in profile:
            z = axis_z + (rest[1] if len(rest) > 1 else 0.0)
            rings.append([(x0 + r * math.cos(2 * math.pi * (i + 0.5) / n), y,
                           z + r * math.sin(2 * math.pi * (i + 0.5) / n)) for i in range(n)])
        for k in range(len(profile) - 1):
            a, b, band = rings[k], rings[k + 1], profile[k][2]
            if profile[k][1] == 0 and profile[k + 1][1] == 0:
                continue
            for i in range(n):
                j = (i + 1) % n
                paint = band
                if isinstance(band, tuple):
                    paint = band[0] if math.cos(2 * math.pi * (i + 1) / n) > 0 else band[1]
                if profile[k][1] == 0:
                    self.face([a[0], b[j], b[i]], paint, True)
                elif profile[k + 1][1] == 0:
                    self.face([a[i], a[j], b[0]], paint, True)
                else:
                    self.face([a[i], a[j], b[j], b[i]], paint, True)
        for k, rev in ((0, True), (len(profile) - 1, False)):
            if profile[k][1] > 0:
                ring = rings[k][::-1] if rev else rings[k]
                band = profile[k][2]
                self.face(ring, band[0] if isinstance(band, tuple) else band)

    @piece("flat")
    def disc(self, y, r, paint, n=12):
        """A flat disc facing aft at y (a nozzle's dark mouth just behind the body's end)."""
        self.face([(r * math.cos(2 * math.pi * i / n), y, r * math.sin(2 * math.pi * i / n)) for i in range(n)], paint)

    @piece("flat")
    def disc_at(self, y, r, paint, z=0.0, facing=1, n=10):
        """A flat disc at y centred `z` up, facing forward (facing 1) or aft (-1): an intake's dark mouth."""
        pts = [(r * math.cos(2 * math.pi * i / n), y, z + r * math.sin(2 * math.pi * i / n)) for i in range(n)]
        self.face(pts[::-1] if facing > 0 else pts, paint)

    @piece("convex")
    def plate(self, outline, normal_axis, thick, paint):
        """A flat plate: `outline` [(u, v)] in its plane, extruded `thick` m about it along `normal_axis` (a
        function (u, v, w) -> point)."""
        n = len(outline)
        top = [normal_axis(u, v, thick / 2) for u, v in outline]
        bot = [normal_axis(u, v, -thick / 2) for u, v in outline]
        self.face(top, paint)
        self.face(bot[::-1], paint)
        for i in range(n):
            j = (i + 1) % n
            self.face([bot[i], bot[j], top[j], top[i]], paint)

    def fins(self, root_le, root_te, tip_le, tip_te, r_root, span, thick, paint, count=4, roll=45.0, axis_z=0.0):
        """`count` trapezoid fins round the y axis: the root on the body at radius r_root from y=root_le back to
        root_te, the tip `span` m out from tip_le to tip_te (y, the nose forward); the first at `roll` degrees from
        the right (x) towards up."""
        for k in range(count):
            a = math.radians(roll + 360.0 * k / count)
            out = (math.cos(a), math.sin(a))
            side = (-math.sin(a), math.cos(a))

            def pt(u, v, w, out=out, side=side):
                # u: along y; v: out from the axis; w: across the fin
                return (out[0] * v + side[0] * w, u, axis_z + out[1] * v + side[1] * w)

            r_in = r_root * 0.9  # into the body, so no gap shows at its curve
            self.plate([(root_le, r_in), (tip_le, r_root + span), (tip_te, r_root + span), (root_te, r_in)],
                       pt, thick, paint)

    @piece("convex")
    def wheel(self, x, y, r, w, sides=12):
        """A wheel at (x, y) on the ground, its axle along x."""
        ring = [(r * math.cos(2 * math.pi * (i + 0.5) / sides), r * math.sin(2 * math.pi * (i + 0.5) / sides))
                for i in range(sides)]
        self.plate(ring, lambda u, v, t: (x + t, y + u, r + v), w, "tyre")

    @piece("convex")
    def box(self, centre, size, paint):
        c, h = centre, [s / 2 for s in size]
        v = [(c[0] + sx * h[0], c[1] + sy * h[1], c[2] + sz * h[2]) for sx in (-1, 1) for sy in (-1, 1)
             for sz in (-1, 1)]
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.face([v[i] for i in f], paint)

    def obj(self, name):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        me.materials.append(material(name))
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def stations(length, prof):
    """A profile given from the nose back as [(x, r, paint)] in any unit, x from the nose; scaled to `length` m and
    turned to y (the nose at +length/2)."""
    k = length / prof[-1][0]
    return [(length / 2 - x * k, r * k, *rest) for x, r, *rest in prof]


# Kheibar Shekan: Iran publishes no size; Wikipedia quotes 10.5 x 0.8 m (two Iranian news sites) and 11.8 x 0.81 m (a
# German estimate). The shape read off "Kheybar Shekan missile system.jpg" (side view, 2022 parade), in its own pixels
# at 200 %: the black cap, the two cones of the nose, the cylinder, four nose fins and four tail fins in an X; its
# length there is 14.1 diameters, so 11.4 m on the 0.81 m (inferred). Sand all over, the nose cap black.
def kheibar_shekan():
    p = Part()
    px = [(0, 0, "black"), (7, 10, "black"), (32, 17, "sand"), (162, 34, "sand"), (352, 62, "sand"),
          (1752, 62, "sand")]
    prof = stations(11.4, px)
    p.revolve(prof, n=20)
    k = 11.4 / 1752
    y = lambda x: 11.4 / 2 - x * k  # noqa: E731
    r = 62 * k
    p.fins(y(1492), y(1752), y(1612), y(1752), r, 55 * k, 0.025, "sand")
    p.fins(y(332), y(382), y(362), y(379), r, 62 * k, 0.02, "sand")
    p.disc(y(1752) - 0.005, r * 0.75, "nozzle")
    return p.obj("kheibar_shekan")


# Arrow 2: 7.0 m and the booster's 0.8 m (Wikipedia: 6.8-7 m; the booster 3.45 m, the sustainer 0.75 m, the kill vehicle
# 2.75 m), the stations read off "Arrow 2 Missile experiment 2020 1.jpg" (from below its side, turned upright; 127 px a
# metre at 60 %): the grey radome, the light kill vehicle with its four small delta fins at its aft end, the straight
# flare of the sustainer to the booster (red on its right half, as both photographs show), the booster's red band at its
# foot. The photograph's booster comes to 3.5 m, its kill vehicle and sustainer together to 3.45 m as Wikipedia's; the
# kill vehicle is 0.36 of the booster across there (0.29 m), so Wikipedia's 0.5 m second stage is taken as the flare's
# middle. The colours by day after "Arrow anti-ballistic missile launch.jpg" (MDA).
def arrow2():
    p = Part()
    px = [(0, 0, "grey"), (67, 0.14 * 127, "light_grey"), (180, 0.15 * 127, "white"), (264, 0.16 * 127, "white"),
          (270, 0.225 * 127, ("red", "white")), (437, 0.40 * 127, "white"),
          (862, 0.40 * 127, "red"), (887, 0.40 * 127, "red")]
    prof = stations(7.0, px)
    p.revolve(prof, n=16)
    k = 7.0 / 887
    y = lambda x: 7.0 / 2 - x * k  # noqa: E731
    p.fins(y(222), y(266), y(252), y(266), 0.15 * 127 * k, 0.17, 0.015, "light_grey", roll=0.0)
    p.disc(y(887) - 0.005, 0.30, "nozzle")
    return p.obj("arrow2")


# Arrow 3: 0.53 m, the 21-inch tube it fits (CSIS); no length is published. Its shape and length in diameters from two
# pictures that agree: MDA's frame of its launch on 25 February 2013 ("Arrow-3 Feb-25-2013.jpg": the cone 2.5, the whole
# to the flame 9.9 diameters) and the full-size display at ILA 2024 ("Arrow 3, ILA 2024, Schoenefeld (ILA45487).jpg",
# nearly square on: the cone 2.86 and its small step to the body, the body to the display's striped foot 10.1); so 10
# diameters, 5.3 m (inferred). The long ogive of the kill vehicle's shroud, the body, the stage joint; no fins; the
# display's striped flare is its stand (the launch frame shows none). Dark grey as in that launch frame under an
# overcast sky (the body's tone 0.31 there against the sky's 0.77) and in the IAF's launch at dusk
# ("IAF-Arrow-3-חץ-px1066x666.jpg"); the display is white, a show finish.
def arrow3():
    p = Part()
    d = 0.53
    p.revolve(stations(5.3, [(0, 0, "dark_grey"), (0.7 * d, 0.15 * d, "dark_grey"), (1.4 * d, 0.28 * d, "dark_grey"),
                             (2.1 * d, 0.40 * d, "dark_grey"), (2.75 * d, 0.47 * d, "dark_grey"),
                             (2.75 * d, 0.5 * d, "dark_grey"), (10 * d, 0.5 * d, "dark_grey")]), n=16)
    p.disc(-5.3 / 2 - 0.005, 0.4 * d, "nozzle")
    return p.obj("arrow3")


# Stunner (David's Sling): 4.95 m with its booster, the kill vehicle 3.38 m (Wikipedia, estimated); the rest read off
# Rafael's full-size display ("Reuven Rivlin visit to Rafael, March 2018 (5343).jpg", 228 px a metre): the booster 0.305
# m (Wikipedia) and 68 px there; the kill vehicle 35 px, 0.16 m (Wikipedia's 0.23 m estimate is wider than the display;
# the display wins); the metal tip and the drooped, asymmetric nose ("asymmetric kill vehicle"), four canards behind it,
# two rows of four small fins at the kill vehicle's aft end, the cone to the booster, its joint ring and its four tail
# fins; the spans after Wikipedia's 0.46 m and 0.48 m. White all over, the tip metal.
def stunner():
    p = Part()
    r, rb = 0.08, 0.1525
    p.revolve(stations(4.95, [(0, 0, "grey", -0.05), (0.09, 0.03, "white", -0.04), (0.18, 0.06, "white", -0.02),
                              (0.30, r, "white"), (3.40, r, "white"), (3.50, rb, "white"), (4.95, rb, "white")]))
    y = lambda x: 4.95 / 2 - x  # noqa: E731
    p.fins(y(0.88), y(1.05), y(0.98), y(1.05), r, 0.14, 0.012, "white", roll=0.0)
    p.fins(y(3.00), y(3.16), y(3.08), y(3.16), r, 0.06, 0.010, "white", roll=0.0)
    p.fins(y(3.20), y(3.40), y(3.36), y(3.40), r, 0.10, 0.010, "white", roll=0.0)
    p.fins(y(4.58), y(4.95), y(4.85), y(4.95), rb, 0.09, 0.012, "white", roll=0.0)
    p.disc(y(4.95) - 0.005, rb * 0.7, "nozzle")
    return p.obj("stunner")


# Shahed-238: 3.5 m long and 3 m across (CSIS Missile Threat), the jet Shahed-136 (CSIS; Army Recognition: the same
# airframe). Read off "August 2024 National Aerospace Park tour for journalists (20).jpg" (from in front of its nose,
# low): the round nose and the fuselage, the cropped delta wing set high on it, the winglets standing up at the tips
# (the Shahed-136 beside it in "(22)" has them hanging down), the air intake on the spine over the tail, its mouth open
# forward; black ("a black paint scheme", CSIS). The fuselage 0.43 m across at the nose, 0.5 m at the wing's root, and
# the planform's stations inferred, then fitted to that picture from its camera (solved from the wing tips, the
# winglets, the intake, the wing's root and the nose). The jet's nozzle at the tail.
def shahed238():
    p = Part()
    r = 0.25
    p.revolve(stations(3.5, [(0, 0, "black"), (0.02, 0.11, "black"), (0.07, 0.16, "black"), (0.17, 0.19, "black"),
                             (0.35, 0.205, "black"), (0.9, 0.215, "black"), (1.3, r, "black"), (3.2, r, "black"),
                             (3.5, 0.15, "black")]), n=16)
    y = lambda x: 3.5 / 2 - x  # noqa: E731
    z = 0.12  # the wing's plane, high on the fuselage
    le, te, tip_le, half = 1.3, 3.4, 3.0, 1.5
    p.plate([(y(le), 0), (y(tip_le), half), (y(te), half), (y(te), -half), (y(tip_le), -half)],
            lambda u, v, w: (v, u, z + w), 0.04, "black")
    for sx in (-1, 1):  # the winglets, up
        p.plate([(y(tip_le), 0), (y(tip_le + 0.25), 0.35), (y(te), 0.35), (y(te), 0)],
                lambda u, v, w, sx=sx: (sx * half + w, u, z + v), 0.03, "black")
    # the dorsal intake: a half-round duct on the spine, faired back into it, its mouth dark
    p.revolve([(y(2.55), 0.13, "black"), (y(3.3), 0.13, "black"), (y(3.45), 0.02, "black")], n=10, axis_z=r - 0.02)
    p.disc_at(y(2.55) + 0.005, 0.11, "nozzle", z=r - 0.02, facing=1)
    p.disc(y(3.5) - 0.005, 0.11, "nozzle")
    return p.obj("shahed238")


# David's Sling's launcher: no size is published (CSIS); up to 12 Stunners (CSIS). Its layout read off three pictures:
# MDA's "David-Sling-0016.jpg" (a launch, from above its left side), "U.S., Israeli Officials Visit Juniper Cobra 2016
# (24630139273).jpg" (its right side, near) and Rafael's scale model in "SecDef Austin visit to Israel April 2021
# (51112419775).jpg": a semi-trailer, its gooseneck high at the front with a low and a tall box (the power unit) on it;
# behind them the pack standing upright, square canisters three along the trailer and four across (12; each side shows
# three lettered faces, the tops four rows), their tops level (the steps in the Juniper Cobra picture and the scale
# model are their perspective: the nearer, the higher); the low deck behind with small boxes, the erector's strut and
# two axles at the rear; the canisters stand at the deck's height on a lower frame that reaches down near the ground
# (all three). Sizes from the canisters: each 0.52 m square (it holds the Stunner's 0.48 m fin span) and 5.15 m tall for
# the 4.95 m Stunner (inferred); the trailer 11 m; the rest fitted to David-Sling-0016.jpg from its camera (solved from
# the wheels, the deck's end, the front box and the pack's top). Tan, the canisters cream with blue bands near their
# ends.
CAN = 0.52
CAN_H = 5.15
FOOT = 1.0  # the canisters' feet, on the pack's lower frame in its well through the deck
DECK = 1.25  # the low deck's top
NECK = 1.35  # the gooseneck's top


def davids_sling_launcher():
    p = Part()
    # Blender y forward: the trailer from its front at y = 11 to its tail at 0 (moved to the middle on export).
    p.box((0, 9.4, NECK - 0.2), (2.5, 3.2, 0.4), "tan")  # gooseneck
    p.box((0, 10.1, NECK + 0.9), (2.4, 1.7, 1.8), "tan")  # the low box
    p.box((0, 8.65, NECK + 1.05), (2.36, 1.2, 2.1), "tan")  # the power unit
    p.box((0, 4.5, DECK - 0.25), (2.5, 9.0, 0.5), "tan")  # the low deck
    for x in (-0.9, 0.9):
        p.box((x, 8.9, 0.6), (0.18, 0.18, 0.9), "dark")  # landing legs
        p.box((x, 8.9, 0.1), (0.4, 0.4, 0.06), "dark")
    # the pack: 3 along x 4 across, standing on its frame over the deck's front
    y0 = 6.9
    for i in range(3):  # along, from the rear
        for j in range(4):  # across
            x = (j - 1.5) * (CAN + 0.04)
            y = y0 + i * (CAN + 0.04)
            top = FOOT + CAN_H
            p.box((x, y, (FOOT + top) / 2), (CAN, CAN, top - FOOT), "cream")
            for z in (top - 0.55, FOOT + 0.25):
                p.box((x, y, z), (CAN + 0.02, CAN + 0.02, 0.14), "blue")
            TOPS.append((x, y, top))
    for z in (FOOT + 1.5, FOOT + 3.5):  # the pack's frame bands
        p.box((0, y0 + CAN + 0.04, z), (4 * CAN + 0.3, 3 * CAN + 0.3, 0.16), "tan")
    p.box((0, y0 + CAN + 0.04, FOOT - 0.1), (4 * CAN + 0.3, 3 * CAN + 0.3, 0.2), "tan")
    p.box((0, y0 + CAN + 0.04, (FOOT + 0.25) / 2), (4 * CAN + 0.1, 3 * CAN + 0.1, FOOT - 0.25), "dark")  # lower frame
    # the erector's strut, from the deck behind the pack up to its frame
    p.plate([(4.8, DECK), (5.1, DECK), (y0 - 0.25, DECK + 3.3), (y0 - 0.45, DECK + 3.3)],
            lambda u, v, w: (w + 0.6, u, v), 0.16, "dark")
    p.plate([(4.8, DECK), (5.1, DECK), (y0 - 0.25, DECK + 3.3), (y0 - 0.45, DECK + 3.3)],
            lambda u, v, w: (w - 0.6, u, v), 0.16, "dark")
    for y, l in ((4.2, 1.2), (3.0, 0.8), (1.6, 1.0)):  # small boxes on the deck
        p.box((0.5, y, DECK + 0.3), (1.0, l, 0.6), "tan")
    for y in (1.0, 2.3):  # two axles, twin wheels
        for x in (-0.95, 0.95):
            p.wheel(x, y, 0.5, 0.55)
    return p.obj("davids_sling_launcher")


# The enemy sites' missiles as they fly (docs/ai.md §15.4), their fins open. Each photograph below is a side view whose
# stations were read off it in its own pixels and scaled to the published length.

# 48N6E2: 7.5 m long, 0.519 m across, 1.134 m over its fins (missilery.info). No openly licensed photograph of it out
# of its tube was found: four fins at the tail alone, the ogive nose and the grey paint after the cutaway of its
# predecessor in its tube, "Транспортно-пусковой контейнер с ЗУР 5В55 ЗРК С-300П - Парка Патриот 01.jpg"; the fins'
# outline inferred.
def m48n6e2():
    p = Part()
    r = 0.519 / 2
    y = lambda x: 7.5 / 2 - x  # noqa: E731
    p.revolve(stations(7.5, [(0, 0, "slate"), (0.06, 0.03, "slate"), (0.35, 0.105, "light_grey"),
                             (0.75, 0.175, "light_grey"), (1.2, 0.232, "light_grey"), (1.65, r, "blue_grey"),
                             (2.9, r, "slate"), (2.94, r, "blue_grey"), (5.2, r, "slate"), (5.24, r, "blue_grey"),
                             (7.3, r, "blue_grey"), (7.5, 0.22, "blue_grey")]), n=18)
    p.fins(y(6.72), y(7.36), y(7.04), y(7.36), r, (1.134 - 0.519) / 2, 0.022, "fin_grey")
    p.disc(y(7.5) - 0.005, 0.17, "nozzle")
    return p.obj("m48n6e2")


# 9M331: 2.898 m long, 0.235 m across (Great Russian Encyclopedia), 0.65 m over its wings (Wikipedia, "Tor missile
# system"). Read off "9M330 surface-to-air missile of Tor system.jpg" (the 9M331 differs from it only in its striking
# elements, missilery.info): the dark pointed nose, the four swept canards behind it, the plain grey body with its joints and the
# four broad swept wings at the tail.
def m9m331():
    p = Part()
    r = 0.235 / 2
    y = lambda x: 2.898 / 2 - x  # noqa: E731
    p.revolve(stations(2.898, [(0, 0, "silver"), (0.06, 0.026, "slate"), (0.27, 0.085, "blue_grey"),
                               (0.55, r, "blue_grey"), (1.27, r, "slate"), (1.285, r, "blue_grey"),
                               (2.36, r, "slate"), (2.375, r, "blue_grey"), (2.80, r, "blue_grey"),
                               (2.898, 0.1, "blue_grey")]), n=16)
    p.fins(y(0.32), y(0.58), y(0.45), y(0.62), 0.09, 0.15, 0.012, "fin_grey", roll=0.0)
    p.fins(y(2.40), y(2.84), y(2.55), y(2.86), r, (0.65 - 0.235) / 2, 0.012, "blue_grey", roll=0.0)
    for sx in (-1, 1):
        p.box((sx * r * 0.7, y(1.0), r * 0.7), (0.045, 0.28, 0.035), "orange")  # the fuze's windows
    p.disc(y(2.898) - 0.003, 0.075, "nozzle")
    return p.obj("m9m331")


# 9M39: 1.574 m long, 72 mm across (Wikipedia, "9K38 Igla"). Read off "SA-18 misil y lanzador.jpg": the needle ahead
# of the round seeker window, the two canards in their black band, the bare joint, the second black band, the boat tail
# and the four black tail fins. The launch charge behind them stays at the launcher, so it is left out in flight.
def m9m39():
    p = Part()
    r = 0.036
    y = lambda x: 1.574 / 2 - x  # noqa: E731
    p.revolve([(y(0), 0.004, "dark"), (y(0.066), 0.004, "dark")], n=5)
    p.revolve(stations(1.574, [(0.066, 0, "glass"), (0.071, 0.017, "glass"), (0.084, 0.026, "light_grey"),
                               (0.13, r, "light_grey"), (0.315, r, "black"), (0.34, r, "light_grey"), (0.57, r, "orange"),
                               (0.61, r, "silver"), (0.635, r, "black"), (0.66, r, "light_grey"),
                               (1.33, r, "light_grey"), (1.43, 0.024, "black"), (1.5, 0.024, "black"),
                               (1.574, 0.026, "black")]), n=12)
    p.fins(y(0.335), y(0.375), y(0.35), y(0.375), r, 0.028, 0.003, "silver", count=2, roll=0.0)
    p.fins(y(1.395), y(1.49), y(1.40), y(1.49), 0.024, 0.045, 0.004, "black", roll=45.0)
    p.disc(y(1.574) - 0.002, 0.018, "nozzle")
    return p.obj("m9m39")


# 9M32M: 1.44 m long, 72 mm across, 0.3 m over its fins (Wikipedia, "9K32 Strela-2"). Read off "SA-7b.jpg" and
# "SA-7b components.jpg": the slim nose with its round seeker window, the black band, the two canards behind it, the
# grey body, the dark band at its end and the four fins swung out behind it, swept back.
def m9m32m():
    p = Part()
    r = 0.036
    y = lambda x: 1.44 / 2 - x  # noqa: E731
    p.revolve(stations(1.44, [(0, 0, "glass"), (0.006, 0.018, "glass"), (0.02, 0.027, "silver"),
                              (0.12, r, "silver"), (0.195, r, "black"), (0.215, r, "silver"), (0.50, r, "black"),
                              (0.505, r, "light_grey"), (1.25, r, "slate"), (1.285, r, "light_grey"),
                              (1.35, r, "dark"), (1.44, 0.024, "dark")]), n=12)
    p.fins(y(0.235), y(0.265), y(0.245), y(0.265), r, 0.032, 0.003, "silver", count=2, roll=90.0)
    p.fins(y(1.355), y(1.395), y(1.40), y(1.44), r * 0.8, 0.15 - r * 0.8, 0.003, "slate", roll=45.0)
    p.disc(y(1.44) - 0.002, 0.018, "nozzle")
    return p.obj("m9m32m")


TOPS = []

MODELS = {"kheibar_shekan": kheibar_shekan, "shahed238": shahed238, "arrow2": arrow2, "arrow3": arrow3,
          "stunner": stunner, "davids_sling_launcher": davids_sling_launcher,
          "m48n6e2": m48n6e2, "m9m331": m9m331, "m9m39": m9m39, "m9m32m": m9m32m}

SITE_MISSILES = ("m48n6e2", "m9m331", "m9m39", "m9m32m")


def export(name, out_root):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    o = MODELS[name]()
    if name.endswith("_launcher"):
        ys = [v.co.y for v in o.data.vertices]
        mid = (min(ys) + max(ys)) / 2
        o.data.transform(Matrix.Translation((0, -mid, 0)))
        for x, y, z in TOPS:  # the canisters' mouths, for the launches (glTF: x, z up, -y)
            print("TOP %.3f %.3f %.3f" % (x, z, -(y - mid)))
    out = os.path.join(out_root, name)
    os.makedirs(out, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB",
                              export_animations=False, export_cameras=False, export_lights=False)
    with open(os.path.join(out, "license.txt"), "w") as f:
        f.write(LICENCE % (name, "docs/ai.md section 15.4" if name in SITE_MISSILES else "modern-iaf/docs/campaign-plan.md section 16.9"))
    ws = [o.matrix_world @ v.co for v in o.data.vertices]
    size = [max(w[i] for w in ws) - min(w[i] for w in ws) for i in range(3)]
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    print("MODEL %s tris %d size x %.2f y %.2f z %.2f" % (name, tris, *size))


LICENCE = """Model Information:
* title:	%s, low poly
* source:	Modern IAF, tools/enemy_models/missiles.py (%s)
* author:	Modern IAF (our own model)

Model License:
* the repository's licence (LICENSE)
"""

if __name__ == "__main__":  # tools/stores/own_stores.py builds with Part
    args = sys.argv[sys.argv.index("--") + 1:]
    for n in args[1:] or MODELS:
        export(n, args[0])
