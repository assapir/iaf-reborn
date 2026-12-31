# The Python 4, the EL/L-8222 jamming pod and the Pathfinder navigation pod as our own models (docs/aircraft-models.md
# §5.6): exterior shapes only, read off photographs, at the sizes their sources publish. Built with the prologue
# missiles' parts (tools/enemy_models/missiles.py): plain colours, one material a model, the nose along -Z (glTF).
# Run once by hand, then committed:
#
#   blender -b --factory-startup -P tools/stores/own_stores.py -- shared/extra/models/stores [name ...]
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../enemy_models"))
import missiles  # noqa: E402
from missiles import Part, piece  # noqa: E402

missiles.PAINT.update({
    "dome": (0.86, 0.85, 0.79),
    "collar": (0.50, 0.51, 0.52),
    "seeker": (0.29, 0.29, 0.30),
    "metal": (0.60, 0.61, 0.62),
    "motor": (0.36, 0.35, 0.35),
    "band": (0.15, 0.15, 0.16),
    "wing": (0.31, 0.30, 0.30),
    "pod": (0.84, 0.84, 0.81),
    "pod_line": (0.58, 0.58, 0.56),
    "radome": (0.20, 0.16, 0.13),
    "radome_in": (0.09, 0.075, 0.065),
    "sky_grey": (0.50, 0.54, 0.57),
    "sky_line": (0.33, 0.36, 0.39),
    "amber": (0.80, 0.52, 0.16),
})
missiles.NAMES[:] = list(missiles.PAINT)


class Store(Part):
    @piece("convex")
    def blade(self, root, tip, r_in, r_out, thick, roll, paint):
        """A fin of diamond section: `root` and `tip` its (leading, trailing) edge stations (y) at radii r_in and
        r_out, its ridge `thick` m across at the root and a third of that at the tip, at `roll` degrees from the
        right towards up."""
        a = math.radians(roll)
        ends = []
        for (le, te), r, t in ((root, r_in, thick), (tip, r_out, thick / 3)):
            mid = (le + te) / 2
            ends.append([(r * math.cos(a) - w * math.sin(a), y, r * math.sin(a) + w * math.cos(a))
                         for y, w in ((le, 0), (mid, t / 2), (te, 0), (mid, -t / 2))])
        self.face(ends[0], paint)
        self.face(ends[1][::-1], paint)
        for i in range(4):
            j = (i + 1) % 4
            self.face([ends[0][i], ends[0][j], ends[1][j], ends[1][i]], paint)

    @piece("solid")
    def loft(self, sections, paints):
        """A skin through `sections` [[(x, y, z)]] of as many points each, closed at both ends; paints[k] the skin
        behind section k, the last one the aft end's."""
        n = len(sections[0])
        for k in range(len(sections) - 1):
            for i in range(n):
                j = (i + 1) % n
                self.face([sections[k][i], sections[k][j], sections[k + 1][j], sections[k + 1][i]], paints[k])
        self.face(sections[0], paints[0])
        self.face(sections[-1][::-1], paints[-1])

    @piece("solid")
    def skin(self, outline, half, paints):
        """`outline` [(y, z)] seen from the side, drawn out to x = -half .. half; paints[i] its edge from point i."""
        n = len(outline)
        sides = [[(x, y, z) for y, z in outline] for x in (-half, half)]
        self.face(sides[0], paints[0])
        self.face(sides[1][::-1], paints[0])
        for i in range(n):
            j = (i + 1) % n
            self.face([sides[0][i], sides[0][j], sides[1][j], sides[1][i]], paints[i])

    @piece("flat")
    def quad(self, pts, paint):
        self.face(pts, paint)


# Python 4: 3.00 m, 0.16 m and a 0.50 m span (Wikipedia). The stations and radii read off "Rafael Python 4.jpg" (a round
# on Baz 957, from ahead of its nose; its camera solved from the fins' tips and the body's edges, which gives 0.35 m from
# the axis to the second row's tips: the 0.50 m span is the X's width across) with the forebody of "Misil Rafael Python
# 4.jpg" and the planform of "Python-4-and-5.png": the near full-width dome, two close rows of swept canards in an X, a
# pair of roll fins standing upright behind them, the clamped joint, the ringed motor, a strake ahead of each swept rear
# wing. The rear wings, blurred there, take the same span. Its tail stands where the Python 5's does on the shared
# launcher, the axis on the rail's point.
def pyth4():
    p = Store()
    r = 0.08
    y0 = 1.81
    dome = [(0.070 * (1 - math.cos(math.radians(a))), 0.070 * math.sin(math.radians(a)), "dome")
            for a in (0, 18, 36, 54, 72, 90)]
    prof = dome + [(0.070, 0.073, "collar"), (0.12, 0.079, "collar"), (0.17, r, "seeker"), (0.83, r, "band"), (0.836, r, "metal"),
                   (0.88, r + 0.004, "collar"), (1.05, r + 0.004, "metal"), (1.055, r, "collar"),
                   (1.20, r, "band"), (1.215, r, "motor")]
    for x in (1.52, 1.72, 1.92, 2.12, 2.32):
        prof += [(x, r, "band"), (x + 0.012, r, "motor")]
    prof += [(2.82, r, "band"), (2.85, r * 0.93, "band")]
    p.revolve([(y0 - x, *rest) for x, *rest in prof], n=24)
    p.disc(y0 - 2.855, r * 0.7, "nozzle", n=16)

    def fin(root, tip, out, thick, roll, paint):
        p.blade([y0 - x for x in root], [y0 - x for x in tip], r * 0.92, out, thick, roll, paint)

    for k in range(4):
        roll = 45 + 90 * k
        fin((0.075, 0.235), (0.268, 0.276), 0.272, 0.014, roll, "metal")
        fin((0.315, 0.545), (0.555, 0.565), 0.354, 0.016, roll, "metal")
        fin((1.50, 2.47), (1.62, 2.47), r + 0.045, 0.008, roll, "motor")
        fin((2.47, 2.83), (2.76, 3.00), 0.354, 0.016, roll, "wing")
        a = math.radians(90 * k)  # the clamp's bolts
        for dy in (0.045, -0.045):
            p.box((math.cos(a) * (r + 0.008), y0 - 0.965 + dy, math.sin(a) * (r + 0.008)), (0.018,) * 3, "metal")
    for roll in (90, 270):
        fin((0.62, 0.685), (0.65, 0.68), 0.253, 0.010, roll, "metal")
    for x in HANGERS:
        p.box((0, y0 - x, r + 0.005), (0.03, 0.07, 0.02), "motor")
    return p.obj("pyth4")


HANGERS = (0.98, 2.065)  # the Python 5's, the same launcher


# EL/L-8222: 2.40 m by 0.19 by 0.24 m (Elta's data sheet); the shape read off the data sheet's one picture: a long box
# section with a rounded top, two lugs 14 in apart and a connector ahead of them, shallow pads under the lugs, a row of
# fasteners along its lower edge, the belly stepping up near the aft end, which a dark plate closes, and the dark
# radome at the other end, forked into a lip above and one below. The taller side upright and the radome forward are
# inferred.
def ell8222():
    p = Store()
    w, h, half = 0.095, 0.12, 1.20
    face = half - 0.27  # the radome's joint

    def section(y, bottom=-h, k=1.0):
        c, pts = 0.035, []
        for a in (0, 30, 60, 90):
            t = math.radians(a)
            pts.append((k * (w - c + c * math.cos(t)), y, h - c + c * math.sin(t)))
        pts += [(-x, y, z) for x, _, z in pts[::-1]]
        b = 0.012
        return pts + [(-k * w, y, bottom + b), (-k * (w - b), y, bottom), (k * (w - b), y, bottom),
                      (k * w, y, bottom + b)]

    step = -h + 0.065
    ys = [(face, -h), (face - 0.012, -h), (face - 0.018, -h), (0.30, -h), (0.294, -h), (-0.45, -h), (-0.456, -h),
          (-0.86, -h), (-0.95, step), (-half + 0.02, step), (-half, step)]
    p.loft([section(y, b) for y, b in ys],
           ["pod", "pod_line", "pod", "pod_line", "pod", "pod_line", "pod", "pod", "pod", "band", "band"])
    # The radome: one outline from the side across the pod's width, two lips and the lobe between them.
    out = [(face, h - 0.004), (half - 0.03, h - 0.002), (half, h - 0.018), (half - 0.005, h - 0.045),
           (half - 0.10, 0.045), (half - 0.115, 0.03), (half - 0.09, 0.0), (half - 0.115, -0.03),
           (half - 0.10, -0.045), (half - 0.005, -h + 0.045), (half, -h + 0.018), (half - 0.03, -h + 0.002),
           (face, -h + 0.004)]
    p.skin(out, w - 0.004, ["radome"] * 3 + ["radome_in"] * 6 + ["radome"] * 4)
    mid = -0.12  # the lugs' middle, aft of the pod's
    for s in (-1, 1):
        y = mid + s * 0.178
        p.box((0, y, h + 0.006), (0.07, 0.10, 0.012), "pod_line")
        for x in (-0.017, 0.017):
            p.box((x, y, h + 0.030), (0.010, 0.022, 0.040), "metal")
        p.box((0, y, h + 0.053), (0.044, 0.022, 0.012), "metal")
        for x in (-w, w):
            p.box((x, y, h - 0.055), (0.012, 0.11, 0.022), "pod_line")
    p.box((0, 0.46, h + 0.008), (0.06, 0.09, 0.02), "metal")
    for x in (-w, w):  # the fasteners
        for i in range(18):
            p.box((x, face - 0.07 - i * 0.097, -h + 0.028), (0.004, 0.014, 0.014), "pod_line")
    bmesh.ops.translate(p.bm, verts=p.bm.verts, vec=(0, 0, 0.061))  # its top where ecmpod.glb's is: a pod hangs by it
    return p.obj("ell8222")


# Pathfinder: 1.9812 m and 0.2476 m (Forecast International). The shape read off photographs of Taiwan's F-16As with it on
# the left chin station: a plain slim cylinder, its rounded nose cut flat round one square amber window, a dark ring
# two thirds aft and the tail tapering behind it, on a deep plain pylon swept at its front. The pylon's top follows the
# F-16's intake as the AN/AAQ-13's does (lantirn.glb); the stations and the pylon's depth (0.20 m outboard) are inferred.
# Then painted by store_paint.py.
def pathfinder():
    p = Store()
    r, half = 0.1238, 0.9906
    prof = [(half, 0.078, "sky_grey"), (half - 0.006, 0.090, "sky_grey"), (half - 0.03, 0.109, "sky_grey"),
            (half - 0.07, 0.121, "sky_grey"), (half - 0.11, r, "sky_grey"), (0.62, r, "sky_line"),
            (0.614, r, "sky_grey"), (0.10, r, "sky_line"), (0.094, r, "sky_grey"), (-0.33, r, "band"),
            (-0.36, r, "sky_grey"), (-0.55, r, "sky_line"), (-0.556, r, "sky_grey"), (-0.75, 0.112, "sky_grey"),
            (-0.90, 0.092, "sky_grey"), (-0.97, 0.076, "sky_grey"), (-half, 0.062, "band")]
    p.revolve(prof, n=28)
    for s, y, paint in ((0.104, half + 0.001, "sky_line"), (0.090, half + 0.002, "amber")):
        h = s / 2
        p.quad([(-h, y, -h), (-h, y, h), (h, y, h), (h, y, -h)], paint)
    # The pylon, x outboard on the jet's left (-) to inboard: its foot in the pod, its top under the intake's curve.
    top = 0.41
    w = 0.075

    def rib(y_foot, y_top, k):
        return [(-w * k, y_foot, 0.08), (-w * k, y_top, top - 0.787 * w * k), (0, y_top, top),
                (w * k, y_top, top - 1.157 * w * k), (w * k, y_foot, 0.08)]

    p.loft([rib(0.74, 0.60, 0.15), rib(0.66, 0.52, 0.75), rib(0.55, 0.41, 1.0), rib(-0.42, -0.50, 1.0),
            rib(-0.62, -0.68, 0.15)], ["sky_grey"] * 5)
    return p.obj("pathfinder")


MODELS = {"pyth4": pyth4, "ell8222": ell8222, "pathfinder": pathfinder}


def export(name, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    o = MODELS[name]()
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB",
                              export_animations=False, export_cameras=False, export_lights=False)
    co = [v.co for v in o.data.vertices]
    size = [max(c[i] for c in co) - min(c[i] for c in co) for i in range(3)]
    print("MODEL %s tris %d size x %.3f y %.3f z %.3f"
          % (name, sum(len(f.vertices) - 2 for f in o.data.polygons), *size))


args = sys.argv[sys.argv.index("--") + 1:]
for n in args[1:] or MODELS:
    export(n, args[0])
