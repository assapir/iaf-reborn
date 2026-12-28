# The pilot's body seen from the 3D cockpits (Modern IAF; modern-iaf/docs/cockpit.md §5.3): an MPFB 2 / MakeHuman body
# (CC0) of lean build in Elvaerwyn's coverall from the MakeHuman Suits03 pack (CC-BY) as the flight suit, with our
# own G-suit, harness, lap belt, kneeboard, boots and gloves over it (shared/extra/models/cockpit3d/SOURCES.md). No
# head: the view is from the eye. The body is rigged with MPFB's game-engine skeleton and posed per jet from JETS: the
# torso reclined as the seat, the eye on the cockpit's eye, the hands on the stick's and the throttle's grips, the feet
# on the pedals. The rig is cut away before export; two shape keys (`throttle_idle`, `throttle_full`) hold the left
# arm re-posed onto the throttle's grip at its travel's ends (cockpit3d.gd _pilot_throttle); a stick that turns (the
# F-15I's centre stick) adds four that hold the right arm on its grip turned full each way (cockpit3d.gd _pilot_stick).
# A cockpit with a shell (<model>.json "shell", the F-15I's, made by setup) is tested with that shell's file beside the
# output too.
# The output's name picks the jet and the body: <model>_pilot.glb (male) or <model>_pilot_female.glb; <model>.json
# beside it gives the eye and the model's scale (the F-35I's and the F-15I's half size, about the eye).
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
import numpy as np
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
# f35i.glb side_stick and throttle; f15i.glb side_stick, the centre stick, and throttle, both throttles' heads).
# `back`: the seat back's face, rows of (height about the eye, how far aft of it), where the seat stands nearer the
# eye than the torso is deep (`seated`).
# `stick_anim`, `stick_pivot`: a stick that turns in the game (the F-15I's centre stick, its record in <model>.json
# and its node's origin about the eye, m): the right arm follows it in shape keys (STICK_KEYS).
# `reach`, `lean`: to grips far ahead the shoulders are rolled forward (deg, the collarbones turned about the vertical;
# further where a grip's travel needs it, `stretch`) and the upper back bent forward (deg; the woman's, whose arms are
# shorter), the elbows out beside the trunk; the left hand keeps the turn it has at rest over the throttle's whole
# travel, so it stays put on the lever.
JETS = {
    # The F-16: the ACES II seat leans back 30°. The pedals: FlightGear's F-16 boots' soles (toes 1.07 m ahead of the
    # eye, 0.61 m under it). The throttle turns about its pivot (f16.glb's THROTTLE node), 40° either way (f16.json
    # THROTTLE: 40 - 80 t).
    "f16": {"recline": 30.0, "stick": Vector((0.307, -0.555, -0.305)), "throttle": Vector((-0.402, -0.53, -0.185)),
            "ankle": Vector((-0.14, -0.72, -0.95)), "knee_out": 0.07,
            "throttle_pivot": Vector((-0.491, 0.119, -3.239)), "throttle_travel_deg": 40.0},
    # The F-35I (docs/f35i.md §4.1 "Eye position" 6: the feet on the pedals 0.90 m ahead, 0.79 m under the eye; the
    # knees either side of the centre pedestal); the throttle slides (f35i.json throttle). `throttle_hand`: the
    # fingers' curl (deg) and how far down the palm faces (grip_frame), on a throttle that lies under the whole palm;
    # `stick_curl`: the right hand's curl on a thicker stick.
    "f35i": {"recline": 18.0, "stick": Vector((0.377, -0.446, -0.186)), "throttle": Vector((-0.366, -0.428, -0.274)),
             "throttle_hand": (14.0, -1.8), "stick_curl": 34.0, "ankle": Vector((-0.165, -0.76, -0.74)),
             "knee_out": 0.08},
    # The F-15I (docs/f15i.md §4.1): the ACES II seat as the shell made by setup from FlightGear's F-15 has it (its
    # pan 10° up at the front, its back 7° from the vertical: the seat leans back 10°); the right glove on the centre
    # stick's grip between the knees, the left over both throttles' heads (the palm between them); the feet on the
    # shell's pedals (their aft faces 0.96-1.13 m ahead of the eye, 0.69-0.94 m under it, 0.09-0.29 m out); the
    # throttles slide (f15i.json throttle), the stick turns 9° about its foot (f15i.json side_stick).
    "f15i": {"recline": 10.0, "stick": Vector((0.017, -0.60, -0.375)), "throttle": Vector((-0.33, -0.42, -0.215)),
             "ankle": Vector((-0.17, -1.0, -0.78)), "knee_out": 0.07,
             "back": [(-0.45, -0.015), (-0.35, 0.035)],
             "stick_anim": "side_stick", "stick_pivot": Vector((0.0, -1.0, -0.36))},
}
# The F-15C: the F-15I's seat and pedals; its throttles stand 14 cm further ahead and 5.5 cm lower, its stick 6 cm ahead
# with a taller grip (f15c.glb, tools/f15c/cockpit3d.py).
JETS["f15c"] = JETS["f15i"] | {"stick": Vector((0.02, -0.546, -0.431)), "throttle": Vector((-0.329, -0.475, -0.342)),
                               "stick_pivot": Vector((0.0, -1.0, -0.42)), "reach": 36.0 if FEMALE else 15.0,
                               "lean": 15.0 if FEMALE else 0.0}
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

def texel_m(o, size):
    """The suit's mean size of one texel on the body (m)."""
    uv = o.data.uv_layers.active.data
    area = uv_area = 0.0
    for p in o.data.polygons:
        area += p.area
        u = [uv[i].uv for i in p.loop_indices]
        uv_area += abs(sum(u[i].x * u[i - 1].y - u[i - 1].x * u[i].y for i in range(len(u)))) / 2.0
    return math.sqrt(area / (uv_area * size[0] * size[1]))


# The collar closed: the head and neck are gone, and looking back and down the eye saw into the torso through it. Only
# the widest rim (the neck's; the collar's and the zip's own slits stay), its cap sunk 6 cm so it lies inside the suit
# and never on it. Its cloth is a blank part of the coverall's sheet, flat and at the suit's own scale.
CAP_UV = Vector((0.83, 0.57))
uv_m = texel_m(cloth, (1, 1))
bm = bmesh.new()
bm.from_mesh(cloth.data)
rim = [e for e in bm.edges if e.is_boundary and all(v.co.z > sh_z and abs(v.co.x) < 0.15 for v in e.verts)]
caps = bmesh.ops.holes_fill(bm, edges=rim, sides=0)["faces"]
neck = max(caps, key=lambda f: max(v.co.x for v in f.verts) - min(v.co.x for v in f.verts))  # the widest
bmesh.ops.delete(bm, geom=[f for f in caps if f is not neck], context="FACES_ONLY")
print("PILOT collar closed, rim of", len(neck.verts))
cap = bmesh.ops.poke(bm, faces=[neck])
uv = bm.loops.layers.uv.active
mid_cap = cap["verts"][0].co.copy()
for f in cap["faces"]:
    for c in f.loops:
        c[uv].uv = CAP_UV + (c.vert.co - mid_cap).xy / uv_m
cap["verts"][0].co.z -= 0.06
bm.to_mesh(cloth.data)
bm.free()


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
# The kneeboard's place down the right thigh (0 the hip, 1 the knee): its plate's centre 8 cm above the knee joint, its
# lower half over the knee (the user, 2026-12-04: "The board isn't on the knee").
KNEEBOARD_T = 1.0 - 0.08 / (knee["r"] - hip["r"]).length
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
    near = [f.center.copy() for f in cloth.data.polygons if (f.center - p).length < r and f.normal.y < -0.4]
    return min(near, key=lambda c: c.y) if near else p


# The buckles: the Koch fittings at the chest and the lap belt's buckle.
for s in "lr":
    parts.append(box("fitting", (0.045, 0.02, 0.05), front_of(chest_fit[s]) + Vector((0, -0.02, 0)),
                     mats["pilot_metal"], "spine_03"))
parts.append(box("buckle", (0.07, 0.02, 0.05), front_of(Vector((0, -0.15, hz - 0.012)), 0.1)
                 + Vector((0, -0.02, 0)), mats["pilot_metal"], "pelvis"))
# The kneeboard's plate under the notebook's card, strapped on the right thigh, carried by it: its top face's centre and
# axes become the node `kneeboard` (the plate's top face).
kc = hip["r"].lerp(knee["r"], KNEEBOARD_T)
top = front_of(Vector((kc.x, kc.y - 0.1, kc.z)), 0.15)
board = box("board", (0.145, 0.01, 0.205), Vector((kc.x, top.y - 0.014, kc.z)), mats["pilot_board"], "thigh_r")
parts.append(board)

# The suit's own sheet made sage green (its seams and pocket outlines kept as the luminance), at most 2048², with our
# own cloth over it (the user, 2026-12-04: "It is rendering but like a smooth without any fabric"; the coverall's own
# normal map is flat but for its badges): creases (ridged noise, long and thin, 3 to 8 cm apart) darkening the
# sheet and bent into its normal map, and a faint heather on the sheet. The material is matte and opaque (no coat, no
# alpha blend).
def noise(shape, size, rng):
    """Smooth noise over `shape` (h, w), its features about `size` (sy, sx) texels: white noise through a Gaussian low
    pass (no grid's lines), in 0..1."""
    h, w = shape
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.rfftfreq(w)[None, :]
    lp = np.exp(-0.5 * ((fy * size[0]) ** 2 + (fx * size[1]) ** 2) * 4.0)
    n = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((h, w))) * lp, s=(h, w))
    return 0.5 + 0.5 * np.clip(n / (3.0 * n.std()), -1.0, 1.0)


for m in cloth.data.materials[:1]:
    m.name = "pilot_suit"
    nodes = m.node_tree.nodes
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    for name, val in (("Alpha", 1.0), ("Roughness", 0.95), ("Coat Weight", 0.0), ("Specular IOR Level", 0.3)):
        for link in list(bsdf.inputs[name].links):
            m.node_tree.links.remove(link)
        bsdf.inputs[name].default_value = val
    m.surface_render_method = "DITHERED"
    imgs = {("normal" if "normal" in n.image.name.lower() else "colour"): n.image
            for n in nodes if n.type == "TEX_IMAGE" and n.image is not None}
    for img in imgs.values():
        if max(img.size) > 2048:
            img.scale(min(img.size[0], 2048), min(img.size[1], 2048))
    img = imgs["colour"]
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    lum = px[..., :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    # The seams and pocket outlines kept, the coverall's printed patches and badges flattened away (a plain suit).
    base = np.clip(lum / lum.mean(), 0.75, 1.08)
    rng = np.random.default_rng(1998)
    t = texel_m(cloth, (w, h))

    def folds(across, along, rot):
        """Ridged noise: thin crease lines `across` m apart, each about `along` m long, running along x or y (`rot`)."""
        size = (along / t, across / t)
        n = noise((h, w), size if rot else size[::-1], rng)
        return (1.0 - np.abs(2.0 * n - 1.0)) ** 5

    # Creases both ways (the sheet's pieces lie at all angles on the body), long and thin, and a smaller set.
    crease = np.clip(0.6 * folds(0.08, 0.3, 0) + 0.6 * folds(0.08, 0.3, 1) + 0.2 * folds(0.03, 0.08, 0), 0.0, 1.0)
    heather = noise((h, w), (1.5, 1.5), rng) - 0.5
    shade = base * (1.0 - 0.22 * crease) * (1.0 + 0.04 * heather)
    shade *= base.mean() / shade.mean()  # the sheet's sage as bright as before
    px[..., :3] = shade[..., None] * np.array(SAGE_SHEET, dtype=np.float32)
    px[..., 3] = 1.0
    img.pixels.foreach_set(px.ravel())
    # The creases as a height (a fold rises about 3 mm round its line) bent into the normal map, over the coverall's.
    height = crease * 0.003 / t  # in texels
    gy, gx = np.gradient(height)
    nimg = imgs["normal"]
    nw, nh = nimg.size
    npx = np.empty(nw * nh * 4, dtype=np.float32)
    nimg.pixels.foreach_get(npx)
    npx = npx.reshape(nh, nw, 4)
    if (nw, nh) != (w, h):
        gx = gx[np.linspace(0, h - 1, nh).astype(int)][:, np.linspace(0, w - 1, nw).astype(int)]
        gy = gy[np.linspace(0, h - 1, nh).astype(int)][:, np.linspace(0, w - 1, nw).astype(int)]
    n = npx[..., :3] * 2.0 - 1.0
    n[..., 0] -= gx  # Blender's pixel rows run bottom up, as the tangent's +Y (OpenGL normal maps)
    n[..., 1] -= gy
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    npx[..., :3] = n * 0.5 + 0.5
    npx[..., 3] = 1.0
    nimg.pixels.foreach_set(npx.ravel())
    print("PILOT suit cloth: texel", round(t * 1000, 2), "mm, sheet", w, "x", h)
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
    inward = Vector((1.0 if s == "l" else -1.0, 0.0, JET.get("throttle_hand", (45.0, -0.6))[1] if throttle else -0.15))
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


def swing(name, deg, axis):
    """The bone `name` turned `deg` about the world's `axis` at its head."""
    b = pb[name]
    at = Matrix.Translation(rig.matrix_world @ b.head)
    turn = at @ Matrix.Rotation(math.radians(deg), 4, axis) @ at.inverted()
    b.matrix = rig.matrix_world.inverted() @ turn @ rig.matrix_world @ b.matrix
    bpy.context.view_layer.update()


if "lean" in JET:
    swing("spine_03", -JET["lean"], "X")
hand, aim = {}, {}  # aim: where each palm was last sent
for s, throttle in (("r", False), ("l", True)):
    if "reach" in JET:
        swing("clavicle_" + s, JET["reach"] * (1.0 if s == "r" else -1.0), "Z")
    curl(s, JET.get("throttle_hand", (45.0, -0.6))[0] if throttle else JET.get("stick_curl", 62.0), 25.0)
    rest = palm(s)[1]
    turn = empty("turn_" + s, Vector())
    turn.rotation_mode = "QUATERNION"
    q = (grip_frame(s, throttle) @ rest.inverted()).to_quaternion()
    turn.rotation_quaternion = q @ (rig.matrix_world @ pb["hand_" + s].matrix).to_quaternion()
    c = pb["hand_" + s].constraints.new("COPY_ROTATION")
    c.target = turn
    sh = rig.matrix_world @ pb["upperarm_" + s].head
    out = -1.0 if s == "l" else 1.0
    elbow = sh + Vector((out * (0.10 if "reach" in JET else -0.12), -0.05, -0.30))
    wrist = empty("wrist_" + s, sh)
    hand[s] = (wrist, turn, ik("lowerarm_" + s, wrist, empty("elbow_pole_" + s, elbow)), elbow)
    if s == "r" and "stick_anim" in JET and "reach" not in JET:
        # The centre stick lies further ahead than the arm alone reaches (the woman's by 10 cm): the shoulder comes
        # forward too, as a seated pilot's does reaching it.
        hand[s][2].chain_count = 3


def place_hand(s, palm_at):
    """The wrist's target moved until the palm's centre sits at `palm_at` (Blender, world)."""
    wrist, turn, cons, elbow = hand[s]
    aim[s] = palm_at
    wrist.location = palm_at
    bpy.context.view_layer.update()
    solve_pole(cons, "lowerarm_" + s, elbow)
    for _ in range(10):
        wrist.location += palm_at - palm(s)[0]
        bpy.context.view_layer.update()
    return palm(s)[0]


def stretch(s, place):
    """The palm where `place()` puts it; when the arm is too short for it, the shoulder rolls on forward (JET "reach")
    until it gets there. The palm, and the way back to the shoulder's place at rest."""
    side = 1.0 if s == "r" else -1.0
    deg, got = 0.0, place()
    while "reach" in JET and deg < 40.0 and (got - aim[s]).length > 0.004:
        swing("clavicle_" + s, 4.0 * side, "Z")
        deg += 4.0
        got = place()
    if deg:
        print("PILOT", s, "shoulder rolls on", deg, "deg, the palm off by", round((got - aim[s]).length, 3))
    return got, lambda: swing("clavicle_" + s, -deg * side, "Z")


BONE_OF = {g.index: g.name for g in body.vertex_groups if g.name in rig.data.bones}


def posed(vs=None):
    """The body's vertices `vs` (all when None) as posed now (Blender, world): each skinned by its bones' weights
    (linear blend); a list for all, else a dict by index."""
    bpy.context.view_layer.update()
    m = {b.name: rig.matrix_world @ b.matrix @ b.bone.matrix_local.inverted() for b in pb}
    verts = body.data.vertices
    out = {}
    for i in range(len(verts)) if vs is None else vs:
        v = verts[i]
        acc, tw = Vector(), 0.0
        for g in v.groups:
            name = BONE_OF.get(g.group)
            if name is not None and g.weight > 0.0:
                acc += (m[name] @ v.co) * g.weight
                tw += g.weight
        assert tw > 0.0, f"vertex {v.index} on no bone"
        out[i] = acc / tw
    return list(out.values()) if vs is None else out


def ease(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


# The torso is pressed flat over this depth ahead of the seat's face; a shoulder's joint is this far ahead of the face;
# the collar's points are pressed down to this height about the eye, over this depth (m).
PRESS, JOINT, COLLAR = 0.09, 0.035, (-0.14, 0.02)


def pressed(v, start, depth):
    """`v` past `start` squeezed into `depth` past it, its order kept."""
    return v if v <= start else start + depth * (1.0 - math.exp((start - v) / depth))


def seated(pts):
    """`pts` (all the body's, as posed now) clear of the seat's back (JET "back"), which cut the shoulders off along its
    frame's own edges: each shoulder comes forward until its joint is JOINT ahead of the seat's face, the upper arm
    turning about the elbow, the forearm and the hand as they are; then what is still behind is pressed flat ahead of
    the face, in order (the straps stay over the suit). Under the ribs the back sinks into the cushion as before,
    unseen."""
    rows = JET.get("back")
    if rows is None:
        return pts

    def face(up):
        return float(np.interp(up, [h for h, _ in rows], [a for _, a in rows]))

    out = [godot(p - eye_b) for p in pts]
    free = [0.0] * len(out)  # how far down an upper arm: past the seat's side, not pressed
    for s in "lr":
        sh = godot(rig.matrix_world @ pb["upperarm_" + s].head - eye_b)
        el = godot(rig.matrix_world @ pb["upperarm_" + s].tail - eye_b)
        by = Vector((0.0, 0.0, min(face(sh.y) - JOINT - sh.z, 0.0)))
        arm, new = sh - el, sh + by - el
        turn = arm.rotation_difference(new).to_matrix()
        print(f"PILOT {s} shoulder {round(-by.z, 3)} m forward of", tuple(round(c, 3) for c in sh))
        for i, v in enumerate(body.data.vertices):
            w = {BONE_OF.get(g.group): g.weight for g in v.groups}
            wa, wc = w.get("upperarm_" + s, 0.0), w.get("clavicle_" + s, 0.0)
            if wa + wc > 0.0:
                p = out[i] - el
                t = p.dot(arm) / arm.length_squared  # 0 the elbow, 1 the shoulder
                moved = turn @ p + new.normalized() * (new.length - arm.length) * t
                out[i] = out[i] + (moved - p) * wa + by * wc
                free[i] = wa * (1.0 - ease(0.3, 0.8, t))
    for g, f in zip(out, free):
        k = (1.0 - ease(0.25, 0.32, abs(g.x))) * ease(-0.55, -0.40, g.y) * (1.0 - f)
        g.z += (pressed(g.z, face(g.y) - PRESS, PRESS) - g.z) * k
        g.y = pressed(g.y, *COLLAR)
    return [eye_b + blender(g) for g in out]


# --- Clear of the cockpit (the user, 2026-12-04: "the body are passing through the central console"): the cockpit's
# meshes (<model>.glb beside the output), in real metres about the eye, as one tree; each leg's knee and ankle and each
# arm's elbow are moved, within a few centimetres of JETS, to where none of the limb's faces cuts it. The hands may
# touch: they close round the grips.
def shapes_only(path):
    """A copy of the GLB at `path` with its materials and images left out (only the shapes are needed; Blender's glTF
    importer refuses the cockpits' KHR_texture_basisu)."""
    d = open(path, "rb").read()
    jlen = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + jlen])
    for k in ("materials", "textures", "images", "samplers", "extensionsRequired", "extensionsUsed"):
        j.pop(k, None)
    for m in j.get("meshes", []):
        for pr in m["primitives"]:
            pr.pop("material", None)
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    rest = d[20 + jlen:]
    out = OUT + ".shapes.glb"
    with open(out, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + len(rest)))
        f.write(struct.pack("<II", len(js), 0x4E4F534A) + js + rest)
    return out


def imported(path):
    """The objects of the GLB at `path`, its shapes only."""
    before = set(bpy.data.objects)
    shapes = shapes_only(path)
    bpy.ops.import_scene.gltf(filepath=shapes)
    os.remove(shapes)
    return [o for o in bpy.data.objects if o not in before]


def cockpit_tree():
    """The cockpit model's meshes and its shell's (<model>.json "shell" beside the output, the F-15I's tub, seat,
    walls and pedals: setup's, in the jet's frame at its real size, the eye where the model's is)."""
    bm = bmesh.new()
    names = []
    new = imported(os.path.join(os.path.dirname(OUT), MODEL + ".glb"))
    add_meshes(bm, names, new)
    for v in bm.verts:  # the model's frame (scaled about the eye) to real metres
        v.co = eye_b + (v.co - eye_b) / SCALE
    shell = os.path.join(os.path.dirname(OUT), META.get("shell", ""))
    if "shell" in META:
        assert os.path.exists(shell), f"the shell {shell} beside the output"
        add_meshes(bm, names, imported(shell))
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree, names


def add_meshes(bm, names, new):
    """The meshes of `new` into `bm` in the world's frame, each face's object's name onto `names`; `new` removed."""
    dg = bpy.context.evaluated_depsgraph_get()
    for o in new:
        if o.type == "MESH":
            t = bmesh.new()
            t.from_object(o, dg)
            t.transform(o.matrix_world)
            me = bpy.data.meshes.new("cockpit_part")
            t.to_mesh(me)
            t.free()
            n0 = len(bm.faces)
            bm.from_mesh(me)
            names += [o.name] * (len(bm.faces) - n0)
            bpy.data.meshes.remove(me)
    for o in new:
        bpy.data.objects.remove(o)


COCKPIT, COCKPIT_PART = cockpit_tree()
POLYS = [tuple(p.vertices) for p in body.data.polygons]
GLOVE = body.data.materials.find("pilot_glove")
MAIN_BONE = []  # each vertex's bone of the most weight
for v in body.data.vertices:
    g = max((g for g in v.groups if g.group in BONE_OF), key=lambda g: g.weight)
    MAIN_BONE.append(BONE_OF[g.group])


def faces_on(bones_):
    """The faces all of whose vertices hang mainly on one of `bones_` (name prefixes), the hands' left out: the gloves
    and the sleeves' cuffs over them (every vertex on a hand's bones) hold the grips and may touch."""
    hand = tuple(HAND)
    return [i for i, f in enumerate(POLYS) if body.data.polygons[i].material_index != GLOVE
            and all(MAIN_BONE[j].startswith(bones_) for j in f) and not all(MAIN_BONE[j].startswith(hand) for j in f)]


# The throttle's lever: the game turns or slides it with the grip, so the arm at the throttle's ends (the shape keys) is
# tested without it (the model holds it at rest).
# (FlightGear's prop; the F-15I's two levers have their own).
LEVER_PROPS = ("controls/engines/engine/throttle-movement", "f15i/throttle/l", "f15i/throttle/r")
LEVER = {k for k, v in META["animations"].items() if any(a.get("prop") in LEVER_PROPS for a in v)}


def clashes(faces, pts=None, skip=(), where=None):
    """The cockpit's parts but `skip` that `faces` cut, as posed now (or at `pts`): {part: pairs}; with `where` (a
    dict), the cut faces' centres too (about the eye, Godot's axes, to 5 cm) by count."""
    vs = sorted({j for i in faces for j in POLYS[i]})
    at = posed(vs) if pts is None else {j: pts[j] for j in vs}
    ix = {j: k for k, j in enumerate(vs)}
    tree = BVHTree.FromPolygons([at[j] for j in vs], [[ix[j] for j in POLYS[i]] for i in faces])
    out = {}
    for f, c in tree.overlap(COCKPIT):
        if COCKPIT_PART[c] not in skip:
            out[COCKPIT_PART[c]] = out.get(COCKPIT_PART[c], 0) + 1
            if where is not None:
                m = sum((at[j] for j in POLYS[faces[f]]), Vector()) / len(POLYS[faces[f]])
                k = tuple(round(x * 20) / 20 for x in godot(m) - EYE)
                where[k] = where.get(k, 0) + 1
    return out


REST = [v.co.copy() for v in body.data.vertices]
# The feet: the boots press on the pedals and the suit's cuffs fold over them, so their faces within 12 cm of an ankle
# joint (at rest) may touch the pedals.
FEET = {i for i, f in enumerate(POLYS) if any(min((REST[j] - ankle[s]).length for s in "lr") < 0.12 for j in f)}


RIGID = {body.data.materials.find(m) for m in ("pilot_board", "pilot_strap")}
RIGID_V = {j for p in body.data.polygons if p.material_index in RIGID for j in p.vertices}


def leg_weights(s):
    out = []
    for i, v in enumerate(body.data.vertices):
        w = {BONE_OF.get(g.group): g.weight for g in v.groups}
        wt, wc = w.get("thigh_" + s, 0.0), w.get("calf_" + s, 0.0)
        if wt + wc > 0.0 and i not in RIGID_V:
            out.append((i, wt, wc))
    return out


LEG_WEIGHTS = {s: leg_weights(s) for s in "lr"}


def slim(s, k):
    """Leg `s` narrowed across to `k` of its width about the bones' line (rest: x across) from the knee down, eased in
    over the thigh's lower two thirds: the coverall and G-suit as tight there as a flight suit's, where the knee well
    beside the centre pedestal is narrower than MakeHuman's loose coverall. The kneeboard stays as it is."""
    verts = body.data.vertices
    for i, wt, wc in LEG_WEIGHTS[s]:
        p = REST[i]
        on_thigh = wt >= wc
        a, b = (hip[s], knee[s]) if on_thigh else (knee[s], ankle[s])
        t = min(max((p - a).dot(b - a) / (b - a).length_squared, 0.0), 1.0)
        c = a.lerp(b, t)
        ease = min(max((t - 0.35) / 0.4, 0.0), 1.0) if on_thigh else 1.0
        f = 1.0 - (1.0 - k) * min(wt + wc, 1.0) * ease
        verts[i].co = Vector((c.x + (p.x - c.x) * f, p.y, p.z))


# Each elbow's pole moves (m, about JETS' place): out, up, back.
ARM_MOVES = {k: (0.0, 0.04, -0.04, 0.08, -0.08, 0.12, -0.12, 0.16) for k in ("elbow_out", "elbow_up", "elbow_back")}
# The elbows of a `reach` pose stay out and down beside the trunk: free to turn in, they fold over the lap to clear the
# console.
OUTBOARD = {k: (0.0, 0.04, -0.04) for k in ("elbow_out", "elbow_up")} if "reach" in JET else {}
# The left hand may also turn on the throttle's grip (deg).
LEFT_ARM_MOVES = dict(ARM_MOVES, wrist_pitch=(0.0, 8.0, -8.0, 16.0, -16.0), wrist_yaw=(0.0, 8.0, -8.0, 16.0, -16.0))
# Each leg's moves from JETS (m; `girth` a factor), the first of each its rest; the least change that cuts nothing wins.
# The feet stay on the pedals: at most 6 cm across, and up to 8 cm back with the pedals adjusted toward a shorter
# pilot (the jets' pedal adjust).
LEG_MOVES = {"girth": (1.0, 0.9, 0.85, 0.8, 0.75), "foot_out": (0.0, 0.02, 0.04, 0.06, -0.02, -0.04, -0.06),
             "foot_back": (0.0, 0.02, 0.04, 0.06, 0.08),
             "knee_out": (0.0, 0.04, -0.04, 0.08, -0.08, 0.12, -0.12, 0.16)}


def descend(name, moves, place, cuts, starts=()):
    """The moves (one value of each of `moves`) at which the limb cuts least, the least change among equals: from the
    best of the rest and `starts`, one move at a time, the others held, until no move helps (`place(t)` poses the limb,
    `cuts()` counts)."""
    change = lambda t: sum(abs(v - moves[k][0]) for k, v in t.items())
    best = None
    for u in [{k: v[0] for k, v in moves.items()}] + list(starts):
        place(u)
        score = (cuts(), change(u))
        if best is None:
            print("PILOT", name, "at rest cuts", score[0])
        if best is None or score < best:
            best, t = score, u
    for _ in range(4):
        before = best
        for k, vals in moves.items():
            for v in vals:
                if v == t[k]:
                    continue
                u = dict(t, **{k: v})
                place(u)
                score = (cuts(), change(u))
                if score < best:
                    best, t = score, u
        if best == before:
            break
    place(t)
    print("PILOT", name, {k: round(v, 3) for k, v in t.items()}, "cuts", best[0])
    return t


girth, legs = {}, {}
for s in "lr":
    goal, pole = scene.objects["ankle_" + s], scene.objects["knee_pole_" + s]
    g0, p0 = goal.location.copy(), pole.location.copy()
    leg = [i for i in faces_on(("thigh_" + s, "calf_" + s, "pelvis")) if i not in FEET]  # the seat under the hips

    def place_leg(t, s=s, goal=goal, pole=pole, g0=g0, p0=p0):
        slim(s, t["girth"])
        out = -1.0 if s == "l" else 1.0
        # The foot across its pedal and back with it; the knee out (+) or in.
        goal.location = g0 + blender(Vector((t["foot_out"] * out, 0.0, t["foot_back"])))
        pole.location = p0 + Vector(((t["foot_out"] + t["knee_out"]) * out, 0.0, 0.0))
        bpy.context.view_layer.update()

    # Started also from the other leg's answer and from the pedals adjusted back, the knees out.
    starts = list(legs.values()) + [dict({k: v[0] for k, v in LEG_MOVES.items()}, foot_back=b, knee_out=o)
                                    for b in (0.04, 0.08) for o in (0.0, 0.08)]
    legs[s] = descend(s + " leg", LEG_MOVES, place_leg, lambda leg=leg: sum(clashes(leg).values()), starts)
    where = {}
    clashes(leg, where=where)
    print("PILOT", s, "leg's cuts at", sorted(where.items(), key=lambda x: -x[1])[:6])
    girth[s] = legs[s]["girth"]
k = min(girth.values())  # both legs the same
for s in "lr":
    slim(s, k)
print("PILOT legs' girth from the knee down", k)

turn_l = hand["l"][1]
q_rest = turn_l.rotation_quaternion.copy()
e0_l = hand["l"][3]
KEYS = ("throttle_idle", "throttle_full")
# The left arm's moves at each of the throttle's places (None its rest, then its travel's ends), set by the search below:
# the elbow's pole (m) and the hand turned on the grip (deg, about the body's across and up axes).
ARM_AT = {}


def throttle(name):
    """The left glove on the throttle's grip at rest (None) or at its travel's end `name`, the arm as ARM_AT has it."""
    t = ARM_AT.get(name, {})
    hand["l"] = hand["l"][:3] + (e0_l + blender(Vector((-t.get("elbow_out", 0.0), t.get("elbow_up", 0.0),
                                                        t.get("elbow_back", 0.0)))),)
    scene.objects["elbow_pole_l"].location = hand["l"][3]
    q = (Matrix.Rotation(math.radians(t.get("wrist_pitch", 0.0)), 3, "X")
         @ Matrix.Rotation(math.radians(t.get("wrist_yaw", 0.0)), 3, "Z")).to_quaternion() @ q_rest
    turn_l.rotation_quaternion = q
    if name is None:
        return place_hand("l", target(JET["throttle"]))
    end = name == "throttle_full"
    if "throttle_pivot" in JET:
        piv = blender(JET["throttle_pivot"])
        deg = -JET["throttle_travel_deg"] if end else JET["throttle_travel_deg"]
        r = Matrix.Rotation(math.radians(deg), 3, "X")  # Godot's Basis(X, deg) is Blender's turn about X too
        turn_l.rotation_quaternion = r.to_quaternion() @ q
        return place_hand("l", piv + r @ (target(JET["throttle"]) - piv))
    # Idle to full: the F-15I's OFF row, aft of idle, is past the keys (the game weights them beyond 1).
    slide = [row for row in META["animations"]["throttle"][0]["table"] if row[0] >= 0.0]
    z = slide[-1][1] if end else slide[0][1]
    return place_hand("l", target(JET["throttle"]) + blender(Vector((0.0, 0.0, -z / SCALE))))


e0_r = hand["r"][3]
arm_r = faces_on(("upperarm_r", "lowerarm_r"))


def place_arm_r(t):
    hand["r"] = hand["r"][:3] + (e0_r + blender(Vector((t["elbow_out"], t["elbow_up"], t["elbow_back"]))),)
    scene.objects["elbow_pole_r"].location = hand["r"][3]
    place_hand("r", target(JET["stick"]))


descend("r arm", ARM_MOVES | OUTBOARD, place_arm_r, lambda: sum(clashes(arm_r).values()))
# The left arm at each of the throttle's places on its own (the shape keys hold each), the throttle's lever left out at
# its ends (the game moves it with the grip).
arm_l = faces_on(("upperarm_l", "lowerarm_l"))
for name in (None,) + KEYS:
    def place_arm_l(t, name=name):
        ARM_AT[name] = t
        throttle(name)

    moves = LEFT_ARM_MOVES | OUTBOARD
    if name and "reach" in JET:
        moves = moves | {k: (ARM_AT[None][k],) for k in ("wrist_pitch", "wrist_yaw")}
    descend(f"l arm at {name or 'rest'}", moves, place_arm_l,
            lambda name=name: sum(clashes(arm_l, skip=LEVER if name else ()).values()))
got_r = place_hand("r", target(JET["stick"]))
got_l = throttle(None)
print("PILOT right palm", godot(got_r) - EYE, "on the stick", JET["stick"])
print("PILOT left palm", godot(got_l) - EYE, "on the throttle", JET["throttle"])

keys = {}
for name in KEYS:
    back = stretch("l", lambda: throttle(name))[1]
    keys[name] = seated(posed())
    back()
got_l = throttle(None)
# A stick that turns (JET "stick_anim": the F-15I's centre stick): the right glove on its grip at each record's full
# turn either way, a shape key each (stick_<record>_pos / _neg; cockpit3d.gd _pilot_stick), the hand turned with the
# grip, the elbow as at rest. The game turns the record's node by the record's angle about its origin + centre (m in
# the model's frame) and axis (IafCockpit3d).
STICK = set()
if "stick_anim" in JET:
    STICK = {JET["stick_anim"]}
    turn_r = hand["r"][1]
    q_r = turn_r.rotation_quaternion.copy()
    for i, rec in enumerate(META["animations"][JET["stick_anim"]]):
        piv = target(JET["stick_pivot"] + Vector(rec.get("centre", (0.0, 0.0, 0.0))) / SCALE)
        for sign in ("pos", "neg"):
            deg = float(rec["factor"]) * (1.0 if sign == "pos" else -1.0) + float(rec.get("offset", 0.0))
            r = Matrix.Rotation(math.radians(deg), 3, blender(Vector(rec["axis"])))
            turn_r.rotation_quaternion = r.to_quaternion() @ q_r
            got, back = stretch("r", lambda: place_hand("r", piv + r @ (target(JET["stick"]) - piv)))
            print(f"PILOT right palm at stick_{i}_{sign}", godot(got) - EYE)
            keys[f"stick_{i}_{sign}"] = seated(posed())
            back()
    turn_r.rotation_quaternion = q_r
    got_r = place_hand("r", target(JET["stick"]))
pose = seated(posed())
ALL = [i for i in faces_on(("",)) if i not in FEET]
half = {name + " half-way": [a.lerp(b, 0.5) for a, b in zip(pose, keys[name])] for name in keys}
for name, pts in [("rest", pose)] + list(keys.items()) + list(half.items()):
    where = {}
    # The lever the key's hand holds is left out away from its rest (the game moves it with the grip).
    skip = () if name == "rest" else STICK if name.startswith("stick") else LEVER
    print("PILOT clear of the cockpit,", name, ":", clashes(ALL, pts, skip, where)
          or "nothing cut", sorted(where.items(), key=lambda x: -x[1])[:6])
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
    k.value = 0.0  # at rest (the game sets them, cockpit3d.gd _pilot_throttle)
    for i, p in enumerate(pts):
        k.data[i].co = to_model @ p - ROOT_AT

print("PILOT body triangles", tris(body))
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
