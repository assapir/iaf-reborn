# The ejection's parachutes and the pilot under them (docs/f15i.md §4.7), one textured model file:
#
# - `c9`: the ACES II seat's C-9, a flat circular canopy of 28 gores, 28 ft across laid flat, with 28 suspension lines
#   of 22 ft to four links;
# - `igq6000`: the US16E seat's IGQ 6000 (the F-35's), an aeroconical canopy of 20 gores and 20 lines;
#   each with its vent and vent lines, its lines and its four risers down to the harness's shoulder fittings;
# - `pilot`: hanging in the harness, the hands on the risers; the hips at the origin,
#   facing -Z (glTF); `pilot_head`: the head with them, which the game hides from the pilot's own view;
# - `survival_kit`, and `kit_line`, one metre of the line it hangs on, stretched by the game.
#
# The body is MakeHuman's (the MakeHuman system assets, CC0 1.0), made and posed with MPFB 2; the flight suit is
# "elvs_male_coveralls_1" by Elvaerwyn (MakeHuman Suits03, CC BY), recoloured and thinned, as the cockpit's pilot
# (tools/f16d/pilot.py). The rest is ours. The posing helpers follow the shoulder-fired teams' (docs/ai.md §15.4).
#
#   BLENDER_USER_RESOURCES=<a folder with the MPFB 2 extension> blender -b --python-exit-code 3 -P \
#     tools/ground_kit/parachute.py -- <the MakeHuman system assets, unpacked> <the coverall's folder> <out.glb>
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

ASSETS, SUIT_DIR, OUT = sys.argv[sys.argv.index("--") + 1:][:3]
SUIT = os.path.join(SUIT_DIR, "elvs_male_coveralls_1.mhclo")
SHOES = os.path.join(ASSETS, "clothes/shoes03/shoes03.mhclo")
SKIN = os.path.join(ASSETS, "skins/middleage_caucasian_male/middleage_lightskinned_male_diffuse.png")

# --- The texture: the suit (top left), the skin (top right), the canopies' gores (bottom left: a column a colour, the
# C-9's row under the IGQ 6000's, the skirt at the bottom), the plain paints (bottom right).
SIZE, HALF = 1024, 512
PAINT = {
    "black": (0.075, 0.068, 0.058), "boot": (0.10, 0.09, 0.075), "glove": (0.34, 0.37, 0.27), "helmet": (0.72, 0.73, 0.72),
    "visor": (0.06, 0.055, 0.05), "mask": (0.20, 0.195, 0.175), "webbing": (0.56, 0.56, 0.46), "steel": (0.60, 0.60, 0.58),
    "line": (0.80, 0.79, 0.73), "kit": (0.30, 0.33, 0.22), "yellow": (0.85, 0.65, 0.08), "eye": (0.55, 0.52, 0.48),
}
NAMES = list(PAINT)
CELL = HALF // len(NAMES)
SAGE = np.array((0.36, 0.41, 0.31))
# Orange, white, sand and camouflage green: the C-9's colours (Army TM 10-1670), and the IGQ 6000's four (its maker says
# four colours; which ones, after the GQ 5000's).
CLOTH = ((0.90, 0.36, 0.10), (0.90, 0.89, 0.85), (0.72, 0.62, 0.44), (0.29, 0.34, 0.20))


def cell_uv(paint):
    return ((HALF + (NAMES.index(paint) + 0.5) * CELL) / SIZE, 0.25)


def pixels(path, side):
    im = bpy.data.images.load(path)
    im.scale(side, side)
    a = np.empty(side * side * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(side, side, 4)[:, :, :3]


def blurred(a, r):
    for _ in range(3):
        for ax in (0, 1):
            p = np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in (0, 1)], mode="edge")
            c = np.cumsum(p, axis=ax)
            n = a.shape[ax]
            a = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), ax) - np.take(c, range(0, n), ax)) / (2 * r + 1)
    return a


def gore(rgb, seams, net):
    """One gore's cloth, 128 x 256 px, the skirt at the bottom: creased beside the radial seams, its panels' seams
    (`seams`: heights and how far they slant), the skirt's and vent's bands."""
    rng = np.random.default_rng(7)
    v, u = np.mgrid[0:256, 0:128].astype(np.float32)
    u, v = u / 127, v / 255
    a = np.ones((256, 128), np.float32)
    a *= 0.95 + 0.05 * np.sin(u * math.pi)
    folds = blurred(rng.random((256, 128)).astype(np.float32), 5)
    a *= 1 + (folds - folds.mean()) * 0.9
    edge = np.minimum(u, 1 - u)
    a *= np.where(edge < 0.035, 0.72, 1.0)
    for at, slant in seams:
        a *= np.where(np.abs(v - at - (u - 0.5) * slant) < 0.006, 0.80, 1.0)
    a *= np.where((v < 0.016) | (v > 0.985), 0.72, 1.0)
    out = np.array(rgb, np.float32)[None, None] * a[:, :, None]
    if net:
        band = (v > net[0]) & (v < net[1])
        weave = ((np.arange(256)[:, None] + np.arange(128)[None]) % 6 < 2) | ((np.arange(256)[:, None] - np.arange(128)[None]) % 6 < 2)
        out = np.where((band & ~weave)[:, :, None], out * 0.62, out)
    return np.clip(out, 0, 1)


def atlas():
    px = np.zeros((SIZE, SIZE, 3), np.float32)
    luma = pixels(os.path.join(SUIT_DIR, "overallstexture1.png"), HALF) @ np.array((0.3, 0.59, 0.11), np.float32) + 0.02
    fold = np.clip(luma / blurred(luma, 14), 0.6, 1.3)[:, :, None]
    px[HALF:, :HALF] = np.clip(SAGE * fold, 0, 1)
    px[HALF:, HALF:] = pixels(SKIN, HALF) * np.array((0.87, 0.80, 0.73))
    for i, rgb in enumerate(CLOTH):
        px[:256, i * 128:(i + 1) * 128] = gore(rgb, ((0.27, 0.35), (0.52, 0.35), (0.76, 0.35)), None)
        px[256:512, i * 128:(i + 1) * 128] = gore(rgb, [(k / 8, 0.0) for k in range(1, 8)], (0.25, 0.375))
    for i, n in enumerate(NAMES):
        px[:HALF, HALF + i * CELL:HALF + (i + 1) * CELL] = PAINT[n]
    im = bpy.data.images.new("parachute", SIZE, SIZE)
    im.pixels.foreach_set(np.concatenate([px, np.ones((SIZE, SIZE, 1), np.float32)], 2).ravel())
    im.file_format = "PNG"
    im.pack()
    return im


def material(name, im, rough, two_sided):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not two_sided
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = rough
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = im
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


class Part:
    """Faces with their UVs. Blender's frame: x right, y forward, z up; the origin at the hips."""

    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def face(self, pts, paint=None, uvs=None, smooth=True):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        f.smooth = smooth
        for i, lp in enumerate(f.loops):
            lp[self.uv].uv = uvs[i] if uvs else cell_uv(paint)

    def tube(self, pts, r, paint, n=3, cap=False):
        pts = [Vector(p) for p in pts]
        rings, side = [], None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            side = side if side else d.orthogonal()
            side = (side - d * side.dot(d)).normalized()
            up = d.cross(side)
            rr = r[i] if isinstance(r, (list, tuple)) else r
            rings.append([p + (side * math.cos(2 * math.pi * k / n) + up * math.sin(2 * math.pi * k / n)) * rr for k in range(n)])
        for a, b in zip(rings, rings[1:]):
            for k in range(n):
                j = (k + 1) % n
                self.face([a[k], a[j], b[j], b[k]], paint)
        if cap:
            self.face(rings[0][::-1], paint)
            self.face(rings[-1], paint)

    def band(self, pts, outs, w, paint, t=0.004):
        """Webbing `w` wide and `t` thick along `pts`, its flat side to `outs`."""
        pts = [Vector(p) for p in pts]
        rows = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            o = Vector(outs[i])
            o = (o - d * o.dot(d)).normalized()
            x = d.cross(o) * w / 2
            rows.append([p - x, p + x, p + x + o * t, p - x + o * t])
        for a, b in zip(rows, rows[1:]):
            for k in range(4):
                j = (k + 1) % 4
                self.face([a[j], a[k], b[k], b[j]], paint, smooth=False)
        if rows:
            self.face(rows[0], paint, smooth=False)
            self.face(rows[-1][::-1], paint, smooth=False)

    def box(self, lo, hi, paint, soft=0.0):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        size, mid = Vector(hi) - Vector(lo), (Vector(hi) + Vector(lo)) / 2
        for v in bm.verts:
            v.co = Vector(a * b for a, b in zip(v.co, size)) + mid
        if soft:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=soft, segments=2, affect="EDGES", profile=0.6)
        for f in bm.faces:
            self.face([v.co.copy() for v in f.verts], paint)
        bm.free()

    def obj(self, name, mat, angle=40):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        me.set_sharp_from_angle(angle=math.radians(angle))
        me.materials.append(mat)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# --- The canopies. The shoulder fittings and the links: the risers run from the harness to four links, two a side.
FITTING = Vector((0.17, -0.015, 0.50))
LINK = Vector((0.24, 0.10, 1.15))
LINE_R = 0.0045  # a line's radius (550 cord is 2 mm; drawn thicker so that it stays in sight)


def canopy(name, gores, profile, line, colour, row, bulge, cloth, plain):
    """`profile`: (radius, height over the skirt) from the skirt up to the vent, on the radial seams. Between two seams
    the cloth stands out by `bulge` of the gore's width; the skirt's edge arches up between two lines."""
    p = Part()
    r0 = profile[0][0]
    # The lines from the skirt to the nearest link give the skirt's height.
    base = LINK.z + math.sqrt(line ** 2 - (r0 - LINK.xy.length) ** 2)
    sub = 4
    steps = [0.0]
    for (a, b), (c, d) in zip(profile, profile[1:]):
        steps.append(steps[-1] + math.hypot(c - a, d - b))
    pts = {}
    for g in range(gores):
        for k in range(sub + 1):
            t = 2 * math.pi * (g + k / sub) / gores
            seam = 2 * math.pi * g / gores, 2 * math.pi * (g + 1) / gores
            u = k / sub
            for i, (r, z) in enumerate(profile):
                a, b = [Vector((r * math.sin(s), r * math.cos(s), z)) for s in seam]
                q = a.lerp(b, u)
                w = (b - a).length
                up = i / (len(profile) - 1)
                n = Vector((math.sin(t) * (1 - 0.75 * up), math.cos(t) * (1 - 0.75 * up), 0.15 + 0.8 * up)).normalized()
                q += n * w * bulge * 4 * u * (1 - u)
                if i == 0:
                    q.z += w * 0.16 * 4 * u * (1 - u)
                pts[g, k, i] = (q + Vector((0, 0, base)), (u, steps[i] / steps[-1]))
    for g in range(gores):
        c = colour(g)
        uv = lambda q: ((c * 128 + 1.5 + q[0] * 125) / SIZE, (row * 256 + 1.5 + q[1] * 253) / SIZE)  # noqa: E731
        for k in range(sub):
            for i in range(len(profile) - 1):
                q = [pts[g, k, i], pts[g, k + 1, i], pts[g, k + 1, i + 1], pts[g, k, i + 1]]
                p.face([a for a, _ in q][::-1], uvs=[uv(b) for _, b in q][::-1])
    o = p.obj(name, cloth, 30)
    q = Part()
    vr, vz = profile[-1]
    for g in range(gores):
        t = 2 * math.pi * g / gores
        d = Vector((math.sin(t), math.cos(t), 0))
        s = d * r0 + Vector((0, 0, base))
        sx, sy = (1 if d.x > 1e-6 else -1 if d.x < -1e-6 else (1 if d.y > 0 else -1)), (1 if d.y >= 0 else -1)
        link = Vector((sx * LINK.x, sy * LINK.y, LINK.z))
        q.tube([link, s, d * profile[1][0] + Vector((0, 0, base + profile[1][1]))], LINE_R, "line")
        if g < gores // 2:
            q.tube([d * vr + Vector((0, 0, base + vz)), Vector((0, 0, base + vz + 0.03)), -d * vr + Vector((0, 0, base + vz))], LINE_R, "line")
    for sx in (-1, 1):
        f = Vector((sx * FITTING.x, FITTING.y, FITTING.z))
        for sy in (-1, 1):
            link = Vector((sx * LINK.x, sy * LINK.y, LINK.z))
            q.band([f, f.lerp(link, 0.12) + Vector((0, sy * 0.01, 0)), link], [(sx, 0, 0.0)] * 3, 0.044, "webbing", 0.006)
            q.tube([link + Vector((0, -0.03, 0)), link + Vector((0, 0.03, 0))], 0.012, "steel", n=6, cap=True)
        q.box(f - Vector((0.02, 0.035, 0.035)), f + Vector((0.02, 0.035, 0.03)), "steel", 0.008)
    lines = q.obj(name + "_lines", plain)
    lines.parent = o
    print("MODEL", name, tris(o), "+", tris(lines), "triangles; across", round(2 * r0, 2), "skirt at", round(base, 2),
          "crown at", round(base + vz, 2), "gore along", round(steps[-1], 2))
    return [o, lines]


def dome(a, b, vent, tuck, n=9):
    """A quarter ellipse, `a` out and `b` up, the skirt drawn in by `tuck`, from the skirt to the vent's edge."""
    out = [(a - tuck, -0.35)]
    end = math.acos(vent / a)
    for i in range(n + 1):
        t = end * i / n
        out.append((a * math.cos(t), b * math.sin(t)))
    return [(r, z + 0.35) for r, z in out]


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
image = atlas()
CANOPY, PLAIN = material("canopy", image, 0.75, True), material("parachute", image, 0.8, True)
objs = []
# 28 ft laid flat: the gore is 4.27 m along, less the vent. Filled, about two thirds of that across (inferred).
objs += canopy("c9", 28, dome(2.80, 2.42, 0.23, 0.10), 6.7, lambda g: g // 7, 0, 0.16, CANOPY, PLAIN)
# The IGQ 6000: a cone below, a shallower crown above; its size after the GQ 5000's 6.5 m and 23.4 ft (inferred).
cone = [(2.62, 0.0), (2.70, 0.45), (2.66, 0.95), (2.48, 1.45), (2.16, 1.90), (1.72, 2.25), (1.20, 2.48), (0.68, 2.60), (0.20, 2.64)]
objs += canopy("igq6000", 20, cone, 5.6, lambda g: g // 5, 1, 0.15, CANOPY, PLAIN)

# --- The pilot.
macro = TargetService.get_default_macro_info_dict()
macro["gender"] = 1.0
macro["weight"] = 0.45
base = HumanService.create_human(macro_detail_dict=macro)
rig = HumanService.add_builtin_rig(base, "game_engine")
suit = HumanService.add_mhclo_asset(SUIT, base, subdiv_levels=0)
shoes = HumanService.add_mhclo_asset(SHOES, base, subdiv_levels=0)
BONES = {b.name: b.matrix_local.copy() for b in rig.data.bones}
HEADS = {b.name: b.head_local.copy() for b in rig.data.bones}


def rest_mesh(o, name):
    for m in o.modifiers:
        if m.type == "ARMATURE":
            m.show_viewport = False
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    out = bpy.data.objects.new(name, me)
    scene.collection.objects.link(out)
    for g in o.vertex_groups:
        out.vertex_groups.new(name=g.name)
    return out


def weight(o, names):
    gi = {g.index for g in o.vertex_groups if g.name.startswith(tuple(names))}
    return [sum(g.weight for g in v.groups if g.group in gi) for v in o.data.vertices]


def only(o, keep):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[p.index] for p in o.data.polygons if not keep(p)], context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0004)
    bm.to_mesh(o.data)
    bm.free()


def thin(o, target):
    d = o.modifiers.new("thin", "DECIMATE")
    d.ratio = min(1.0, target / tris(o))
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="thin")


def to_atlas(o, place):
    """The part's UVs moved by `place`, or, for a paint's name, all to its patch."""
    me = o.data
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    me.uv_layers[0].name = "UVMap"
    for lp in me.uv_layers[0].data:
        if isinstance(place, str):
            lp.uv = cell_uv(place)
        else:
            u, v = lp.uv
            lp.uv = (place[0] + (u % 1.0 if u != 1.0 else 1.0) * 0.5, place[1] + (v % 1.0 if v != 1.0 else 1.0) * 0.5)


HAND = ("hand_", "index_", "middle_", "ring_", "pinky_", "thumb_")
skin, gloves = rest_mesh(base, "skin"), rest_mesh(base, "gloves")
hw, nw = weight(skin, HAND), weight(skin, ("head", "neck"))
only(gloves, lambda p: all(hw[i] > 0.3 for i in p.vertices))
only(skin, lambda p: all(nw[i] > 0.3 for i in p.vertices))
thin(gloves, 700)
thin(skin, 700)
to_atlas(skin, (0.5, 0.5))
to_atlas(gloves, "glove")
cloth, boots = rest_mesh(suit, "cloth"), rest_mesh(shoes, "boots")
only(cloth, lambda p: True)
only(boots, lambda p: True)
thin(cloth, 3200)
thin(boots, 360)
to_atlas(cloth, (0.0, 0.5))
# The legs drawn in, as the G-suit laced over them holds them.
for v in cloth.data.vertices:
    j = "l" if v.co.x * HEADS["thigh_l"].x > 0 else "r"
    a, b, c = HEADS["thigh_" + j], HEADS["calf_" + j], HEADS["foot_" + j]
    if v.co.z < a.z - 0.10:
        up, low = (a, b) if v.co.z > b.z else (b, c)
        q = up.lerp(low, min(1.0, (up.z - v.co.z) / (up.z - low.z)))
        k = 0.17 * min(1.0, (a.z - 0.10 - v.co.z) / 0.15) * min(1.0, max(0.0, v.co.z - c.z - 0.04) / 0.12)
        v.co.x += (q.x - v.co.x) * k
        v.co.y += (q.y - v.co.y) * k
to_atlas(boots, "boot")


def close_openings(o):
    """The suit's collar filled with an undershirt, its cuffs round the gloves and the slits left in the sleeves:
    without the head (the pilot's own view) nothing shows the suit from inside."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uv, deform = bm.loops.layers.uv.active, bm.verts.layers.deform.active
    for f in bm.faces:  # a scrap of the lining turned against all its neighbours: turned out, in their cloth
        near = [n for e in f.edges for n in e.link_faces if n is not f]
        if near and all(f.normal.dot(n.normal) < 0 for n in near):
            f.normal_flip()
            for lp in f.loops:
                lp[uv].uv = next((q[uv].uv.copy() for q in near[0].loops if q.vert is lp.vert), near[0].loops[0][uv].uv.copy())
    left = {e for e in bm.edges if e.is_boundary}
    filled = 0
    while left:
        loop = [left.pop()]
        for e in loop:
            for v in e.verts:
                for n in v.link_edges:
                    if n in left:
                        left.remove(n)
                        loop.append(n)
        vs = list({v for e in loop for v in e.verts})
        mid = sum((v.co for v in vs), Vector()) / len(vs)
        wide = max((v.co - mid).length for v in vs)
        collar, cuff = mid.z > 1.4 and wide > 0.08, abs(mid.x) > 0.45
        if not collar and (len(loop) < 3 or abs(mid.x) < 0.25):
            continue  # the pockets' and the zip's edges lie on the cloth; the legs end inside the boots
        filled += collar or cuff
        c = bm.verts.new(mid)
        for g, w in vs[0][deform].items():
            c[deform][g] = w
        for e in loop:
            lp = e.link_loops[0]
            nx = lp.link_loop_next
            f = bm.faces.new([nx.vert, lp.vert, c])
            f.normal_update()
            if collar and f.normal.z < 0:
                f.normal_flip()  # the collar is folded over: its edge runs either way
            f.smooth = True
            at = [cell_uv("kit" if collar else "glove")] * 3 if collar or cuff else [nx[uv].uv.copy(), lp[uv].uv.copy(), lp[uv].uv.copy()]
            for q, to in zip(f.loops, at):
                q[uv].uv = to
    assert filled == 3, filled
    bm.to_mesh(o.data)
    bm.free()


close_openings(cloth)


def helmet():
    """Helmet, dark visor down, oxygen mask with its hose: on the head, in MPFB's frame (facing -y)."""
    vs = [v.co for v in skin.data.vertices]
    top = max(v.z for v in vs)
    skull = [v for v in vs if v.z > top - 0.13]
    mid = (max(v.y for v in skull) + min(v.y for v in skull)) / 2
    hw_ = max(abs(v.x) for v in skull)
    hl = (max(v.y for v in skull) - min(v.y for v in skull)) / 2
    p = Part()
    n, rows = 20, []
    a, b, c = hw_ + 0.035, hl + 0.032, 0.165  # half width, half length, height over the brow
    zc = top - 0.125

    def at(t, e, k=1.0):
        return Vector((a * k * math.cos(e) * math.sin(t), mid - b * k * math.cos(e) * math.cos(t), zc + c * k * math.sin(e)))

    face_ = lambda t: abs((t + math.pi) % (2 * math.pi) - math.pi)  # noqa: E731  from the front, 0..pi

    def low(t):  # the edge: over the brow in front, down past the ears and the nape
        f = face_(t)
        return 0.12 if f < 0.75 else -0.95 if f > 1.15 else 0.12 - 1.07 * (f - 0.75) / 0.4

    ts = [2 * math.pi * i / n for i in range(n)]
    for i in range(n):
        t0, t1 = ts[i], ts[(i + 1) % n]
        for k in range(5):
            e = [low(t) + (math.pi / 2 - low(t)) * j / 5 for t in (t0, t1) for j in (k, k + 1)]
            q = [at(t0, e[0]), at(t1, e[2]), at(t1, e[3]), at(t0, e[1])]
            p.face(q[:3] if k == 4 else q, "helmet")
    # The visor over the eyes, a little outside the shell.
    vt = [math.radians(-68 + 136 * i / 8) for i in range(9)]
    for t0, t1 in zip(vt, vt[1:]):
        lo = lambda t: -0.42 + 0.10 * (1 - abs(t) / 1.2)  # noqa: E731
        for k in range(3):
            e = [lo(t) + (0.42 - lo(t)) * j / 3 for t in (t0, t1) for j in (k, k + 1)]
            p.face([at(t0, e[0], 1.04), at(t1, e[2], 1.04), at(t1, e[3], 1.04), at(t0, e[1], 1.04)], "visor")
    # The mask: rings from the face forward, the hose down to the chest's right.
    nose = min((v for v in vs if abs(v.x) < 0.01 and v.z < top - 0.08), key=lambda v: v.y)
    m = Vector((0, nose.y, nose.z - 0.035))
    rings = [(0.035, 0.062, 0.058), (0.0, 0.056, 0.055), (-0.035, 0.040, 0.042), (-0.055, 0.024, 0.024)]
    pr = []
    for dy, w, h in rings:
        pr.append([m + Vector((w * math.cos(2 * math.pi * i / 10), dy, h * math.sin(2 * math.pi * i / 10))) for i in range(10)])
    for r0, r1 in zip(pr, pr[1:]):
        for i in range(10):
            j = (i + 1) % 10
            p.face([r0[i], r0[j], r1[j], r1[i]], "mask")
    p.face(pr[-1], "black")
    for s in (-1, 1):
        p.band([m + Vector((s * 0.05, 0.0, 0.01)), Vector((s * (a + 0.002), mid - 0.05, m.z + 0.03))], [(s, -0.4, 0)] * 2, 0.018, "black")
    hose = [m + Vector((0, -0.03, -0.03)), m + Vector((-0.01, -0.06, -0.10)), m + Vector((-0.05, -0.05, -0.20)), m + Vector((-0.10, 0.02, -0.30))]
    p.tube(hose, 0.016, "mask", n=8)
    o = p.obj("helmet", PLAIN, 60)
    g = o.vertex_groups.new(name="head")
    g.add(range(len(o.data.vertices)), 1.0, "REPLACE")
    return o


def joined(name, parts):
    for o in parts:
        o.data.materials.clear()
        o.data.materials.append(PLAIN)
    with bpy.context.temp_override(object=parts[0], active_object=parts[0], selected_objects=parts, selected_editable_objects=parts):
        bpy.ops.object.join()
    parts[0].name = parts[0].data.name = name
    return parts[0]


# The head is its own node: the game hides it from a camera at the pilot's eyes.
arm = weight(cloth, ("lowerarm_", "hand_"))
pilot, crown = joined("pilot", [cloth, gloves, boots]), joined("pilot_head", [skin, helmet()])


def posed(o):
    groups = {g.index: g.name for g in o.vertex_groups if g.name in BONES}
    for v in o.data.vertices:
        ws = [(groups[g.group], g.weight) for g in v.groups if g.group in groups and g.weight > 0.0]
        t, r = sum(x for _, x in ws), v.co.copy()
        v.co = sum(((bone_m[b] @ r) * (x / t) for b, x in ws), Vector())
    o.data.update()

# Posing: the bones turned in the world, the mesh skinned here.
pb = rig.pose.bones
for b in pb:
    b.rotation_mode = "QUATERNION"


def update():
    bpy.context.view_layer.update()


def world(b):
    return rig.matrix_world @ pb[b].matrix


def head(b):
    return world(b).translation


def turn(b, q):
    m = world(b)
    at = m.translation
    pb[b].matrix = rig.matrix_world.inverted() @ (Matrix.Translation(at) @ q.to_matrix().to_4x4() @ Matrix.Translation(-at) @ m)
    update()


def rot(b, axis, deg):
    turn(b, Matrix.Rotation(math.radians(deg), 3, Vector(axis)).to_quaternion())


def point(b, d):
    turn(b, (world(b).to_3x3() @ Vector((0, 1, 0))).rotation_difference(Vector(d)))


def limb(up, low, end, goal, pole):
    a = head(up)
    l1, l2 = (HEADS[low] - HEADS[up]).length, (HEADS[end] - HEADS[low]).length
    d = goal - a
    if d.length > (l1 + l2) * 0.995:
        print("REACH", up, "short by", round(d.length - l1 - l2, 3))
        d = d.normalized() * (l1 + l2) * 0.995
    n = d.normalized()
    side = pole - a
    side = (side - n * side.dot(n)).normalized()
    x = (l1 * l1 - l2 * l2 + d.length_squared) / (2 * d.length)
    joint = a + n * x + side * math.sqrt(max(0.0, l1 * l1 - x * x))
    for bone, nxt, to in ((up, low, joint), (low, end, a + d)):
        turn(bone, (head(nxt) - head(bone)).rotation_difference(to - head(bone)))


def palm(s):
    w, k = head("hand_" + s), head("middle_01_" + s)
    ax = (k - w).normalized()
    ac = head("index_01_" + s) - head("pinky_01_" + s)
    ac = (ac - ax * ac.dot(ax)).normalized()
    n = ax.cross(ac) * (1.0 if s == "l" else -1.0)
    return (w + k) / 2 + n * 0.02, Matrix((ax, ac, n)).transposed()


def hand(s, at, along, out, pole, curl):
    ax = Vector(along).normalized()
    n = Vector(out)
    n = (n - ax * n.dot(ax)).normalized()
    ac = n.cross(ax) * (1.0 if s == "l" else -1.0)
    want = Matrix((ax, ac, n)).transposed()
    goal = Vector(at)
    for _ in range(6):
        limb("upperarm_" + s, "lowerarm_" + s, "hand_" + s, goal, Vector(pole))
        turn("hand_" + s, (want @ palm(s)[1].inverted()).to_quaternion())
        goal += Vector(at) - palm(s)[0]
    print("HAND", s, "off by", round((palm(s)[0] - Vector(at)).length, 3))
    axis = ax.cross(n)
    for f in ("index", "middle", "ring", "pinky"):
        for k, share in ((1, 0.8), (2, 1.1), (3, 0.8)):
            rot("%s_0%d_%s" % (f, k, s), axis, curl * share)
    rot("thumb_02_" + s, axis, curl * 0.4)
    rot("thumb_03_" + s, axis, curl * 0.4)


# Hanging: the harness carries the thighs and the shoulders; the trunk a little back, the hips and knees a little bent,
# the feet down, the head up, the hands on the front risers.
rig.matrix_world = Matrix.Translation((0, 0, -HEADS["pelvis"].z)) @ Matrix.Rotation(math.pi, 4, "Z")
update()
rot("pelvis", (1, 0, 0), 8)
rot("spine_01", (1, 0, 0), -3)
rot("spine_02", (1, 0, 0), -4)
rot("neck_01", (1, 0, 0), -4)
rot("head", (1, 0, 0), -6)
for s, x in (("l", -1), ("r", 1)):
    rot("clavicle_" + s, (0, 1, 0), -10 * x)
    k = 0.03 if s == "l" else -0.03
    limb("thigh_" + s, "calf_" + s, "foot_" + s, Vector((x * 0.14, -0.10 + 2 * k, -0.80)), Vector((x * 0.25, 2.0, -0.4)))
    point("foot_" + s, (x * 0.12, 0.55, -0.84))
    point("ball_" + s, (x * 0.12, 0.75, -0.65))
    grip = Vector((x * FITTING.x, FITTING.y, FITTING.z)).lerp(Vector((x * LINK.x, LINK.y, LINK.z)), 0.42)
    hand(s, grip + Vector((x * 0.02, 0.0, 0)), (-x * 0.25, -0.45, 0.85), (-x, 0.15, 0.1), (x * 0.75, 0.25, 0.1), 60)
    print("SHOULDER", s, [round(q, 3) for q in head("upperarm_" + s)])
bone_m = {b.name: rig.matrix_world @ b.matrix @ BONES[b.name].inverted() for b in pb}
posed(pilot)
# The sleeves' creases evened out where the forearms and wrists bend: the pilot has them before the eyes.
bm = bmesh.new()
bm.from_mesh(pilot.data)
bm.verts.ensure_lookup_table()
sleeves = [bm.verts[i] for i, w in enumerate(arm) if w > 0.5]
for _ in range(4):
    bmesh.ops.smooth_vert(bm, verts=sleeves, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
bm.to_mesh(pilot.data)
bm.free()
posed(crown)

# The harness: webbing laid on the posed suit. A path's points are drawn onto the cloth from outside it.
bvh = BVHTree.FromPolygons([v.co.copy() for v in pilot.data.vertices], [tuple(p.vertices) for p in pilot.data.polygons])


def laid(path, centre, steps=5):
    """`path`: points outside the body; each leg is cast toward the body's middle `centre(point)`."""
    pts, outs = [], []
    path = [Vector(p) for p in path]
    for a, b in zip(path, path[1:]):
        for i in range(steps):
            p = a.lerp(b, i / steps)
            c = centre(p)
            d = (c - p).normalized()
            hit, _, _, _ = bvh.ray_cast(p, d)
            if hit is None:
                continue
            pts.append(hit - d * 0.006)
            outs.append(-d)
    return pts, outs


h = Part()
trunk = lambda p: Vector((p.x * 0.35, -0.02, min(p.z, 0.44)))  # noqa: E731
for s in (-1, 1):
    # Over the shoulder and down the chest to the leg loop; across the back to the other side.
    pts, outs = laid([(s * 0.17, -0.02, 0.72), (s * 0.15, 0.35, 0.46), (s * 0.12, 0.40, 0.25), (s * 0.13, 0.40, 0.05), (s * 0.17, 0.35, -0.03)], trunk, 6)
    h.band(pts, outs, 0.042, "webbing")
    pts, outs = laid([(s * 0.17, -0.02, 0.72), (s * 0.14, -0.40, 0.46), (0.0, -0.45, 0.28), (-s * 0.12, -0.45, 0.05)], trunk, 6)
    h.band(pts, outs, 0.042, "webbing")
    # The leg loop round the top of the thigh.
    j = "l" if s < 0 else "r"
    a, b = head("thigh_" + j), head("calf_" + j)
    ax = (b - a).normalized()
    mid_ = a + ax * 0.13
    side = Vector((1, 0, 0))
    side = (side - ax * side.dot(ax)).normalized()
    fw = ax.cross(side)
    ring = [mid_ + (side * math.cos(t) + fw * math.sin(t)) * 0.30 - ax * 0.05 * math.cos(t) * s for t in [2 * math.pi * i / 14 for i in range(15)]]
    pts, outs = laid(ring, lambda p: mid_ + ax * (p - mid_).dot(ax), 1)
    pts.append(pts[0])
    outs.append(outs[0])
    keep = [i for i, p in enumerate(pts) if (p - mid_).length < 0.16]
    h.band([pts[i] for i in keep], [outs[i] for i in keep], 0.045, "webbing")
    p, o = laid([(s * 0.15, 0.35, 0.46), (s * 0.15, 0.35, 0.44)], trunk, 1)
    h.box(p[0] - Vector((0.028, 0.01, 0.03)), p[0] + Vector((0.028, 0.012, 0.03)), "steel", 0.006)
pts, outs = laid([(-0.17, 0.35, 0.33), (0.0, 0.40, 0.33), (0.17, 0.35, 0.33)], trunk, 5)
h.band(pts, outs, 0.042, "webbing")
h.box(pts[len(pts) // 2] - Vector((0.03, 0.005, 0.025)), pts[len(pts) // 2] + Vector((0.03, 0.014, 0.025)), "steel", 0.006)
belt = [(0.40 * math.sin(t), 0.40 * math.cos(t), 0.04) for t in [2 * math.pi * i / 20 for i in range(21)]]
pts, outs = laid(belt, lambda p: Vector((0, -0.01, p.z)), 1)
h.band([*pts, pts[0]], [*outs, outs[0]], 0.045, "webbing")
harness = h.obj("harness", PLAIN)
with bpy.context.temp_override(object=pilot, active_object=pilot, selected_objects=[pilot, harness], selected_editable_objects=[pilot, harness]):
    bpy.ops.object.join()
bpy.ops.object.select_all(action="DESELECT")
for o in (pilot, crown):
    o.vertex_groups.clear()
    for g in list(o.data.color_attributes):
        o.data.color_attributes.remove(g)
objs += [pilot, crown]
print("MODEL pilot", tris(pilot), "+", tris(crown), "triangles, the head from",
      [[round(f(v.co[i] for v in crown.data.vertices), 2) for i in range(3)] for f in (min, max)], "feet at", round(min(v.co.z for v in pilot.data.vertices), 2))

# --- The survival kit, its line fastened to its top's middle; the line runs from the harness's hip.
k = Part()
k.box((-0.20, -0.17, -0.15), (0.20, 0.17, 0.0), "kit", 0.03)
for x in (-0.11, 0.11):
    k.band([(x, -0.172, -0.14), (x, -0.172, -0.01), (x, 0.0, 0.003), (x, 0.172, -0.01), (x, 0.172, -0.14)],
           [(0, -1, 0), (0, -0.7, 0.7), (0, 0, 1), (0, 0.7, 0.7), (0, 1, 0)], 0.035, "webbing")
k.box((0.19, -0.05, -0.10), (0.215, 0.05, -0.06), "yellow", 0.006)
objs.append(k.obj("survival_kit", PLAIN))
k = Part()
k.tube([(0, 0, 0), (0, 0, -1)], 0.006, "line", n=4)
objs.append(k.obj("kit_line", PLAIN))
print("MODEL survival_kit", tris(objs[-2]), "triangles")

for o in objs:
    o.select_set(True)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_skins=False,
                          export_morph=False, export_animations=False, export_vertex_color="NONE", export_image_format="AUTO")
print("MODEL file", os.path.getsize(OUT), "bytes")
