# The weapons range's own things as textured models (modern-iaf/docs/data-formats.md §4 and §5.2): the two hulks, the
# strafe panel, a tyre of the bombing circle's rings, the towed target on its sled and the tractor that tows it.
#
# - The hulks are the repository's F-16D and MiG-29 models (GPL) with the canopy, the crew, the gear, the radome and
#   some of the control surfaces gone, lying on their belly as the A-4 at Avon Park does (U.S. Air Force photograph
#   150609-F-LM669-391, public domain, Wikimedia Commons "Strafe_run_150609-F-LM669-391.jpg"): the paint bleached and
#   blotched, no marks, panels missing, bare metal, primer and rust showing (our own procedural paint, baked).
# - The strafe panel is the U.S. Air Force's (AFI 13-212 volume 2, 7 August 2001, §1.7.1.2, figures 1.8 to 1.12): two
#   35 ft poles 70 ft apart leaning back, the panel between them on cables, guys, an earth berm with ties before its
#   foot; its webbing and orange middle as on Holbeach range (geograph.org.uk 641307, CC BY-SA 2.0, looked at only).
# - The towed target is a truck's shape in contrasting panels on a skid sled (301st Fighter Wing Instruction 13-212,
#   second-hand; Air & Space Forces Magazine, "Air Commandos Get Moving Training Aid"); its build is ours (inferred).
# - The tractor is targets.py's Iveco Trakker (tonielpro520, CC BY 4.0) in white (inferred).
#
# The frame and the run are targets.py's:
#
#   blender -b --factory-startup -P tools/enemy_models/range.py -- shared/extra/models [name ...]
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import targets as t  # noqa: E402
import wheels  # noqa: E402

MODELS_DIR = os.path.join(t.ROOT, "shared", "extra", "models")
ORANGE = (0.86, 0.30, 0.09)
EARTH = (0.60, 0.49, 0.35)
WOOD = (0.36, 0.28, 0.21)

# ---------------------------------------------------------------------------------------------------------------
# The hulks.

# file, the nodes left off (with all under them), how far aft of the nose tip the radome is cut (m), the two paints
# (bleached), the roll it lies at (degrees), triangles kept
HULKS = {
    "f16_hulk": ("f16/f16d.glb", ("Canopy", "pilot", "pilotB", "LdgF", "LdgL", "LdgR", "LdgDr", "SpdbrD", "SpdbrU",
                                 "ElevaL", "AilerR"), 1.75, ((0.70, 0.63, 0.53), (0.60, 0.50, 0.42)), 3.0, 8000),
    "mig29_hulk": ("mig29/mig29.glb", ("canopy", "pilot", "LdgF", "LdgL", "LdgR", "LdgDr", "LdgDrUp", "Parach",
                                      "SpdbrU", "Rudde", "ElevaR", "FlapL"), 2.9,
                   ((0.70, 0.70, 0.67), (0.55, 0.57, 0.57)), -3.5, 8000),
}


def _weathered(name, paints):
    """The hulk's paint: two bleached colours in broad patches, chalk on what faces the sky, dirt low down, panels gone
    (dark), stripped to metal or to primer, rust running from some of them, bullet holes."""
    m = bpy.data.materials.new(name + "_paint")
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    tc = N.new("ShaderNodeTexCoord").outputs["Object"]
    geo = N.new("ShaderNodeNewGeometry")

    def math_(op, a, b=0.5, clamp=False):
        n = N.new("ShaderNodeMath")
        n.operation = op
        n.use_clamp = clamp
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L.new(v, n.inputs[i])
        return n.outputs[0]

    def step(v, lo, hi):
        """0 below lo, 1 above hi."""
        n = N.new("ShaderNodeMapRange")
        L.new(v, n.inputs[0])
        n.inputs[1].default_value, n.inputs[2].default_value = lo, hi
        return n.outputs[0]

    def noise(scale, detail=4.0, squash=(1, 1, 1), off=0.0):
        mp = N.new("ShaderNodeMapping")
        mp.inputs["Scale"].default_value = squash
        mp.inputs["Location"].default_value = (off, off, off)
        L.new(tc, mp.inputs[0])
        n = N.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value, n.inputs["Detail"].default_value = scale, detail
        L.new(mp.outputs[0], n.inputs["Vector"])
        return n.outputs[0]

    def mix(f, a, b):
        n = N.new("ShaderNodeMix")
        n.data_type = "RGBA"
        if isinstance(f, (int, float)):
            n.inputs["Factor"].default_value = f
        else:
            L.new(f, n.inputs["Factor"])
        for k, v in ((6, a), (7, b)):
            if isinstance(v, tuple):
                n.inputs[k].default_value = (*[x ** 2.2 for x in v], 1.0)
            else:
                L.new(v, n.inputs[k])
        return n.outputs[2]

    nz = N.new("ShaderNodeSeparateXYZ")
    L.new(geo.outputs["Normal"], nz.inputs[0])
    z = N.new("ShaderNodeSeparateXYZ")
    L.new(tc, z.inputs[0])
    c = mix(step(noise(0.42, 3.0), 0.47, 0.53), paints[0], paints[1])
    c = mix(math_("MULTIPLY", step(noise(1.6, 8.0, off=3.0), 0.42, 0.68), 0.55), c, (0.84, 0.81, 0.75))  # bleached
    c = mix(math_("MULTIPLY", step(nz.outputs[2], 0.2, 0.95), 0.25), c, (0.85, 0.81, 0.73))  # chalk and dust on top
    # the skin's panels: rectangles about 0.9 x 0.6 m, each with a number of its own
    mp = N.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.5, 1.05, 1.5)
    L.new(tc, mp.inputs[0])
    sn = N.new("ShaderNodeVectorMath")
    sn.operation = "FLOOR"
    L.new(mp.outputs[0], sn.inputs[0])
    wn = N.new("ShaderNodeTexWhiteNoise")
    L.new(sn.outputs[0], wn.inputs["Vector"])
    cell = wn.outputs["Value"]
    fr = N.new("ShaderNodeVectorMath")
    fr.operation = "FRACTION"
    L.new(mp.outputs[0], fr.inputs[0])
    fx = N.new("ShaderNodeSeparateXYZ")
    L.new(fr.outputs[0], fx.inputs[0])
    edge = math_("MINIMUM", math_("MINIMUM", fx.outputs[0], fx.outputs[1]),
                 math_("SUBTRACT", 1.0, math_("MAXIMUM", fx.outputs[0], fx.outputs[1])))
    c = mix(math_("MULTIPLY", math_("SUBTRACT", 1.0, step(edge, 0.0, 0.025)), 0.35), c, (0.25, 0.22, 0.19))
    inside = step(edge, 0.03, 0.05)

    def panels(lo, hi):
        return math_("MULTIPLY", math_("MULTIPLY", step(cell, lo, lo + 1e-4),
                                      math_("SUBTRACT", 1.0, step(cell, hi, hi + 1e-4))), inside)

    wear = step(noise(5.0, 6.0, off=9.0), 0.35, 0.6)
    c = mix(math_("MULTIPLY", panels(0.10, 0.19), wear), c, (0.62, 0.62, 0.60))  # stripped to metal
    c = mix(math_("MULTIPLY", panels(0.19, 0.24), wear), c, (0.55, 0.58, 0.32))  # zinc chromate primer
    # rust and dirt running down and aft
    streak = step(noise(1.1, 7.0, (3.0, 0.7, 0.8), 5.0), 0.50, 0.68)
    c = mix(math_("MULTIPLY", streak, 0.8), c, (0.45, 0.26, 0.14))
    c = mix(math_("MULTIPLY", step(noise(3.2, 8.0, off=20.0), 0.57, 0.68), 0.85), c, (0.38, 0.20, 0.11))
    low = math_("SUBTRACT", 1.0, step(z.outputs[2], -0.1, 0.9))
    c = mix(math_("MULTIPLY", low, 0.5), c, (0.55, 0.45, 0.33))  # the ground's dust along the belly
    c = mix(panels(0.0, 0.05), c, (0.11, 0.09, 0.075))  # panels gone
    vo = N.new("ShaderNodeTexVoronoi")
    vo.inputs["Scale"].default_value = 2.2
    L.new(tc, vo.inputs["Vector"])
    c = mix(math_("SUBTRACT", 1.0, step(vo.outputs["Distance"], 0.05, 0.065)), c, (0.04, 0.035, 0.03))  # holes
    L.new(c, N["Principled BSDF"].inputs["Base Color"])
    b = N.new("ShaderNodeBump")
    b.inputs["Strength"].default_value = 0.5
    b.inputs["Distance"].default_value = 0.03
    L.new(math_("ADD", noise(2.5, 5.0), step(edge, 0.0, 0.03)), b.inputs["Height"])
    L.new(b.outputs[0], N["Principled BSDF"].inputs["Normal"])
    return m


def hulk(name):
    path, off, nose, paints, roll, budget = HULKS[name]
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS_DIR, path))
    bpy.context.view_layer.update()

    def gone(o):
        while o is not None:
            if o.name in off:
                return True
            o = o.parent
        return False

    objs = []
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH" and not gone(o):
            o.data.transform(o.matrix_world)
            objs.append(o)
    for o in objs:
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
    for o in list(bpy.context.scene.objects):
        if o not in objs:
            bpy.data.objects.remove(o)
    t._select(objs, objs[0])
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = o.data.name = name
    o.data.normals_split_custom_set([(0, 0, 0)] * len(o.data.loops))
    for uv in list(o.data.uv_layers):
        o.data.uv_layers.remove(uv)
    # small fittings (probes, antennas, lights, static wicks) long gone; the radome cut off to its bulkhead
    part = wheels.parts_of(o.data)
    small = []
    for k in np.unique(part):
        mine = np.flatnonzero(part == k)
        a, b = wheels._box(o.data, mine)
        if (b - a).length < 0.45:
            small.extend(mine.tolist())
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in small], context="FACES")
    tip = max(v.co.y for v in bm.verts)
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    cut = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=(0, tip - nose, 0), plane_no=(0, 1, 0),
                                 clear_outer=True)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.004)
    rim = [e for e in bm.edges if len(e.link_faces) == 1 and all(abs(v.co.y - tip + nose) < 1e-3 for v in e.verts)]
    del cut
    if rim:  # the bulkhead, a little inside
        r = bmesh.ops.extrude_edge_only(bm, edges=rim)
        vs = [g for g in r["geom"] if isinstance(g, bmesh.types.BMVert)]
        bmesh.ops.translate(bm, verts=vs, vec=(0, -0.12, 0))
        bmesh.ops.contextual_create(bm, geom=[g for g in r["geom"] if isinstance(g, bmesh.types.BMEdge)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(o.data)
    bm.free()
    for _ in range(4):
        n = t.tris(o)
        if n <= budget:
            break
        o.modifiers.new("budget", "DECIMATE").ratio = budget / n
        bpy.ops.object.convert(target="MESH")
    # on its belly, a little rolled onto a wing, sunk into the sand
    o.data.transform(Matrix.Rotation(math.radians(roll), 4, "Y"))
    body = [v.co.z for v in o.data.vertices if abs(v.co.x) < 1.2]
    o.data.transform(Matrix.Translation((0, 0, -min(body) - 0.45)))
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    o.data.materials.clear()
    o.data.materials.append(_weathered(name, paints))
    for p in o.data.polygons:
        p.material_index = 0
    t.bake(o, name, ao_k=0.8)
    o.data.materials[0].use_backface_culling = False  # its open bays are seen into
    return [o]


# ---------------------------------------------------------------------------------------------------------------
# The strafe panel: x across the run-in, the shooter on the -y side (behind the unit's nose, which looks along the
# run-in), z up.

POLE_X = 21.3 / 2  # 70 ft between the poles
POLE_H = 9.5  # a 35 ft pole, about 4 ft of it in the ground
LEAN = math.radians(12.0)  # back, away from the shooter: 10 to 15 degrees
PANEL = (16.0, 7.0, 1.4)  # width (50 to 60 ft), height (23 ft), its foot above the ground


def strafe_panel():
    t.common_sources()
    # the panel, 16 x 7 m: white webbing strips over a net, darker between them; the orange middle; stains
    w, h, foot = PANEL
    cv = t.Canvas(w, h, 48, (0.80, 0.79, 0.74), "Rubber004", 0.35, 1.5, 0.5)
    for k in range(int(w / 0.8)):
        cv.rect(k * 0.8 + 0.5, 0, k * 0.8 + 0.8, h, mul=0.62, dh=-0.5)
    for k in range(int(h / 0.5)):
        cv.rect(0, k * 0.5, w, k * 0.5 + 0.05, mul=0.75, dh=0.5)
    cv.rect(w / 2 - 1.5, h / 2 - 1.5, w / 2 + 1.5, h / 2 + 1.5, rgb=ORANGE)
    cv.rect(0, 0, w, 0.12, mul=0.6, dh=1.0)
    cv.rect(0, h - 0.12, w, h, mul=0.6, dh=1.0)
    rng = np.random.default_rng(30)
    for _ in range(26):  # the holes the runs before this one made
        cv.circle(rng.normal(w / 2, 2.6), rng.normal(h / 2, 1.5), rng.uniform(0.05, 0.13), rgb=(0.2, 0.17, 0.13))
    t.decal("webbing", cv, 1.5, 0.9)
    t.SRC["webbing"][0].use_backface_culling = False
    t.paint("wood", WOOD, "Plaster003", 0.6, 1.5, 0.8, 0.9)
    t.paint("earth", EARTH, "Concrete034", 0.9, 4.0, 1.0, 1.0)
    kit = t.Kit()

    def back(z):
        return z * math.tan(LEAN)

    top = POLE_H
    for s in (-1, 1):
        kit.cyl((s * POLE_X, back(-1.5), -1.5), (s * POLE_X, back(top), top), 0.17, "wood", 8)
        for f in (-1, 1):  # the guys to their anchors, fore and aft (4 m out sideways, inferred: the row is 30 m apart)
            a = Vector((s * POLE_X, back(top - 0.3), top - 0.3))
            g = Vector((s * (POLE_X + 3.0), f * 7.0, -0.3))
            kit.rod(a, g, 0.03, "steel", 3)
            kit.cyl(g, g + Vector((0, 0, 0.8)), 0.09, "wood", 6)
    # the panel hangs in a shallow curve, blown back a little in its middle
    nx, nz = 12, 4

    def at(i, j):
        u, v = i / nx, j / nz
        z = foot + h * v - 0.45 * math.sin(math.pi * u) * v
        return ((u - 0.5) * w * (1.0 - 0.03 * math.sin(math.pi * v)), back(z) + 0.55 * math.sin(math.pi * u) *
                math.sin(math.pi * (0.25 + 0.6 * v)), z)

    for i in range(nx):
        for j in range(nz):
            q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            kit.face([at(*p) for p in q], "webbing", [(p[0] / nx, p[1] / nz) for p in q])
    for i, j, z in ((0, nz, top - 0.2), (nx, nz, top - 0.2), (0, 0, 0.6), (nx, 0, 0.6)):  # its corners' cables
        s = -1 if i == 0 else 1
        kit.rod(at(i, j), (s * POLE_X, back(z), z), 0.03, "steel", 3)
    # the berm before its foot (30 in high, 8 to 9 ft deep), its face to the panel held by ties
    y0, y1, y2, y3, zb = -4.4, -3.2, -2.3, -2.1, 0.78
    L = w / 2 + 1.5
    n = 10
    rnd = [rng.uniform(-0.12, 0.12) for _ in range(n + 1)]
    for i in range(n):
        xa, xb = -L + 2 * L * i / n, -L + 2 * L * (i + 1) / n
        ra, rb = rnd[i], rnd[i + 1]
        prof_a = [(y0 - 1.0 + ra, -1.5), (y0 + ra, 0.0), (y1 + ra, zb + ra), (y2, zb), (y3, -1.5)]
        prof_b = [(y0 - 1.0 + rb, -1.5), (y0 + rb, 0.0), (y1 + rb, zb + rb), (y2, zb), (y3, -1.5)]
        for k in range(4):
            (ya, za), (yb, zb1) = prof_a[k], prof_a[k + 1]
            (yc, zc), (yd, zd) = prof_b[k], prof_b[k + 1]
            kit.face([(xa, ya, za), (xb, yc, zc), (xb, yd, zd), (xa, yb, zb1)], "earth")
    for s in (-1, 1):
        x = s * L
        r = rnd[0] if s < 0 else rnd[-1]
        pts = [(x, y0 - 1.0 + r, -1.5), (x, y0 + r, 0.0), (x, y1 + r, zb + r), (x, y2, zb), (x, y3, -1.5)]
        kit.face(pts if s < 0 else pts[::-1], "earth")
    for k in range(7):
        x = -L + 0.1 + k * (2 * L - 0.2) / 7
        for z in (0.1, 0.45):
            kit.box((x, y3 - 0.05, z - 0.1), (x + (2 * L - 0.2) / 7 - 0.06, y3 + 0.18, z + 0.2), "wood")
    return [kit.obj("strafe_panel")]


# ---------------------------------------------------------------------------------------------------------------
# A tyre of the rings, lying flat: painted white to stand out from the ground, a truck's 1.2 m.


def range_tyre():
    t._acg.clear()
    paint = t.Canvas(1.0, 1.0, 128, (0.88, 0.87, 0.82), "Rubber004", 0.5, 0.5, 0.8)
    for k in range(5):
        paint.rect(0, k * 0.2, 1, k * 0.2 + 0.03, mul=0.7)
    t.decal("tyre_paint", paint, 1.0, 0.9)
    kit = t.Kit()
    r, h = 0.6, 0.3
    prof = [(-0.05, r * 0.94), (h * 0.2, r), (h * 0.8, r), (h, r * 0.9), (h, r * 0.58), (h * 0.5, r * 0.5)]
    kit.rings((0, 0, 0), (0, 0, 1), prof, 10, ["tyre_paint"] * 5)
    bm = kit.bm  # an open ring: its faces out from the tube's middle, not from the axis
    for f in bm.faces:
        c = f.calc_center_median()
        tube = Vector((c.x, c.y, 0)).normalized() * r * 0.75 + Vector((0, 0, h / 2))
        f.normal_update()
        if f.normal.dot(c - tube) < 0:
            f.normal_flip()
    o = kit.obj("range_tyre")
    t._select([o], o)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(50))
    return [o]


# ---------------------------------------------------------------------------------------------------------------
# The towed target: a truck's outline in sheet on a steel sled, white with orange, nose to the tow (+y).


def target_sled():
    t.common_sources()
    t.paint("rusty", (0.45, 0.33, 0.25), "Metal016", 0.8, 0.8, 0.8, 0.8)
    # the cargo body's sheet, 4 x 2 m: white with an orange cross band, frames, patched holes
    cv = t.Canvas(4.0, 2.0, 96, (0.84, 0.83, 0.78), "CorrugatedSteel005", 0.35, 1.0, 0.4)
    cv.rect(1.3, 0, 2.7, 2.0, rgb=ORANGE)
    for x in (0.0, 1.3, 2.68, 3.95):
        cv.rect(x, 0, x + 0.05, 2.0, mul=0.6, dh=1.0)
    rng = np.random.default_rng(5)
    for _ in range(34):
        cv.circle(rng.uniform(0.1, 3.9), rng.uniform(0.1, 1.9), rng.uniform(0.02, 0.06), rgb=(0.12, 0.09, 0.07), dh=-1)
    for _ in range(5):
        x, y = rng.uniform(0.2, 3.4), rng.uniform(0.2, 1.5)
        cv.rect(x, y, x + 0.35, y + 0.3, rgb=(0.5, 0.42, 0.34), dh=0.6)
    t.decal("sheet", cv, 2.0, 0.8)
    cv = t.Canvas(2.0, 1.6, 96, (0.84, 0.83, 0.78), "CorrugatedSteel005", 0.3, 1.0, 0.3)
    cv.rect(0.25, 0.85, 1.75, 1.4, rgb=(0.10, 0.10, 0.10))  # the windscreen, painted on
    cv.rect(0.0, 0.0, 2.0, 0.35, rgb=ORANGE)
    t.decal("cab_front", cv, 2.0, 0.8)
    kit = t.Kit()
    for s in (-1, 1):  # the runners, their noses turned up
        x0, x1 = t._xs(s, 0.95, 1.2)
        kit.box((x0, -3.4, -0.04), (x1, 3.0, 0.16), "rusty", 0.02)
        x = (x0 + x1) / 2
        kit.cyl((x, 2.95, 0.06), (x, 3.6, 0.5), 0.11, "rusty", 8)
        kit.rod((x, 3.55, 0.45), (0, 4.0, 0.35), 0.05, "steel", 5)  # the bridle to the cable's eye
    kit.cyl((0, 3.95, 0.35), (0, 4.1, 0.35), 0.08, "steel", 8)
    for y in (-3.2, -1.9, -0.6, 0.7, 2.0, 2.9):
        kit.box((-1.15, y - 0.07, 0.16), (1.15, y + 0.07, 0.3), "rusty")
    for s in (-1, 1):
        x0, x1 = t._xs(s, 0.6, 0.72)
        kit.box((x0, -3.2, 0.3), (x1, 3.0, 0.42), "rusty")
    # the cargo body and the cab: sheet boxes on short legs
    kit.box((-1.1, -3.1, 0.75), (1.1, 0.75, 2.65), "sheet", 0.0,
            sides={"-x": "sheet", "+x": "sheet", "-y": "sheet", "+z": "sheet", "+y": "sheet"})
    kit.box((-1.0, 0.95, 0.6), (1.0, 2.75, 2.15), "sheet", 0.0,
            sides={"-x": "cab_front", "+x": "cab_front", "+y": "cab_front", "+z": "sheet", "-y": "sheet"})
    for x in (-0.66, 0.66):
        for y in (-3.0, -1.2, 0.6, 1.1, 2.6):
            kit.box((x - 0.05, y - 0.05, 0.4), (x + 0.05, y + 0.05, 0.8), "rusty")
    for s in (-1, 1):  # wheels only painted on sheet discs
        for y in (-2.3, -1.2, 2.0):
            kit.cyl((s * 1.08, y, 0.72), (s * 1.14, y, 0.72), 0.42, "dark", 12)
    o = kit.obj("target_sled")
    return [t.bake(o, "target_sled", ao_k=0.75, size=512)]


# ---------------------------------------------------------------------------------------------------------------


def tow_truck():
    """The Trakker tractor in white, its wheels nodes of their own (wheels.py)."""
    t.common_sources()
    hi, lo = t.trakker((0.86, 0.85, 0.81), (0.30, 0.30, 0.29), t.TRAKKER_TANDEM, "tow_truck")
    t.bake(lo, "tow_truck", high=hi)
    bpy.data.objects.remove(hi)
    axles = [(y, 0.54, 0.54) for y in (2.30, -1.07, -2.40)]
    ws = wheels.split_wheels(lo, axles, 0.7)
    mid = [(max(v.co[i] for v in lo.data.vertices) + min(v.co[i] for v in lo.data.vertices)) / 2 for i in range(2)]
    t.ORIGIN["tow_truck"] = mid
    for w in ws:  # export() sets each on its pivot
        at = w.matrix_world.translation.copy()
        w.data.transform(Matrix.Translation(at))
        w.parent = None
        w.matrix_world = Matrix.Identity(4)
        w["pivot"] = at
    return [lo, *ws]


GPL = "; it is made from \"%s\" (GPL, %s), so this model is under the GPL as well"
t.MODELS = {"f16_hulk": lambda: hulk("f16_hulk"), "mig29_hulk": lambda: hulk("mig29_hulk"),
            "strafe_panel": strafe_panel, "range_tyre": range_tyre, "target_sled": target_sled,
            "tow_truck": tow_truck}
# the panel's place is the panel's own middle, between its poles
t.ORIGIN = {"strafe_panel": (0.0, 0.0), "range_tyre": (0.0, 0.0)}
t.LICENCE = t.LICENCE.replace("targets.py (modern-iaf/docs/campaign-plan.md section 16.10)",
                              "range.py (modern-iaf/docs/data-formats.md section 5.2)")
t.EXTRA = {
    "f16_hulk": ("F-16 range hulk", "\n* made from:\tshared/extra/models/f16/f16d.glb (its licence beside it)", "none",
                 GPL % ("our F-16D", "shared/extra/models/f16")),
    "mig29_hulk": ("MiG-29 range hulk", "\n* made from:\tshared/extra/models/mig29/mig29.glb (its licence beside it)",
                   "none", GPL % ("our MiG-29", "shared/extra/models/mig29")),
    "strafe_panel": ("Strafe panel", "", "Rubber004, Plaster003, Concrete034, Metal016", ""),
    "range_tyre": ("Range circle tyre", "", "Rubber004", ""),
    "target_sled": ("Towed target sled", "", "Metal016, CorrugatedSteel005, Rubber004", ""),
    "tow_truck": ("Range tow tractor (Iveco Trakker)", t.TRAKKER_CREDIT, "Metal016, Rubber004", t.TRAKKER_LIC),
}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for n in args[1:] or t.MODELS:
        t.export(n, args[0])
