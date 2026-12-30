# The shoulder-fired teams (docs/ai.md §15.4): a gunner kneeling with the launcher on his right shoulder and a second
# man standing beside him with the spare tube, one model for the Strela-2M (9K32M) and one for the Igla (9K38). The men
# are MakeHuman's body, jacket and trousers, shoes and skin (the MakeHuman system assets, CC0 1.0), made into a posed
# body with MPFB 2, the uniform recoloured a plain drab without marks; the helmet, the cap, the belts and the launchers
# are ours, their sizes read off photographs on Wikimedia Commons (docs/credits.md names them).
#
# The model's nodes (glTF: the nose -Z, the ground y = 0, the gunner at the origin): `gunner`, with the shape keys
# `aim_35` and `aim_65`: the launcher raised that many degrees (at rest REST_DEG); `launcher`, its origin on the
# shoulder, turned about x by the game, and under it `round`, the seeker's window and its rim, shown while the tube is
# loaded; `mate`, `spare` and `spare_caps`, the tube's covers, shown until that round is used. Run once by hand, then
# committed:
#
#   BLENDER_USER_RESOURCES=<a folder with the MPFB 2 extension> blender -b --python tools/enemy_models/manpads.py -- \
#     <the MakeHuman system assets, unpacked> shared/extra/models
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

ASSETS, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
SUIT = os.path.join(ASSETS, "clothes/male_casualsuit05/male_casualsuit05.mhclo")
SHOES = os.path.join(ASSETS, "clothes/shoes03/shoes03.mhclo")
SKIN = os.path.join(ASSETS, "skins/middleage_caucasian_male/middleage_lightskinned_male_diffuse.png")

# --- The texture: the uniform (top left), the skin (top right), then a palette (sRGB).
SIZE = 1024
HALF = SIZE // 2
PAINT = {
    "olive": (0.30, 0.32, 0.19), "olive_light": (0.38, 0.39, 0.21), "black": (0.06, 0.06, 0.06),
    "dark": (0.12, 0.12, 0.11), "helmet": (0.27, 0.29, 0.20), "cloth": (0.36, 0.35, 0.24), "belt": (0.24, 0.19, 0.12),
    "glass": (0.20, 0.13, 0.12), "strap": (0.45, 0.42, 0.30), "boot": (0.09, 0.08, 0.07), "eye": (0.55, 0.52, 0.48),
    "steel": (0.35, 0.35, 0.33), "red": (0.45, 0.12, 0.08), "bore": (0.03, 0.03, 0.03),
    "hair": (0.13, 0.10, 0.08),
}
NAMES = list(PAINT)
CELL = SIZE // len(NAMES)
DRAB = np.array((0.41, 0.385, 0.27))


def cell_uv(paint):
    return ((NAMES.index(paint) + 0.5) * CELL / SIZE, 0.25)


def pixels(path, side):
    im = bpy.data.images.load(path)
    im.scale(side, side)
    a = np.empty(side * side * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(side, side, 4)[:, :, :3]


def blurred(a, r):
    """A box blur of the 2-D array `a`, three passes."""
    for _ in range(3):
        for ax in (0, 1):
            p = np.pad(a, [(r + 1, r) if i == ax else (0, 0) for i in (0, 1)], mode="edge")
            c = np.cumsum(p, axis=ax)
            n = a.shape[ax]
            a = (np.take(c, range(2 * r + 1, 2 * r + 1 + n), ax) - np.take(c, range(0, n), ax)) / (2 * r + 1)
    return a


def atlas():
    """The suit's cloth, its own colours taken off (its folds, seams and pockets kept), in one drab; the skin; the
    palette."""
    px = np.zeros((SIZE, SIZE, 3), np.float32)
    luma = pixels(SUIT.replace(".mhclo", "_diffuse.png"), HALF) @ np.array((0.3, 0.59, 0.11), np.float32) + 0.02
    fold = np.clip(luma / blurred(luma, 14), 0.55, 1.35)[:, :, None]
    px[HALF:, :HALF] = np.clip(DRAB * fold, 0, 1)
    px[HALF:, HALF:] = pixels(SKIN, HALF) * np.array((0.87, 0.80, 0.73))  # a little tanned (inferred)
    for i, n in enumerate(NAMES):
        px[:HALF, i * CELL:(i + 1) * CELL] = PAINT[n]
    im = bpy.data.images.new("team", SIZE, SIZE)
    im.pixels.foreach_set(np.concatenate([px, np.ones((SIZE, SIZE, 1), np.float32)], 2).ravel())
    im.file_format = "PNG"
    im.pack()
    return im


def material():
    m = bpy.data.materials.new("team")
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    tex = m.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = atlas()
    m.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return m


# --- Plain shapes (Blender's frame: x right, y forward, z up).
class Part:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def face(self, pts, paint, smooth=False):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        f.smooth = smooth
        for lp in f.loops:
            lp[self.uv].uv = cell_uv(paint)

    def tube(self, rings, n=12, at=(0, 0), scale=(1, 1), cap=True):
        """Rings [(y, r, paint)] from the front back about the y axis through `at` (x, z), each band its fore ring's
        paint, smooth round; ends closed with `cap`."""
        def ring(y, r):
            return [(at[0] + scale[0] * r * math.cos(2 * math.pi * (i + 0.5) / n), y,
                     at[1] + scale[1] * r * math.sin(2 * math.pi * (i + 0.5) / n)) for i in range(n)]
        for (y0, r0, c), (y1, r1, _) in zip(rings, rings[1:]):
            a, b = ring(y0, r0), ring(y1, r1)
            for i in range(n):
                j = (i + 1) % n
                self.face([a[i], a[j], b[j], b[i]], c, True)
        if cap:
            self.face(ring(*rings[0][:2])[::-1], rings[0][2])
            self.face(ring(*rings[-1][:2]), rings[-1][2])

    def slab(self, outline, x0, x1, paint):
        """`outline` [(y, z)] from x0 to x1."""
        a, b = [(x0, y, z) for y, z in outline], [(x1, y, z) for y, z in outline]
        area = sum(outline[i - 1][0] * outline[i][1] - outline[i][0] * outline[i - 1][1] for i in range(len(outline)))
        if area < 0:
            a, b = a[::-1], b[::-1]
        self.face(a[::-1], paint)
        self.face(b, paint)
        for i in range(len(a)):
            j = (i + 1) % len(a)
            self.face([a[i], a[j], b[j], b[i]], paint)

    def obj(self, name):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


# --- The launchers: the tube's axis along y, the origin on the shoulder, the front FRONT m ahead of it.
FRONT = 0.76


# 9K32M: read off "SA-7b.jpg" and "SA-7b components.jpg" (public domain): the tube 1.06 of the 1.44 m missile, 1.5 m;
# its wide front housing, the thermal battery's cylinder with its knob under it, the slim grip stock with its slanted
# box, the two folding sights, the sling.
def strela_tube(p, spare=False):
    y = lambda x: FRONT - x  # noqa: E731
    p.tube([(y(0), 0.050, "olive"), (y(0.02), 0.054, "olive"), (y(0.12), 0.054, "olive"), (y(0.16), 0.042, "olive"),
            (y(1.45), 0.040, "olive"), (y(1.46), 0.045, "olive"), (y(1.5), 0.045, "olive")], cap=False)
    p.tube([(y(1.499), 0.04, "bore"), (y(1.4995), 0.04, "bore")])
    for x in (0.55, 0.86, 1.2):
        p.tube([(y(x), 0.043, "olive_light"), (y(x + 0.02), 0.043, "olive_light")])
    for x, h in ((0.21, 0.05), (0.46, 0.055)):  # the front and rear sights
        p.slab([(y(x), 0.035), (y(x + 0.02), 0.035), (y(x + 0.02), 0.04 + h), (y(x), 0.04 + h)], -0.035, -0.02, "dark")
    p.slab([(y(1.40), -0.06), (y(1.46), -0.06), (y(1.46), -0.03), (y(1.40), -0.03)], -0.02, 0.02, "olive")
    if not spare:
        p.tube([(y(0.06), 0.014, "dark"), (y(0.08), 0.014, "dark"), (y(0.081), 0.007, "dark"), (y(0.13), 0.007, "olive"),
                (y(0.131), 0.024, "olive"), (y(0.27), 0.027, "olive"), (y(0.29), 0.018, "olive")], n=8, at=(0, -0.085))
        p.slab([(y(0.28), -0.03), (y(0.76), -0.03), (y(0.72), -0.15), (y(0.56), -0.15), (y(0.48), -0.065),
                (y(0.28), -0.065)], -0.02, 0.02, "olive")
        p.slab([(y(0.43), -0.06), (y(0.475), -0.06), (y(0.50), -0.18), (y(0.455), -0.185)], -0.014, 0.014, "olive")


# 9K38: read off "SA-18 misil y lanzador.jpg" (public domain) and "9K38 Igla in the Belgrade Aviation Museum" (David
# Holt, CC BY-SA 2.0): the launcher 1.708 m; the cone at the front with its rim, the collar behind it, the battery's
# black ball with its bottle pointing forward, the deep ribbed box of the grip stock, the sights and the red-capped
# plug.
def igla_tube(p, spare=False):
    y = lambda x: FRONT + 0.03 - x  # noqa: E731
    p.tube([(y(0), 0.060, "black"), (y(0.02), 0.060, "olive"), (y(0.021), 0.048, "olive"), (y(0.10), 0.043, "olive"),
            (y(0.105), 0.062, "olive"), (y(0.20), 0.058, "olive"), (y(0.225), 0.042, "olive"), (y(1.64), 0.040, "black"),
            (y(1.645), 0.047, "black"), (y(1.708), 0.045, "black")], cap=False)
    p.tube([(y(1.707), 0.043, "bore"), (y(1.7075), 0.043, "bore")])
    for x in (0.36, 0.62, 1.05):
        p.tube([(y(x), 0.044, "olive_light"), (y(x + 0.02), 0.044, "olive_light")])
    for x, h in ((0.27, 0.05), (0.50, 0.06)):
        p.slab([(y(x), 0.035), (y(x + 0.02), 0.035), (y(x + 0.02), 0.04 + h), (y(x), 0.04 + h)], -0.035, -0.02, "dark")
    p.slab([(y(0.50), 0.1), (y(0.52), 0.1), (y(0.52), 0.12), (y(0.50), 0.12)], -0.038, -0.017, "red")
    p.slab([(y(1.55), -0.06), (y(1.62), -0.06), (y(1.62), -0.03), (y(1.55), -0.03)], -0.02, 0.02, "olive")
    if not spare:
        c, r = 0.33, 0.054
        ball = [(y(c) + r * math.cos(a), r * math.sin(a), "black") for a in (0.45, 0.9, 1.35, 1.8, 2.25, 2.7)]
        p.tube([(y(0.19), 0.027, "olive"), (y(0.285), 0.029, "olive")] + ball, n=9, at=(0, -0.105))
        p.slab([(y(0.36), -0.03), (y(0.52), -0.03), (y(0.52), -0.07), (y(0.36), -0.07)], -0.018, 0.018, "olive")
        p.slab([(y(0.52), -0.03), (y(0.74), -0.03), (y(0.745), -0.10), (y(0.735), -0.205), (y(0.545), -0.205),
                (y(0.525), -0.10)], -0.026, 0.026, "olive_light")
        for z in (-0.10, -0.15):
            p.slab([(y(0.52), z), (y(0.75), z), (y(0.75), z - 0.012), (y(0.52), z - 0.012)], -0.03, 0.03, "olive")
        p.slab([(y(0.445), -0.06), (y(0.49), -0.06), (y(0.51), -0.18), (y(0.465), -0.185)], -0.014, 0.014, "olive_light")


# kind: (the tube, its length, its front's radius inside, the front's distance ahead of the shoulder)
TEAMS = {"strela_team": (strela_tube, 1.5, 0.047, FRONT), "igla_team": (igla_tube, 1.708, 0.05, FRONT + 0.03)}


def loaded(kind):
    """What shows in the tube's mouth while its missile is in it: the seeker's round window, its rim."""
    _, _, r, y0 = TEAMS[kind]
    p = Part()
    p.tube([(y0 - 0.004, 0.012, "glass"), (y0 - 0.014, 0.026, "glass"), (y0 - 0.02, 0.034, "steel"),
            (y0 - 0.05, 0.036, "steel")])
    if kind == "igla_team":  # its needle
        p.tube([(y0 + 0.05, 0.003, "dark"), (y0 - 0.01, 0.004, "dark")], n=5)
    return p.obj("round")


def mouth(p, kind):
    """The tube's inside: an open mouth, dark."""
    _, _, r, y0 = TEAMS[kind]
    n = 12
    ring = [(r * math.cos(2 * math.pi * (i + 0.5) / n), y0, r * math.sin(2 * math.pi * (i + 0.5) / n)) for i in range(n)]
    deep = [(x * 0.8, y0 - 0.08, z * 0.8) for x, _, z in ring]
    for i in range(n):
        j = (i + 1) % n
        p.face([ring[j], ring[i], deep[i], deep[j]], "bore")
    p.face(deep[::-1], "bore")


# --- The men (MPFB's frame turned round: x right, y forward).
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
macro = TargetService.get_default_macro_info_dict()
macro["gender"] = 1.0
macro["weight"] = 0.45
base = HumanService.create_human(macro_detail_dict=macro)
rig = HumanService.add_builtin_rig(base, "game_engine")
suit = HumanService.add_mhclo_asset(SUIT, base, subdiv_levels=0)
shoes = HumanService.add_mhclo_asset(SHOES, base, subdiv_levels=0)
eyes = {}
for s in "lr":
    gi = base.vertex_groups["helper-%s-eye" % s].index
    pts = [v.co.copy() for v in base.data.vertices if any(g.group == gi and g.weight > 0.5 for g in v.groups)]
    eyes[s] = (sum(pts, Vector()) / len(pts), max((p - q).length for p in pts[::7] for q in pts[::7]) / 2)
BONES = {b.name: b.matrix_local.copy() for b in rig.data.bones}
HEADS = {b.name: b.head_local.copy() for b in rig.data.bones}


def rest_mesh(o, name):
    """`o` at rest as a plain mesh, its masks and shape keys applied, its weights kept."""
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
    """`o` brought to about `target` triangles."""
    n = sum(len(p.vertices) - 2 for p in o.data.polygons)
    d = o.modifiers.new("thin", "DECIMATE")
    d.ratio = min(1.0, target / n)
    with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
        bpy.ops.object.modifier_apply(modifier="thin")
    print("PART", o.name, n, "->", sum(len(p.vertices) - 2 for p in o.data.polygons))


def to_atlas(o, x, y, scale=0.5):
    me = o.data
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    me.uv_layers[0].name = "UVMap"
    for lp in me.uv_layers[0].data:
        u, v = lp.uv
        lp.uv = (x + (u % 1.0 if u != 1.0 else 1.0) * scale, y + (v % 1.0 if v != 1.0 else 1.0) * scale)


def painted(o, paint):
    while len(o.data.uv_layers) > 1:
        o.data.uv_layers.remove(o.data.uv_layers[-1])
    o.data.uv_layers[0].name = "UVMap"
    for lp in o.data.uv_layers[0].data:
        lp.uv = cell_uv(paint)


HAND = ("hand_", "index_", "middle_", "ring_", "pinky_", "thumb_")
skin = rest_mesh(base, "skin")
hw = weight(skin, HAND)
nw = weight(skin, ("head", "neck"))
hands = rest_mesh(base, "hands")
only(hands, lambda p: all(hw[i] > 0.4 for i in p.vertices))
only(skin, lambda p: all(nw[i] > 0.3 for i in p.vertices))
thin(hands, 700)
thin(skin, 900)
to_atlas(skin, 0.5, 0.5)
to_atlas(hands, 0.5, 0.5)
# Short dark hair: the back of the head down to the nape, the crown.
top = max(v.co.z for v in skin.data.vertices)
crown_y = [v.co.y for v in skin.data.vertices if v.co.z > top - 0.12]
mid = sum(crown_y) / len(crown_y)
for f in skin.data.polygons:
    c = f.center
    if c.z > top - 0.035 or (c.y > mid + 0.015 and c.z > top - 0.165):
        for li in f.loop_indices:
            skin.data.uv_layers[0].data[li].uv = cell_uv("hair")
cloth = rest_mesh(suit, "cloth")
only(cloth, lambda p: True)
thin(cloth, 1900)
to_atlas(cloth, 0.0, 0.5)
boots = rest_mesh(shoes, "boots")
only(boots, lambda p: True)
thin(boots, 360)
painted(boots, "boot")


def on_bone(o, bone):
    """The rest-placed plain part `o` carried by one bone."""
    g = o.vertex_groups.new(name=bone)
    g.add(range(len(o.data.vertices)), 1.0, "REPLACE")
    return o


def dome(name, rows, paint, n=14, brim=None):
    """A cap over the head in MPFB's frame (facing -y): rows [(z over the head's top, half width, half length,
    y offset)] from the top down."""
    top = max(v.co.z for v in skin.data.vertices)
    mid = sum((v.co.y for v in skin.data.vertices if v.co.z > top - 0.12)) / max(
        1, sum(1 for v in skin.data.vertices if v.co.z > top - 0.12))
    p = Part()
    rings = [[(w * math.sin(2 * math.pi * i / n), mid + dy - l * math.cos(2 * math.pi * i / n),
               top + z + (tilt * math.cos(2 * math.pi * i / n))) for i in range(n)] for z, w, l, dy, tilt in rows]
    crown = (0.0, mid + rows[0][3], top + rows[0][0] + 0.012)
    for i in range(n):
        j = (i + 1) % n
        p.face([crown, rings[0][i], rings[0][j]], paint, True)
        for a, b in zip(rings, rings[1:]):
            p.face([a[i], b[i], b[j], a[j]], paint, True)
    if brim:
        p.face([rings[-1][i] for i in range(n)][::-1], "dark")
        front = [rings[-1][i % n] for i in (-3, -2, -1, 0, 1, 2, 3)]
        out = [(x * 1.02, y - 0.075 * max(0.0, math.cos(k * 0.45)) , z - 0.018) for k, (x, y, z) in zip(range(-3, 4), front)]
        for a in range(6):
            p.face([front[a], front[a + 1], out[a + 1], out[a]], paint)
            p.face([front[a + 1], front[a], (out[a][0], out[a][1], out[a][2] - 0.004),
                    (out[a + 1][0], out[a + 1][1], out[a + 1][2] - 0.004)], "dark")
    else:
        p.face([rings[-1][i] for i in range(n)][::-1], "dark")
    return on_bone(p.obj(name), "head")


def eyeballs():
    p = Part()
    for s in "lr":
        c, r = eyes[s]
        r *= 0.96
        for u, paint in ((1.0, "eye"),):
            rows = [(math.radians(a), paint if a > 28 else "dark") for a in (0, 28, 60, 95)]
            n = 8
            ring = lambda a: [(c.x + r * math.sin(a) * math.cos(2 * math.pi * i / n), c.y - r * math.cos(a),  # noqa: E731
                               c.z + r * math.sin(a) * math.sin(2 * math.pi * i / n)) for i in range(n)]
            for (a, _), (b, q) in zip(rows, rows[1:]):
                ra, rb = ring(a), ring(b)
                for i in range(n):
                    j = (i + 1) % n
                    f = [ra[i], ra[j], rb[j], rb[i]] if a > 0 else [ra[0], rb[j], rb[i]]
                    p.face(f[::-1] if a > 0 else f, q, True)
    return on_bone(p.obj("eyes"), "head")


def belt():
    """The waist belt with two pouches, over the jacket, on the pelvis and the lower spine."""
    z = HEADS["spine_01"].z + 0.03
    pts = [v.co for v in cloth.data.vertices if abs(v.co.z - z) < 0.05 and abs(v.co.x) < 0.24]
    cy = (max(p.y for p in pts) + min(p.y for p in pts)) / 2
    p = Part()
    n = 20

    def ring(z):
        """Outside the jacket all round: each point as far out as the cloth reaches that way."""
        out = []
        for i in range(n):
            d = Vector((math.sin(2 * math.pi * i / n), -math.cos(2 * math.pi * i / n)))
            r = max(q.x * d.x + (q.y - cy) * d.y for q in pts) + 0.008
            out.append((r * d.x, cy + r * d.y, z))
        return out

    a, b = ring(z + 0.025), ring(z - 0.025)
    for i in range(n):
        p.face([a[i], b[i], b[(i + 1) % n], a[(i + 1) % n]], "belt", True)
    for sx in (-1, 1):
        x0, x1 = sorted((sx * 0.07, sx * 0.15))
        yf = a[0][1] * 0.93 + cy * 0.07
        p.slab([(yf - 0.04, z + 0.03), (yf + 0.03, z + 0.03), (yf + 0.03, z - 0.07), (yf - 0.04, z - 0.07)], x0, x1, "cloth")
    return on_bone(p.obj("belt"), "spine_01")


def man(name, hat):
    """One mesh of the body's parts with the bones' weights: [rest place, [(bone, weight)]] and the faces."""
    parts = [skin, hands, cloth, boots, hat, eyeballs(), belt()]
    copies = []
    for o in parts:
        c = o.copy()
        c.data = o.data.copy()
        scene.collection.objects.link(c)
        copies.append(c)
    with bpy.context.temp_override(object=copies[0], active_object=copies[0], selected_objects=copies,
                                   selected_editable_objects=copies):
        bpy.ops.object.join()
    o = copies[0]
    o.name = o.data.name = name
    groups = {g.index: g.name for g in o.vertex_groups if g.name in BONES}
    w = []
    for v in o.data.vertices:
        ws = [(groups[g.group], g.weight) for g in v.groups if g.group in groups and g.weight > 0.0]
        assert ws, "a vertex on no bone"
        t = sum(x for _, x in ws)
        w.append([(b, x / t) for b, x in ws])
    return o, [v.co.copy() for v in o.data.vertices], w


# --- Posing: the pose bones turned in the world, the mesh skinned here.
TURN = Matrix.Rotation(math.pi, 4, "Z")
pb = rig.pose.bones
for b in pb:
    b.rotation_mode = "QUATERNION"


def update():
    bpy.context.view_layer.update()


def world(b):
    return rig.matrix_world @ pb[b].matrix


def head(b):
    return world(b).translation


def turn(b, q, about=None):
    """The bone `b` turned by the world quaternion `q` about its head."""
    m = world(b)
    at = m.translation
    pb[b].matrix = rig.matrix_world.inverted() @ (
        Matrix.Translation(at) @ q.to_matrix().to_4x4() @ Matrix.Translation(-at) @ m)
    update()


def rot(b, axis, deg):
    turn(b, Matrix.Rotation(math.radians(deg), 3, Vector(axis)).to_quaternion())


def point(b, d):
    """The bone `b` swung the shortest way to point along `d`."""
    turn(b, (world(b).to_3x3() @ Vector((0, 1, 0))).rotation_difference(Vector(d)))


def limb(up, low, end, goal, pole):
    """Two bones brought to `goal` (the head of `end`), the joint between them toward `pole`."""
    a = head(up)
    l1, l2 = (HEADS[low] - HEADS[up]).length, (HEADS[end] - HEADS[low]).length
    d = goal - a
    if d.length > (l1 + l2) * 0.998:
        print("REACH", up, "short by", round(d.length - l1 - l2, 3))
        d = d.normalized() * (l1 + l2) * 0.998
    n = d.normalized()
    side = pole - a
    side = (side - n * side.dot(n)).normalized()
    x = (l1 * l1 - l2 * l2 + d.length_squared) / (2 * d.length)
    joint = a + n * x + side * math.sqrt(max(0.0, l1 * l1 - x * x))
    for bone, nxt, to in ((up, low, joint), (low, end, a + d)):
        turn(bone, (head(nxt) - head(bone)).rotation_difference(to - head(bone)))


def palm(s):
    """The palm's middle, and its frame: along the hand, across, out of the palm."""
    w, k = head("hand_" + s), head("middle_01_" + s)
    ax = (k - w).normalized()
    ac = head("index_01_" + s) - head("pinky_01_" + s)
    ac = (ac - ax * ac.dot(ax)).normalized()
    n = ax.cross(ac) * (1.0 if s == "l" else -1.0)
    return (w + k) / 2 + n * 0.02, Matrix((ax, ac, n)).transposed()


def hand(s, at, along, out, pole, curl):
    """The hand `s` with its palm's middle at `at`, pointing `along`, the palm facing `out`; the elbow toward `pole`."""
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


def reset(at, yaw=0.0):
    for b in pb:
        b.matrix_basis = Matrix()
    rig.matrix_world = Matrix.Translation(Vector(at)) @ Matrix.Rotation(math.radians(yaw), 4, "Z") @ TURN
    update()


def skinned(rest, weights):
    m = {b.name: rig.matrix_world @ b.matrix @ BONES[b.name].inverted() for b in pb}
    return [sum(((m[b] @ v) * w for b, w in ws), Vector()) for v, ws in zip(rest, weights)]


def foot(s, along, flat=True):
    point("foot_" + s, along)


PELVIS = HEADS["pelvis"].z
HIP = HEADS["thigh_l"].z
REST_DEG = 5.0
SHOULDER = Vector((0.165, 0.03, 1.115))  # the launcher's rest: the tube's axis over the right shoulder


def kneel(deg):
    """The gunner on his right knee, the launcher raised `deg`: the trunk leans back and the head up with it."""
    e = math.radians(deg)
    fwd, up = Vector((0, math.cos(e), math.sin(e))), Vector((0, -math.sin(e), math.cos(e)))
    k = (deg - REST_DEG) / 60.0
    shift = Vector((0.0, 0.0, 0.0))
    for _ in range(5):  # the hips moved until the shoulder is under the tube
        reset(Vector((0, 0, 0.51 - HIP)) + shift)
        rot("spine_01", (1, 0, 0), -6 + 10 * k)
        rot("spine_02", (1, 0, 0), -4 + 8 * k)
        rot("spine_01", (0, 0, 1), -10)
        rot("spine_02", (0, 0, 1), -8)
        rot("clavicle_r", (0, 1, 0), -7)  # the shoulder raised under the tube
        rot("clavicle_l", (0, 0, 1), -12)
        gap = SHOULDER - Vector((0, 0, 0.115)) - head("upperarm_r")
        shift += Vector((gap.x, gap.y, 0))
    print("KNEEL", deg, "the shoulder", [round(x, 3) for x in head("upperarm_r")], "shift", [round(x, 3) for x in shift])
    rot("neck_01", (0, 0, 1), 9)
    rot("neck_01", (1, 0, 0), 2 + 0.36 * deg)
    rot("head", (1, 0, 0), 0.36 * deg)
    rot("head", (0, 0, 1), 7)
    rot("head", (0, 1, 0), 9)  # the cheek to the tube
    limb("thigh_r", "calf_r", "foot_r", Vector((0.13, -0.40, 0.10)), Vector((0.16, 0.6, -0.9)))
    point("foot_r", (0.05, 0.35, -0.95))
    point("ball_r", (0, 1, 0.0))
    limb("thigh_l", "calf_l", "foot_l", Vector((-0.15, 0.41, 0.085)), Vector((-0.25, 0.9, 1.6)))
    point("foot_l", (-0.12, 0.85, -0.42))
    point("ball_l", (-0.1, 1, 0))
    p = SHOULDER
    right = Vector((1, 0, 0))
    hand("r", p + fwd * 0.285 - up * 0.125 + right * 0.03, fwd * 0.8 + up * 0.25 - right * 0.25, -right,
         p + Vector((0.32, 0.12, -0.5)), 62)
    hand("l", p + fwd * (0.41 - 0.07 * max(0.0, k - 0.5)) - up * 0.115 - right * 0.02, fwd * 0.55 + right * 0.6 + up * 0.1, up,
         p + Vector((-0.25, 0.2, -0.7)), 40)


MATE = Vector((-1.15, -0.2, 0.0))
SPARE_MID = Vector((0.03, 0.27, 1.17))
SPARE_DIR = Vector((-0.62, 0.12, 0.70)).normalized()


def stand():
    """The second man, on his feet with the knees bent, the spare tube held across the chest, looking up ahead."""
    reset(Vector((0, -0.02, -0.055)))
    rot("spine_01", (1, 0, 0), -7)
    rot("spine_02", (1, 0, 0), -5)
    rot("neck_01", (1, 0, 0), 12)
    rot("head", (1, 0, 0), 10)
    rot("head", (0, 0, 1), -14)
    limb("thigh_l", "calf_l", "foot_l", Vector((-0.17, 0.17, 0.085)), Vector((-0.25, 2, 0.6)))
    limb("thigh_r", "calf_r", "foot_r", Vector((0.17, -0.17, 0.085)), Vector((0.35, 2, 0.4)))
    for s, x in (("l", -0.25), ("r", 0.4)):
        point("foot_" + s, (x, 0.85, -0.42))
        point("ball_" + s, (x, 1, 0))
    d = SPARE_DIR
    n = Vector((0, 1, 0)) - d * d.y
    n.normalize()
    side = d.cross(n)
    hand("r", SPARE_MID - d * 0.27 - side * 0.045, n * 0.75 + d * 0.1 - side * 0.1, side, (0.5, -0.1, 0.8), 66)
    hand("l", SPARE_MID + d * 0.22 - side * 0.045, n * 0.75 + Vector((0.4, 0, 0.1)), side, (-0.6, -0.1, 0.75), 66)


def build(kind):
    tube, length, _, front = TEAMS[kind]
    objs = []
    o, rest, w = man("gunner", HELMET)
    kneel(REST_DEG)
    keys = [skinned(rest, w)]
    for deg in (35, 65):
        kneel(deg)
        keys.append(skinned(rest, w))
    for v, c in zip(o.data.vertices, keys[0]):
        v.co = c
    o.shape_key_add(name="Basis")
    for deg, c in zip((35, 65), keys[1:]):
        k = o.shape_key_add(name="aim_%d" % deg)
        k.data.foreach_set("co", np.array(c, np.float32).ravel())
    objs.append(o)
    p = Part()
    tube(p)
    mouth(p, kind)
    launcher = p.obj("launcher")
    launcher.location = SHOULDER
    objs.append(launcher)
    r = loaded(kind)
    r.parent = launcher
    objs.append(r)
    o, rest, w = man("mate", CAP)
    stand()
    yaw = Matrix.Translation(MATE) @ Matrix.Rotation(math.radians(-14), 4, "Z")
    for v, c in zip(o.data.vertices, skinned(rest, w)):
        v.co = yaw @ c
    objs.append(o)
    q = Vector((0, 1, 0)).rotation_difference(SPARE_DIR).to_matrix().to_4x4()
    at = yaw @ Matrix.Translation(SPARE_MID) @ q @ Matrix.Translation((0, length / 2 - front, 0))
    p = Part()
    tube(p, True)
    mouth(p, kind)
    spare = p.obj("spare")
    spare.data.transform(at)
    objs.append(spare)
    p = Part()
    p.tube([(front + 0.02, 0.05, "black"), (front - 0.03, TEAMS[kind][2] + 0.012, "black")])
    p.tube([(front - length + 0.02, 0.048, "black"), (front - length - 0.012, 0.045, "black")])
    caps = p.obj("spare_caps")
    caps.data.transform(at)
    objs.append(caps)
    total = 0
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(MAT)
        for f in o.data.polygons:
            f.material_index = 0
        n = sum(len(f.vertices) - 2 for f in o.data.polygons)
        total += n
        print("MODEL", kind, o.name, "tris", n)
    print("MODEL", kind, "all tris", total)
    out = os.path.join(OUT, kind)
    os.makedirs(out, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, kind + ".glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_morph=True, export_morph_normal=True,
                              export_image_format="JPEG", export_image_quality=88, export_skins=False)
    with open(os.path.join(out, "license.txt"), "w") as f:
        f.write(LICENCE % (kind.replace("_", " ")))
    for o in objs:
        bpy.data.objects.remove(o)


LICENCE = """Model Information:
* title:	%s, low poly
* source:	Modern IAF, tools/enemy_models/manpads.py (docs/ai.md section 15.4)
* author:	Modern IAF (our own model); the men's bodies, clothes, shoes and skin from the MakeHuman system assets
	(https://static.makehumancommunity.org/), changed by us

Model License:
* the repository's licence (LICENSE); the MakeHuman system assets CC0 1.0
"""

MAT = material()
HELMET = dome("helmet", [(0.024, 0.045, 0.055, 0.0, 0), (0.010, 0.090, 0.109, 0.002, 0), (-0.035, 0.115, 0.143, 0.004, 0),
                         (-0.085, 0.124, 0.152, 0.004, 0.004), (-0.125, 0.134, 0.163, 0.002, 0.012)], "helmet")
CAP = dome("cap", [(0.014, 0.060, 0.075, 0.0, 0), (0.004, 0.086, 0.104, 0.0, 0), (-0.045, 0.091, 0.110, 0.0, 0.0),
                   (-0.088, 0.089, 0.109, 0.0, 0.008)], "cloth", brim=True)
for t in TEAMS:
    build(t)
