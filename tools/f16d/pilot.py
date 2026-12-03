# The pilot's body seen from the 3D cockpits (Modern IAF; modern-iaf/docs/cockpit.md §5.3): an MPFB 2 / MakeHuman body
# (CC0) of lean build in Elvaerwyn's coverall from the MakeHuman Suits03 pack (CC-BY) as the flight suit, with our
# own G-suit, harness, lap belt, kneeboard, boots and gloves over it (shared/extra/models/cockpit3d/SOURCES.md). No
# head: the view is from the eye. The body is rigged with MPFB's game-engine skeleton and posed per jet from JETS: the
# torso reclined as the seat, the eye on the cockpit's eye, the hands on the stick's and the throttle's grips, the feet
# on the pedals. The rig is cut away before export; two shape keys (`throttle_idle`, `throttle_full`) hold the left
# arm re-posed onto the throttle's grip at its travel's ends (cockpit3d.gd _pilot_throttle).
# The output's name picks the jet and the body: <model>_pilot.glb (male) or <model>_pilot_female.glb; <model>.json
# beside it gives the eye and the model's scale (the F-35I's half size, about the eye).
#
#   blender -b --python tools/f16d/pilot.py -- <elvs_male_coveralls_1.mhclo> shared/extra/models/cockpit3d/f16_pilot.glb
#
# Needs Blender 5.2 LTS or later with the MPFB 2 extension (2.0.18, repository user_default).
import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from bl_ext.user_default.mpfb.services.humanservice import HumanService
from bl_ext.user_default.mpfb.services.targetservice import TargetService

SUIT, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
NAME = os.path.basename(OUT).removesuffix(".glb")
FEMALE = NAME.endswith("_female")
MODEL = NAME.removesuffix("_female").removesuffix("_pilot")
# f16_h.gltf's root (tools/f16d/cockpit3d.py original_root), in Blender's frame: the glb hangs its mesh under a root
# there, so its vertices keep the cockpit model's frame.
ROOT_AT = Vector((0.001, 0.001, 0.001))
# Each jet's pose, in real metres about the eye (Godot's axes: x right, y up, -z forward). `recline`: the seat back's
# angle from the vertical (deg). `stick`, `throttle`: the right and the left palm's centre, set so each
# glove's middle sits on its grip (the throttle at rest; test_cockpit_view.gd); `ankle`: the left ankle joint (the right one mirrored); `knee_out`: how far out of the hip-ankle line the
# knees go (m). The grips are measured on each cockpit model (f16.glb anim006, the stick's grip, and THROTTLE's head;
# f35i.glb side_stick and throttle).
JETS = {
    # The F-16: the ACES II seat leans back 30°. The pedals: FlightGear's F-16 boots' soles (toes 1.07 m ahead of the
    # eye, 0.61 m under it). The throttle turns about its pivot (f16.glb's THROTTLE node), 40° either way (f16.json
    # THROTTLE: 40 - 80 t).
    "f16": {"recline": 30.0, "stick": Vector((0.307, -0.555, -0.305)), "throttle": Vector((-0.402, -0.53, -0.185)),
            "ankle": Vector((-0.14, -0.72, -0.95)), "knee_out": 0.07,
            "throttle_pivot": Vector((-0.491, 0.119, -3.239)), "throttle_travel_deg": 40.0},
    # The F-35I (docs/f35i.md §4.1 "Eye position" 6: the feet on the pedals 0.90 m ahead, 0.79 m under the eye; the
    # knees either side of the centre pedestal); the throttle slides (f35i.json throttle).
    "f35i": {"recline": 18.0, "stick": Vector((0.371, -0.43, -0.181)), "throttle": Vector((-0.375, -0.465, -0.28)),
             "ankle": Vector((-0.165, -0.76, -0.74)), "knee_out": 0.08},
}
JET = JETS[MODEL]
META = json.load(open(os.path.join(os.path.dirname(OUT), MODEL + ".json")))
EYE = Vector(META["eye"])
SCALE = float(META.get("scale", 1.0))
# The colours (linear), after IAF fighter crews' gear in the IDF Spokesperson's photos (SOURCES.md): the suit's grey-
# green sage (about #6B7563 in daylight), the G-suit a little lighter, pale blue-grey harness webbing with steel
# fittings; the gloves (not seen in the photos) grey-green Nomex, inferred; black boots. The names begin with pilot_
# (cockpit3d.gd's dim fill).
# The suit's sheet in sRGB: the sage matched by eye in the game's cockpit light to the G-suit beside it (the
# sheet shows lighter than a plain colour of the same value; inferred).
SAGE_SHEET = (0.27, 0.29, 0.24)
COLOURS = {"pilot_gsuit": ((0.2, 0.215, 0.17), 0.9), "pilot_pocket": ((0.16, 0.175, 0.135), 0.9),
           "pilot_harness": ((0.17, 0.2, 0.27), 0.8), "pilot_glove": ((0.13, 0.14, 0.10), 0.85),
           "pilot_boot": ((0.012, 0.012, 0.012), 0.55), "pilot_metal": ((0.35, 0.35, 0.35), 0.4),
           "pilot_strap": ((0.02, 0.02, 0.02), 0.8), "pilot_board": ((0.05, 0.05, 0.055), 0.6),
           "pilot_zip": ((0.03, 0.035, 0.03), 0.6), "pilot_velcro": ((0.11, 0.12, 0.08), 1.0),
           "pilot_flag": ((0.8, 0.8, 0.8), 0.9)}


def godot(b):
    return Vector((b.x, b.z, -b.y))


def blender(g):
    return Vector((g.x, -g.z, g.y))


def mirror(v):
    return Vector((-v.x, v.y, v.z))


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# --- The body, its rig and the suit (MPFB's frame: metres, facing -Y, +X the body's left).
bpy.ops.wm.read_factory_settings(use_empty=True)
macro = TargetService.get_default_macro_info_dict()
macro["gender"] = 0.0 if FEMALE else 1.0
macro["weight"] = 0.4  # a fit build: a little leaner than MakeHuman's average (0.5)
basemesh = HumanService.create_human(macro_detail_dict=macro)
rig = HumanService.add_builtin_rig(basemesh, "game_engine")
suit = HumanService.add_mhclo_asset(SUIT, basemesh, subdiv_levels=0)
scene = bpy.context.scene


def frozen(o, name):
    """`o` as a plain mesh at rest: its masks and shape keys applied, its armature off, its vertex groups kept."""
    for m in o.modifiers:
        if m.type == "ARMATURE":
            m.show_viewport = False
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
    out = bpy.data.objects.new(name, me)
    scene.collection.objects.link(out)
    out.matrix_world = o.matrix_world
    for g in o.vertex_groups:
        if g.name not in out.vertex_groups:
            out.vertex_groups.new(name=g.name)
    return out


skin = frozen(basemesh, "skin")
cloth = frozen(suit, "suit")
bones = {b.name: (b.head_local.copy(), b.tail_local.copy()) for b in rig.data.bones}
HAND = ["hand_", "index_", "middle_", "ring_", "pinky_", "thumb_"]


def weights(o, names):
    """Each vertex's summed weight in the vertex groups whose names begin with one of `names`."""
    gi = {g.index for g in o.vertex_groups if any(g.name.startswith(n) for n in names)}
    return [sum(g.weight for g in v.groups if g.group in gi) for v in o.data.vertices]


def keep_faces(o, keep):
    """`o` without the faces `keep(polygon)` refuses, and the vertices they leave."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    drop = [bm.faces[p.index] for p in o.data.polygons if not keep(p)]
    bmesh.ops.delete(bm, geom=drop, context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


# The skin: only the hands (gloved) and the feet (booted) show; the head and neck go (the view is from the eye).
hand_w = weights(skin, HAND)
foot_w = weights(skin, ["foot_", "ball_"])
keep_faces(skin, lambda p: all(hand_w[i] > 0.5 or foot_w[i] > 0.5 for i in p.vertices))
hand_w = weights(skin, HAND)
# The feet (in the boots) need little detail: they go down to a fifth.
boots = skin.vertex_groups.new(name="boots")
for v, w in zip(skin.data.vertices, hand_w):
    boots.add([v.index], 1.0 - w, "REPLACE")
dec = skin.modifiers.new("decimate", "DECIMATE")
dec.ratio = 0.35
dec.vertex_group = "boots"
dec.vertex_group_factor = 1.0
bpy.context.view_layer.objects.active = skin
bpy.ops.object.modifier_apply(modifier="decimate")
skin.vertex_groups.remove(skin.vertex_groups["boots"])
hand_w = weights(skin, HAND)
# The suit welded where MakeHuman's pieces (the zip, the collar, the pockets) meet the body of it.
bm = bmesh.new()
bm.from_mesh(cloth.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
bm.to_mesh(cloth.data)
bm.free()
print("PILOT suit triangles", tris(cloth), "skin", tris(skin))

mats = {}
for n, (rgb, rough) in COLOURS.items():
    m = bpy.data.materials.new(n)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    mats[n] = m
hip = {s: bones["thigh_" + s][0] for s in "lr"}
knee = {s: bones["calf_" + s][0] for s in "lr"}
ankle = {s: bones["foot_" + s][0] for s in "lr"}
SX = {"l": 1.0, "r": -1.0}  # the body's left is +X
hz = hip["l"].z
sh_z = bones["clavicle_l"][1].z
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


# --- Our gear's outlines are planes: the suit is split along each before the faces are picked by their centres, so
# every edge is straight (picked on the suit's own triangles, the edges came out ragged).
def ring(a, b, t0, t1):
    """The band of a limb from `t0` to `t1` along a-b (0 at a, 1 at b), as two planes across it."""
    d = (b - a).normalized()
    return [(a.lerp(b, t0), d), (a.lerp(b, t1), -d)]


def half(s):
    return [(Vector(), X * SX[s])]


def box_planes(lo, hi):
    """Inside lo..hi on the axes where they are not None."""
    out = []
    for i, ax in enumerate((X, Y, Z)):
        if lo[i] is not None:
            out.append((ax * lo[i], ax))
        if hi[i] is not None:
            out.append((ax * hi[i], -ax))
    return out


def wedge(a, b, ref, toward, deg0, deg1):
    """The part of a limb round its axis a-b from `deg0` to `deg1` (deg): 0 toward `ref`, 90 toward `toward`."""
    d = (b - a).normalized()
    r0 = (ref - d * ref.dot(d)).normalized()
    r90 = (toward - d * toward.dot(d) - r0 * toward.dot(r0)).normalized()

    def radial(deg):
        return r0 * math.cos(math.radians(deg)) + r90 * math.sin(math.radians(deg))

    def tangent(deg):
        return -r0 * math.sin(math.radians(deg)) + r90 * math.cos(math.radians(deg))

    return [(a, tangent(deg0)), (a, -tangent(deg1)), (a, radial((deg0 + deg1) / 2.0))]


def cut(bm, planes, centre, radius):
    """`bm` split along each plane (point, normal) near `centre`."""
    for co, no in planes:
        near = [f for f in bm.faces if (f.calc_center_median() - centre).length < radius]
        geom = list({v for f in near for v in f.verts}) + list({e for f in near for e in f.edges}) + near
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-6, plane_co=co, plane_no=no)


def inside(c, planes):
    return all((c - co).dot(no) >= 0.0 for co, no in planes)


def picked(bm, regions):
    """The faces whose centres lie in one of `regions` ([planes, centre, radius]), after `bm` is cut along them."""
    for planes, centre, radius in regions:
        cut(bm, planes, centre, radius)
    bm.faces.ensure_lookup_table()
    out = set()
    for f in bm.faces:
        c = f.calc_center_median()
        if any((c - centre).length < radius and inside(c, planes) for planes, centre, radius in regions):
            out.add(f)
    return out


def push(bm, faces, by):
    """The vertices of `faces` moved `by` m out along their normals."""
    bm.normal_update()
    vs = {v for f in faces for v in f.verts}
    for v in vs:
        v.co += v.normal * by


def islands(faces):
    left, out = set(faces), []
    while left:
        st, isl = [left.pop()], []
        while st:
            f = st.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g in left:
                        left.remove(g)
                        st.append(g)
        out.append(isl)
    return out


def mid(a, b):
    return (a + b) / 2.0


# The CSU-13B/P G-suit, over the suit itself (its faces take the G-suit's colour and stand 1 cm out): the belly's
# bladder from the hips 20 cm up, each leg from the hip to above the ankle, the knee left open.
GSUIT = [[box_planes((-0.25, None, hz - 0.02), (0.25, None, hz + 0.2)), Vector((0, 0, hz + 0.1)), 0.45]]
for s in "lr":
    GSUIT += [[ring(hip[s], knee[s], 0.0, 0.84) + half(s), mid(hip[s], knee[s]), 0.4],
              [ring(knee[s], ankle[s], 0.14, 0.86) + half(s), mid(knee[s], ankle[s]), 0.4]]
cloth.data.materials.append(mats["pilot_gsuit"])
cloth.data.materials.append(mats["pilot_zip"])
bm = bmesh.new()
bm.from_mesh(cloth.data)
# The suit's own zip (a thin piece of MakeHuman's coverall down the front's middle) in the zip's dark.
for isl in islands(bm.faces):
    vs = [v.co for f in isl for v in f.verts]
    w = max(v.x for v in vs) - min(v.x for v in vs)
    h = max(v.z for v in vs) - min(v.z for v in vs)
    if w < 0.04 and h > 0.3 and abs(sum(v.x for v in vs) / len(vs)) < 0.01:
        for f in isl:
            f.material_index = 2
        print("PILOT zip", len(isl), "faces", round(w, 3), "wide", round(h, 3), "long")
g = picked(bm, GSUIT)
for f in g:
    f.material_index = 1
push(bm, g, 0.01)
bm.to_mesh(cloth.data)
bm.free()


def shell(name, regions, lift, material):
    """Our own part: the suit's faces in `regions`, copied and moved `lift` m out."""
    bm = bmesh.new()
    bm.from_mesh(cloth.data)
    take = picked(bm, regions)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in take], context="FACES_ONLY")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    push(bm, bm.faces, lift)
    print("PILOT", name, len(bm.faces), "faces in", len(islands(bm.faces)), "pieces")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(material)
    for p in me.polygons:
        p.material_index = 0
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    for vg in cloth.vertex_groups:
        o.vertex_groups.new(name=vg.name)
    return o


def strap(pts, outs, w, keep):
    """A strap `w` m wide along the polyline `pts`: each leg's band between the bisectors of its corners (`outs`: each
    leg's outward direction), within the half-spaces `keep`."""
    regions = []
    dirs = [(b - a).normalized() for a, b in zip(pts, pts[1:])]
    for i, (a, b) in enumerate(zip(pts, pts[1:])):
        d = dirs[i]
        n = d.cross(outs[i]).normalized()
        m0 = (dirs[i - 1] + d).normalized() if i > 0 else d
        m1 = (d + dirs[i + 1]).normalized() if i + 1 < len(dirs) else d
        regions.append([[(a + n * w, -n), (a - n * w, n), (a, m0), (b, -m1)] + keep[i], mid(a, b),
                        (b - a).length / 2.0 + 0.08])
    return regions


# The harness (the IAF's torso harness over the G-suit): the shoulder straps over the shoulders and down the chest to
# the Koch fittings, the lap belt across the hips, a loop round each thigh under the crotch.
HARNESS = []
chest_fit = {}
for s in "lr":
    sx = SX[s]
    pts = [Vector((0.09 * sx, 0.12, sh_z + 0.02)), Vector((0.10 * sx, -0.02, sh_z + 0.04)),
           Vector((0.10 * sx, -0.12, sh_z - 0.08)), Vector((0.085 * sx, -0.14, sh_z - 0.20)),
           Vector((0.07 * sx, -0.14, hz + 0.03))]
    chest_fit[s] = pts[3]
    front = [(Vector((0, 0.0, 0)), -Y)]
    HARNESS += strap(pts, [Z, -Y + Z, -Y, -Y], 0.022, [[(Vector((0, 0, sh_z - 0.03)), Z)], [(Vector((0, 0.04, 0)), -Y)], front, front])
    HARNESS.append([ring(hip[s], knee[s], 0.1, 0.17) + half(s), hip[s].lerp(knee[s], 0.13), 0.2])
HARNESS.append([box_planes((-0.2, None, hz - 0.035), (0.2, 0.0, hz + 0.01)), Vector((0, -0.1, hz)), 0.3])
KNEEBOARD_T = 0.62  # the kneeboard's place down the right thigh (0 the hip, 1 the knee)
parts = [shell("harness", HARNESS, 0.008, mats["pilot_harness"]),
         shell("kneeboard_strap", [[ring(hip["r"], knee["r"], KNEEBOARD_T - 0.22, KNEEBOARD_T - 0.17) + half("r"),
                                    hip["r"].lerp(knee["r"], KNEEBOARD_T - 0.2), 0.2]], 0.006, mats["pilot_strap"])]
# The G-suit's flapped pockets on the outer front of the thighs (the right one further out, clear of the kneeboard).
for s, (a0, a1) in (("l", (15.0, 95.0)), ("r", (50.0, 125.0))):
    out = X * SX[s]
    parts.append(shell("gsuit_pocket_" + s, [[ring(hip[s], knee[s], 0.3, 0.62) + wedge(hip[s], knee[s], -Y, out, a0, a1),
                                               hip[s].lerp(knee[s], 0.46), 0.25]], 0.01, mats["pilot_pocket"]))
    parts.append(shell("gsuit_flap_" + s, [[ring(hip[s], knee[s], 0.29, 0.37) + wedge(hip[s], knee[s], -Y, out, a0 - 2, a1 + 2),
                                             hip[s].lerp(knee[s], 0.33), 0.25]], 0.014, mats["pilot_gsuit"]))
# The suit's own: the velcro name field on the left chest, the zipped pen pocket and the flag's plain patch on the upper
# left sleeve (plain shapes, no insignia).
ua = bones["upperarm_l"]
parts += [shell("velcro", [[box_planes((0.045, None, sh_z - 0.17), (0.135, 0.0, sh_z - 0.10)),
                            Vector((0.09, -0.1, sh_z - 0.135)), 0.15]], 0.003, mats["pilot_velcro"]),
          shell("sleeve_pocket", [[ring(ua[0], ua[1], 0.38, 0.62) + wedge(ua[0], ua[1], X, -Y, -40.0, 40.0),
                                   ua[0].lerp(ua[1], 0.5), 0.15]], 0.006, mats["pilot_pocket"]),
          shell("flag", [[ring(ua[0], ua[1], 0.14, 0.28) + wedge(ua[0], ua[1], X, -Y, -32.0, 32.0),
                          ua[0].lerp(ua[1], 0.21), 0.15]], 0.004, mats["pilot_flag"])]


def box(name, size, at, material, group):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bmesh.ops.translate(bm, vec=at, verts=bm.verts)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    o.vertex_groups.new(name=group).add(list(range(len(me.vertices))), 1.0, "REPLACE")
    return o


def front_of(p, r=0.06):
    """The suit's front surface nearest `p` (rest: the front is -Y)."""
    near = [f.center for f in cloth.data.polygons if (f.center - p).length < r and f.normal.y < -0.4]
    return min(near, key=lambda c: c.y) if near else p


# The buckles: the Koch fittings at the chest and the lap belt's buckle.
for s in "lr":
    parts.append(box("fitting", (0.045, 0.02, 0.05), front_of(chest_fit[s]) + Vector((0, -0.02, 0)),
                     mats["pilot_metal"], "spine_03"))
parts.append(box("buckle", (0.07, 0.02, 0.05), front_of(Vector((0, -0.15, hz - 0.012)), 0.1)
                 + Vector((0, -0.02, 0)), mats["pilot_metal"], "pelvis"))
# The kneeboard's plate under the notebook's card, strapped on the right thigh, carried by it: its top face's centre and
# axes become the node `kneeboard` (kneeboard.gd lays the card on it).
kc = hip["r"].lerp(knee["r"], KNEEBOARD_T)
top = front_of(Vector((kc.x, kc.y - 0.1, kc.z)), 0.15)
board = box("board", (0.145, 0.01, 0.205), Vector((kc.x, top.y - 0.014, kc.z)), mats["pilot_board"], "thigh_r")
parts.append(board)

# The suit's own sheet made sage green (its weave and seams kept as the luminance), at most 2048².
for m in cloth.data.materials[:1]:
    m.name = "pilot_suit"
    for node in m.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image is not None and "normal" not in node.image.name.lower():
            img = node.image
            if max(img.size) > 2048:
                img.scale(min(img.size[0], 2048), min(img.size[1], 2048))
            px = list(img.pixels)
            lum = [0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2] for i in range(0, len(px), 4)]
            mean = sum(lum) / len(lum)
            for k, lu in enumerate(lum):
                # The folds kept, the coverall's printed patches and badges flattened away (a plain suit).
                f = min(max(lu / mean, 0.88), 1.06)
                px[4 * k:4 * k + 3] = [c * f for c in SAGE_SHEET]
            img.pixels = px
skin.data.materials.clear()
skin.data.materials.append(mats["pilot_glove"])
skin.data.materials.append(mats["pilot_boot"])
for p in skin.data.polygons:
    p.material_index = 0 if all(hand_w[i] > 0.5 for i in p.vertices) else 1
for v in skin.data.vertices:  # the gloves and boots a little proud of the skin
    v.co += v.normal * (0.003 if hand_w[v.index] > 0.5 else 0.008)

bpy.ops.object.select_all(action="DESELECT")
for o in [cloth, skin] + parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = cloth
bpy.ops.object.join()
body = cloth
body.name = "pilot_body"
for o in (basemesh, suit):
    bpy.data.objects.remove(o)
body.parent = None
print("PILOT joined triangles", tris(body))

# --- The pose: Blender's frame of the cockpit model in real metres (scaled about the eye last).
eye_b = blender(EYE)
pb = rig.pose.bones
rig.rotation_mode = "XYZ"
rig.rotation_euler = (-math.radians(JET["recline"]), 0.0, math.pi)  # facing forward (+Y), leaning back
eye_rest = bones["head"][0] + Vector((0.0, -0.09, 0.075))  # between the eyes: 9 cm ahead of the head joint, 7.5 over
# The head upright over the reclined torso (the pilot looks ahead, not up the seat's back): the neck and the head each
# bend half the recline forward, so the eye sits forward and over the chest as a seated pilot's does.
for name in ("neck_01", "head"):
    pb[name].rotation_mode = "XYZ"
    pb[name].rotation_euler.x = math.radians(JET["recline"] / 2.0)
bpy.context.view_layer.update()


def eye_now():
    m = rig.matrix_world @ pb["head"].matrix @ pb["head"].bone.matrix_local.inverted()
    return m @ eye_rest


rig.location += eye_b - eye_now()
bpy.context.view_layer.update()
up = (rig.matrix_world.to_3x3() @ pb["head"].matrix.to_3x3() @ Vector((0, 1, 0))).normalized()
print("PILOT head axis (Godot)", tuple(round(x, 3) for x in godot(up)), "eye off by", (eye_now() - eye_b).length)


def empty(name, at):
    e = bpy.data.objects.new(name, None)
    scene.collection.objects.link(e)
    e.location = at
    return e


def target(g):
    """The real point `g` about the eye (Godot's axes) in Blender's frame of the cockpit model."""
    return eye_b + blender(g)


def ik(bone, goal, pole):
    c = pb[bone].constraints.new("IK")
    c.target = goal
    c.pole_target = pole
    c.chain_count = 2
    return c


def solve_pole(c, mid_bone, want):
    """The pole angle whose solve puts the chain's middle joint nearest `want` (Blender, world)."""
    best = None
    for a in range(-180, 180, 10):
        c.pole_angle = math.radians(a)
        bpy.context.view_layer.update()
        d = (rig.matrix_world @ pb[mid_bone].head - want).length
        if best is None or d < best[0]:
            best = (d, a)
    c.pole_angle = math.radians(best[1])
    bpy.context.view_layer.update()


# The legs: the ankle on the pedal, the knee up and a little out.
for s in "lr":
    goal = empty("ankle_" + s, target(JET["ankle"] if s == "l" else mirror(JET["ankle"])))
    h = rig.matrix_world @ pb["thigh_" + s].head
    pole_at = (h + goal.location) / 2.0 + Vector((-JET["knee_out"] if s == "l" else JET["knee_out"], 0.0, 0.35))
    solve_pole(ik("calf_" + s, goal, empty("knee_pole_" + s, pole_at)), "calf_" + s, pole_at)
    print(f"PILOT {s} leg (about the eye): hip {godot(h) - EYE}, knee {godot(rig.matrix_world @ pb['calf_' + s].head) - EYE}, "
          f"ankle {godot(rig.matrix_world @ pb['foot_' + s].head) - EYE}")

# The hands: a handshake grip, the palm toward the grip, the fingers closed round it.
FINGERS = ("index", "middle", "ring", "pinky")


def palm(s):
    """The palm's centre and frame (Blender, world): the hand's axis (wrist to the middle knuckle), across (the little
    finger to the index) and the normal out of the palm."""
    m = rig.matrix_world
    w = m @ pb["hand_" + s].head
    k = m @ pb["middle_01_" + s].head
    ax = (k - w).normalized()
    across = m @ pb["index_01_" + s].head - m @ pb["pinky_01_" + s].head
    across = (across - ax * across.dot(ax)).normalized()
    n = ax.cross(across)
    if n.dot(m @ pb["middle_03_" + s].tail - k) < 0.0:  # the fingers bend toward the palm
        n = -n
    return (w + k) / 2.0 + n * 0.012, Matrix((ax, ax.cross(n), n)).transposed()


def grip_frame(s, throttle):
    """The palm's frame on a grip (Blender, world): the hand's axis forward and a little down, the palm facing in (the
    stick) or in and down (the throttle's head)."""
    fwd = Vector((0.0, 1.0, -0.25)).normalized()
    inward = Vector((1.0 if s == "l" else -1.0, 0.0, -0.6 if throttle else -0.15))
    inward = (inward - fwd * inward.dot(fwd)).normalized()
    return Matrix((fwd, fwd.cross(inward), inward)).transposed()


def curl(s, deg_fingers, deg_thumb):
    """The fingers closed `deg_fingers` at each joint toward the palm, the thumb `deg_thumb`."""
    bpy.context.view_layer.update()
    n = palm(s)[1].col[2]
    for b in pb:
        name = b.name
        if not name.endswith("_" + s) or not name.startswith(FINGERS + ("thumb_02", "thumb_03")):
            continue
        z = (rig.matrix_world.to_3x3() @ b.bone.matrix_local.to_3x3()).col[2]
        b.rotation_mode = "XYZ"
        deg = deg_thumb if name.startswith("thumb") else deg_fingers
        b.rotation_euler.x = math.radians(deg) * (1.0 if z.dot(n) > 0.0 else -1.0)


hand = {}
for s, throttle in (("r", False), ("l", True)):
    curl(s, 45.0 if throttle else 62.0, 25.0)
    rest = palm(s)[1]
    turn = empty("turn_" + s, Vector())
    turn.rotation_mode = "QUATERNION"
    q = (grip_frame(s, throttle) @ rest.inverted()).to_quaternion()
    turn.rotation_quaternion = q @ (rig.matrix_world @ pb["hand_" + s].matrix).to_quaternion()
    c = pb["hand_" + s].constraints.new("COPY_ROTATION")
    c.target = turn
    sh = rig.matrix_world @ pb["upperarm_" + s].head
    elbow = sh + Vector((0.12 if s == "l" else -0.12, -0.05, -0.30))
    wrist = empty("wrist_" + s, sh)
    hand[s] = (wrist, turn, ik("lowerarm_" + s, wrist, empty("elbow_pole_" + s, elbow)), elbow)


def place_hand(s, palm_at):
    """The wrist's target moved until the palm's centre sits at `palm_at` (Blender, world)."""
    wrist, turn, cons, elbow = hand[s]
    wrist.location = palm_at
    bpy.context.view_layer.update()
    solve_pole(cons, "lowerarm_" + s, elbow)
    for _ in range(10):
        wrist.location += palm_at - palm(s)[0]
        bpy.context.view_layer.update()
    return palm(s)[0]


got_r = place_hand("r", target(JET["stick"]))
got_l = place_hand("l", target(JET["throttle"]))
print("PILOT right palm", godot(got_r) - EYE, "on the stick", JET["stick"])
print("PILOT left palm", godot(got_l) - EYE, "on the throttle", JET["throttle"])


BONE_OF = {g.index: g.name for g in body.vertex_groups if g.name in rig.data.bones}


def posed():
    """The body's vertices as posed now (Blender, world): each skinned by its bones' weights (linear blend)."""
    bpy.context.view_layer.update()
    m = {b.name: rig.matrix_world @ b.matrix @ b.bone.matrix_local.inverted() for b in pb}
    out = []
    for v in body.data.vertices:
        acc, tw = Vector(), 0.0
        for g in v.groups:
            name = BONE_OF.get(g.group)
            if name is not None and g.weight > 0.0:
                acc += (m[name] @ v.co) * g.weight
                tw += g.weight
        assert tw > 0.0, f"vertex {v.index} on no bone"
        out.append(acc / tw)
    return out


pose = posed()
keys = {}
turn_l = hand["l"][1]
q_rest = turn_l.rotation_quaternion.copy()
if "throttle_pivot" in JET:
    piv = blender(JET["throttle_pivot"])
    for name, deg in (("throttle_idle", JET["throttle_travel_deg"]), ("throttle_full", -JET["throttle_travel_deg"])):
        r = Matrix.Rotation(math.radians(deg), 3, "X")  # Godot's Basis(X, deg) is Blender's turn about X too
        turn_l.rotation_quaternion = r.to_quaternion() @ q_rest
        place_hand("l", piv + r @ (got_l - piv))
        keys[name] = posed()
else:
    slide = META["animations"]["throttle"][0]["table"]
    for name, z in (("throttle_idle", slide[0][1]), ("throttle_full", slide[-1][1])):
        place_hand("l", got_l + blender(Vector((0.0, 0.0, -z / SCALE))))
        keys[name] = posed()
turn_l.rotation_quaternion = q_rest
# The kneeboard's card (kneeboard.gd) on the plate's top face: x the pilot's right, y toward the knee, z out of the
# plate, as the thigh carries it. glTF's node axes are Blender's turned (x, z, -y).
thigh = rig.matrix_world @ pb["thigh_r"].matrix @ pb["thigh_r"].bone.matrix_local.inverted()
card_rest = Vector((kc.x, top.y - 0.0205, kc.z))
card_axes = (thigh.to_3x3() @ Matrix(((-1, 0, 0), (0, 0, -1), (0, -1, 0))).transposed()).normalized()
TO_GLTF = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))
card_at = thigh @ card_rest

# --- Frozen into the mesh: the pose and the two keys, carried into the cockpit's frame (scaled about the eye).
to_model = Matrix.Translation(eye_b) @ Matrix.Scale(SCALE, 4) @ Matrix.Translation(-eye_b)
for v, p in zip(body.data.vertices, pose):
    v.co = to_model @ p - ROOT_AT
body.shape_key_add(name="Basis", from_mix=False)
for name, pts in keys.items():
    k = body.shape_key_add(name=name, from_mix=False)
    for i, p in enumerate(pts):
        k.data[i].co = to_model @ p - ROOT_AT

# What the eye never sees goes: the faces whose centres no eye reaches (none in the throttle's poses either), kept two
# faces wide round what it does. The eyes: the head upright, bent forward looking down (terrain_view.gd
# LOOK_DOWN_LEAN, turned with the head's yaw, never aft) and leaned looking back (LOOK_BACK_LEAN).
bends = [Vector((-0.2 * math.sin(math.radians(a)), -0.06, -0.2 * abs(math.cos(math.radians(a)))))
         for a in (-90, -60, -30, 0, 30, 60, 90)]
eyes = [eye_b + blender(o) for o in [Vector()] + bends + [Vector((0, 0.1, -0.1)) + b for b in [Vector()] + bends]]
polys = [tuple(p.vertices) for p in body.data.polygons]
seen = set()
for pts in [pose] + list(keys.values()):
    bvh = BVHTree.FromPolygons(pts, polys)
    for i, f in enumerate(polys):
        if i in seen:
            continue
        c = sum((pts[j] for j in f), Vector()) / len(f)
        for e in eyes:
            d = c - e
            if bvh.ray_cast(e, d, d.length - 0.003)[0] is None:
                seen.add(i)
                break
bm = bmesh.new()
bm.from_mesh(body.data)
bm.faces.ensure_lookup_table()
keep = {bm.faces[i] for i in seen}
for _ in range(2):
    keep |= {g for f in keep for v in f.verts for g in v.link_faces}
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context="FACES_ONLY")
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
bm.to_mesh(body.data)
bm.free()
print("PILOT seen", len(seen), "of", len(polys), "faces; kept triangles", tris(body))
body.vertex_groups.clear()
bpy.data.objects.remove(rig)
for o in list(scene.objects):
    if o.type == "EMPTY":
        bpy.data.objects.remove(o)
for m in body.data.materials:
    m.use_backface_culling = False

root = bpy.data.objects.new(NAME, None)
scene.collection.objects.link(root)
root.location = ROOT_AT
body.parent = root
card = bpy.data.objects.new("kneeboard", None)
scene.collection.objects.link(card)
card.parent = root
card.matrix_world = (Matrix.Translation(to_model @ card_at) @ (card_axes @ TO_GLTF).to_4x4()
                     @ Matrix.Scale(SCALE, 4))
print("PILOT kneeboard card at", tuple(round(x, 4) for x in godot(to_model @ card_at)), "normal",
      tuple(round(x, 3) for x in godot(card_axes.col[2])))
bpy.ops.object.select_all(action="DESELECT")
for o in (root, body, card):
    o.select_set(True)
# JPEG, not KTX2 (Basis Universal's blocks showed as blotches 0.2 m from the eye).
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, use_selection=True, export_apply=False,
                          export_morph=True, export_skins=False, export_image_format="JPEG", export_image_quality=90)


def strip_icc(path):
    """The JPEGs in the GLB at `path` without their ICC profile (APP2): Blender writes one that Godot's JPEG loader
    refuses (the glTF's images then fail to load)."""
    d = open(path, "rb").read()
    jlen = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + jlen])
    bin0 = 20 + jlen + 8
    views = [bytes(d[bin0 + v.get("byteOffset", 0):bin0 + v.get("byteOffset", 0) + v["byteLength"]])
             for v in j["bufferViews"]]
    for im in j.get("images", []):
        b, out, i = views[im["bufferView"]], bytearray(), 2
        if b[:2] != b"\xff\xd8":
            continue
        out += b[:2]
        while b[i + 1] != 0xDA:  # the segments up to the scan
            seg = b[i:i + 2 + int.from_bytes(b[i + 2:i + 4], "big")]
            if b[i + 1] != 0xE2:
                out += seg
            i += len(seg)
        views[im["bufferView"]] = bytes(out + b[i:])
    blob = bytearray()
    for v, data in zip(j["bufferViews"], views):
        blob += b"\0" * (-len(blob) % 4)
        v["byteOffset"], v["byteLength"] = len(blob), len(data)
        blob += data
    blob += b"\0" * (-len(blob) % 4)
    j["buffers"][0]["byteLength"] = len(blob)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob)


strip_icc(OUT)
print("PILOT", OUT, "triangles", tris(body), "bytes", os.path.getsize(OUT))
