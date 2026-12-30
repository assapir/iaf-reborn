# The F-16I Sufa layer over the F-16 base (base.py; f16i.glb, docs/f16i.md §8): FlightGear's conformal fuel tanks
# and P&W F100 nozzle, the F-16I's spine vents, our nose and tail fairings (nose_fairings), and the paint and markings
# of F-16I 846 of 201 Squadron: its camouflage and small details (sufa_paint.py), its fin art; the game draws the number.
import math
import os

import bmesh
import bpy
import kit
import numpy as np
from mathutils import Matrix, Vector

import base
import sufa_paint
from digits import near_line
from base import bounds, fg, inside, rotate_about, skin_bvh, spine_top, transform

# The F-16I's spine (photos of 890 and 827, SOURCES.md) has the F-16D's outline but two taller grilled vents ahead
# of its blade aerial, which stands close before the fin's root (base.SP_Y_FIN; BLADE_AFT), and on each side of the tail box under the fin a round blister and
# an oblong fairing (SUFA_TAIL_FAIRINGS: y, below the top, size across / along / up, in m).
SPINE_VENTS = ([(-2.66, 0.125), (-2.84, 0.125)], 0.21, 0.17)
GLASS = ((0.17, 0.155, 0.15), 0.40)  # the canopy's smoke tint (421, 893): colour, alpha
SUFA_TAIL_FAIRINGS = [(-4.48, 0.19, (0.06, 0.20, 0.22)), (-4.18, 0.33, (0.05, 0.24, 0.15))]


def nozzle():
    return pw_nozzle()


def fg_parts(body):
    # loads_models-inner.xml's CFTTanks, at FlightGear's origin; stretched for two seats with the skin under it.
    body["CFT"] = kit.join(list(kit.import_ac(os.path.join(base.M, "Armament/External-stores/Fueltanks/CFT.ac"),
                                              prefix="cft_").values()), "CFT")


BLADE_AFT = 0.66  # m the blade aerial stands behind the F-16D's


def own_parts(body):
    body["Tail-antenna"].data.transform(Matrix.Translation((0, -BLADE_AFT, 0)))
    body["SufaAntennas"] = nose_fairings(body)


# The P&W nozzle's plates at rest (nozzle-section.xml's rotations at property 0, by the right-hand rule here): the
# petals converge to the exit.
PW_REST_DEG = 5.0


def pw_nozzle():
    """F-16.xml's PW_nozzle (nozzle.xml): 16 nozzle-section.ac sections, 22.5° apart round the engine axis, 4.617 m
    aft, each section's plates at their rest angle. nozzle.xml's far-distance cone (nozzle.ac) is left out."""
    rest = {"us1": ((0, 0, 0.49), (0, -1, 0)), "ls1": ((0, 0, 0.45), (0, -1, 0)),
            "ls2": ((0, -0.115, 0.435), (0, -0.948683, -0.316228))}
    out = {}
    for k in range(16):
        sec = kit.import_ac(os.path.join(base.M, "nozzle-section.ac"), prefix="noz%d_" % k)
        for name, (c, ax) in rest.items():
            rotate_about([sec[name]], fg(c), fg(ax), math.radians(PW_REST_DEG))
        transform(sec.values(), Matrix.Translation(fg((4.617, 0, 0))) @
                  Matrix.Rotation(math.radians(22.5 * k), 4, fg((1, 0, 0))))
        out.update({"noz%d_%s" % (k, n): o for n, o in sec.items()})
    ring = next(o for o in kit.scene().objects if any(m and m.name.startswith("ac_nozzle-ring") for m in o.data.materials))
    skin = next(m for m in bpy.data.materials if m.name.startswith("ac_f16.png") and m.use_backface_culling)
    for o in [ring, *out.values()]:  # the ring and the plates in the airframe's own texture (sufa_paint.paint)
        slots = {i for i, m in enumerate(o.data.materials) if m and m.name.startswith("ac_nozzle")}
        uv = o.data.uv_layers.active.data
        for p in o.data.polygons:
            if p.material_index in slots:
                for j in p.loop_indices:
                    uv[j].uv = sufa_paint.NOZZLE_UV
        for i in slots:
            o.data.materials[i] = skin
    return out


# The Sufa's nose fairings (docs/f16i.md §8 "Antennas"; photos in SOURCES.md): four AIFF interrogator antennas ("bird
# slicers"), grey plates leaning aft across the nose close behind the radome, and low on each side of the nose the
# sensor blister's glossy dome (its frame and light are painted: sufa_paint.nose_side). Places and sizes (across,
# along, height in m) from the photographs laid flat on the model.
AIFF_X, AIFF_Y, AIFF_ARC, AIFF_SIZE = (-0.27, -0.09, 0.09, 0.27), 4.72, 0.9, (0.05, 0.19, 0.045)  # aft by ARC * x²
BLISTER_Y, BLISTER_Z, BLISTER_SIZE = 4.655, 0.125, (0.12, 0.155, 0.06)  # up, along, out
PROBE_Y, PROBE_Z = 5.03, -0.03  # the angle-of-attack probe on each side of the radome's edge


def nose_fairings(body):
    """The fairings as one mesh, in the airframe's paint but for the AIFF's plates and the probes (grey)."""
    skin = [o for o in body.values() if any(m and m.name.startswith("ac_f16.png") for m in o.data.materials)]
    paint = next(m for o in skin for m in o.data.materials if m and m.name.startswith("ac_f16.png")
                 and m.use_backface_culling)
    grey = kit.material("sufa_aerial", (0.30, 0.33, 0.35), roughness=0.5)
    bvh, _, _ = skin_bvh(skin)

    def cast(origin, direction):
        loc, n, _, _ = bvh.ray_cast(Vector(origin), Vector(direction))
        assert loc is not None, origin
        return loc, n

    objs = []

    def dome(name, loc, n, size):
        """A half-buried ellipsoid on the skin: `size` across, along (fore-aft) and out of the skin."""
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        kit.scene().collection.objects.link(o)
        me.materials.append(paint)
        uvl = me.uv_layers.new(name="UVMap").data
        for p in me.polygons:  # local frame: x across, y along, z out
            p.use_smooth = True
            for j in p.loop_indices:  # any place of the livery's camouflage: sufa_paint gives it its own texels
                c = me.vertices[me.loops[j].vertex_index].co
                uvl[j].uv = (0.4 + c.x * 0.002, 0.8 + c.y * 0.002)
        n = n.normalized()
        f = (Vector((0, 1, 0)) - n * n.y).normalized()
        s = f.cross(n)
        m = Matrix.Identity(4)
        for k, (ax, size_k) in enumerate(zip((s, f, n), size)):
            m.col[k] = (*(ax * size_k), 0)
        m.col[3] = (*loc, 1)
        me.transform(m)
        objs.append(o)

    def solid(name, vs, faces):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(v) for v in vs], [], faces)
        me.materials.append(grey)
        me.uv_layers.new(name="UVMap")
        o = bpy.data.objects.new(name, me)
        kit.scene().collection.objects.link(o)
        objs.append(o)

    w, l, h = AIFF_SIZE
    for i, x in enumerate(AIFF_X):  # a plate: its top edge shorter, narrower and further aft than its foot
        loc, n = cast((x, AIFF_Y - AIFF_ARC * x * x, 5.0), (0, 0, -1))
        f = (Vector((0, 1, 0)) - n * n.y).normalized()
        s = f.cross(n)
        ring = [(-1, 1), (1, 1), (1, -1), (-1, -1)]
        vs = [loc + s * (a * w / 2) + f * (b * l / 2) - n * 0.02 for a, b in ring] + \
             [loc + s * (a * w / 4) + f * (b * l * 0.32 - 0.03) + n * h for a, b in ring]
        solid("aiff%d" % i, vs, [(4, 7, 6, 5)] + [(k, k + 4, (k + 1) % 4 + 4, (k + 1) % 4) for k in range(4)])
    for side in (-1, 1):
        loc, n = cast((side * 3.0, BLISTER_Y, BLISTER_Z), (-side, 0, 0))
        dome("blister%d" % side, loc, n, BLISTER_SIZE)
        loc, n = cast((side * 3.0, PROBE_Y, PROBE_Z), (-side, 0, 0))
        tip = loc + n * 0.10 - Vector((0, 0.05, 0))
        a, b = n.cross(Vector((0, 0, 1))).normalized() * 0.014, Vector((0, 0, 0.014))
        solid("probe%d" % side, [loc + a, loc + b, loc - a, loc - b, tip],
              [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)] if side > 0 else [(1, 0, 4), (2, 1, 4), (3, 2, 4), (0, 3, 4)])
    for k, (y, below, size) in enumerate(SUFA_TAIL_FAIRINGS):  # on the tail box's sides, under the fin
        for side in (-1, 1):
            loc, n = cast((side * 3.0, y, spine_top(y) - below), (-side, 0, 0))
            dome("tail%d%d" % (k, side), loc, n, size)
    return kit.join(objs, "SufaAntennas")


# Its fin (y, z on the fin, m): tan, with the squadron's art (our drawing of it: a sand band down the fin, a blue and
# an orange swoosh, a short blue stroke, a dark swift and the round badge); the number is the game's. A dark line runs
# 0.4 m inside the leading edge (a panel edge; inferred).
SUFA_FIN_LINE = ([(-6.11, 3.19), (-4.28, 0.86)], 0.026, (0.30, 0.27, 0.25))  # ends, width, colour
SUFA_FIN_BAND = [(-6.33, 2.69), (-6.29, 2.76), (-6.11, 2.89), (-6.08, 3.16), (-5.92, 3.2), (-5.76, 2.69),
                 (-5.71, 2.42), (-5.62, 2.03), (-5.58, 1.78), (-5.61, 1.39), (-5.6, 1.11), (-5.58, 0.83),
                 (-5.53, 0.6), (-6.04, 0.6), (-5.92, 0.83), (-5.94, 1.39), (-6.03, 1.78), (-6.11, 2.08), (-6.15, 2.33),
                 (-6.1, 2.39), (-6.28, 2.42), (-6.33, 2.5)]
BLUE, ORANGE, INK = (0.16, 0.42, 0.62), (0.90, 0.58, 0.22), (0.07, 0.07, 0.08)
# Swooshes: centre lines (y, z) and their widths (m) at each point.
SUFA_SWOOSHES = [
    (BLUE, [(-6.39, 2.42), (-6.19, 2.31), (-6.03, 2.19), (-5.86, 2.06), (-5.72, 1.89), (-5.58, 1.69), (-5.47, 1.5),
            (-5.43, 1.33), (-5.46, 1.22), (-5.53, 1.17), (-5.6, 1.18)],
     [0.022, 0.05, 0.072, 0.083, 0.092, 0.1, 0.106, 0.106, 0.094, 0.078, 0.05]),
    (ORANGE, [(-6.12, 2.35), (-5.94, 2.22), (-5.75, 2.08), (-5.58, 1.94), (-5.44, 1.78), (-5.33, 1.61), (-5.29, 1.44),
              (-5.32, 1.33), (-5.39, 1.26)], [0.022, 0.061, 0.078, 0.083, 0.083, 0.078, 0.067, 0.05, 0.022]),
    (BLUE, [(-6.25, 1.69), (-6.01, 1.42)], [0.028, 0.044]),
]
SUFA_SWIFT = [(-6.52, 2.64), (-6.24, 2.66), (-6.31, 2.61), (-6.35, 2.5), (-6.39, 2.6)]
SUFA_BADGE = ((-5.97, 2.61), 0.14)  # centre, radius: white rim, an orange sun over dark rings, a dark bird across
# The tail number is not painted: the game draws each jet's own on the fin and the intakes
# (shared/extra/models/f16/f16i.tail.json, docs/aircraft-models.md "Tail numbers").


def paint(livery, skin):
    return sufa_paint.paint(livery, skin, kit.value_noise, None if base.FAST else base.bake_ao, fin_art,
                            spine_top(-3.4))


def fin_art(yz):
    """The fin's art at the points (y, z) [n, 2] of either side: (mask, colour) in paint order; the first is the
    sand band."""
    (by, bz), br = SUFA_BADGE
    r = np.hypot(yz[:, 0] - by, yz[:, 1] - bz)
    art = [(inside(yz, SUFA_FIN_BAND), None),
           (near_line(yz, SUFA_FIN_LINE[0], [SUFA_FIN_LINE[1]] * 2), SUFA_FIN_LINE[2])]
    art += [(near_line(yz, line, widths), colour) for colour, line, widths in SUFA_SWOOSHES]
    art += [(inside(yz, SUFA_SWIFT), INK), (r < br, (0.92, 0.91, 0.88))]
    for k in range(5):  # the badge's rings, below the sun
        art.append((r < br * (0.8 - 0.16 * k), INK if k % 2 == 0 else (0.92, 0.91, 0.88)))
    art.append(((r < br * 0.8) & (yz[:, 1] > bz + 0.1 * br), ORANGE))
    art.append((near_line(yz, [(by - 0.8 * br, bz + 0.5 * br), (by + 0.1 * br, bz + 0.2 * br),
                               (by + 0.75 * br, bz + 0.35 * br)], [0.025] * 3), INK))
    return art

