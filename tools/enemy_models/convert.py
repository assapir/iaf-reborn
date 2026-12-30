# The enemy models (shared/extra/models/<id>/<id>.glb, docs/ai.md §15.4 and §16): each Sketchfab download (CC BY 4.0,
# assets/source/enemy_models/<zip>, the user's own download of 22 Nov 2026) cut to what the game draws, scaled to the
# real vehicle, turned nose along -Z (glTF) on the ground at its middle, joined into one mesh per material, decimated
# and its textures shrunk for the Iris Xe; its license.txt copied beside it. Run once by hand, then committed (setup
# never fetches them: they sit behind a Sketchfab login):
#
#   blender -b --factory-startup -P tools/enemy_models/convert.py -- assets/source/enemy_models shared/extra/models
#
# The campaign's missiles and launchers the same way, from their own folder:
#
#   blender -b --factory-startup -P tools/enemy_models/convert.py -- assets/source/campaign_models shared/extra/models
import math
import os
import shutil
import struct
import sys
import tempfile
import zipfile

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "plane"))
from glb_ktx2 import read_glb, write_glb  # noqa: E402

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wheels  # noqa: E402

# id: (zip, the real size (axis, metres), decimate ratio, the turn (degrees about up) that puts the nose on +Y
# (Blender), the largest texture side, a mesh to cut when its middle lies farther than this from the middle across).
MODELS = {
    # MAZ-543 width 3.05 m (ru.wikipedia), the 5P85S / D's chassis.
    "s300_5p85": ("s-300_5p85_launcher_with_9m83_missiles.zip", ("x", 3.05), 0.15, 0.0, 1024, 1.9),
    # The 30N6E's antenna on the 40V6M tower at 25 m, the site's MAST (crates/iaf-ai/src/site.rs; inferred from the
    # 40V6M's "24 metre", ausairpower), taken as the model's whole height.
    "radar_30n6e": ("30n6e_flap_lid_b_phased_array_radar.zip", ("z", 25.0), 1.0, 0.0, 1024, None),
    # Tor-M1 length 7.5 m (Wikipedia).
    "tor_m1": ("tor-m1_sam_with_9m331_missiles_animated.zip", ("y", 7.5), 0.25, 0.0, 1024, 2.0),
    # ZSU-23-4 length 6.535 m (Wikipedia).
    "zsu23_4": ("lowpoly_zsu-23-4.zip", ("y", 6.535), 0.35, 0.0, 512, None),
    # Shahed-136 length 3.5 m (Wikipedia, docs/ai.md §16).
    "shahed136": ("shahed_136.zip", ("y", 3.5), 0.3, 180.0, 512, None),
    # T-72 height 2.23 m (Wikipedia); the source stands yawed 30 degrees, its turret traversed and its gun raised.
    "t72": ("low_poly_t-72_tank_-_game_ready.zip", ("z", 2.23), 1.0, 30.0, 512, None),
    # Ural-4320 length 7.366 m (Wikipedia).
    "ural4320": ("ural_4320.zip", ("y", 7.366), 1.0, 180.0, 1024, None),
    # The planned campaign's missiles and launchers, the user's own download of
    # 6 Dec 2026 (assets/source/campaign_models/). Tamir length 3 m (Wikipedia "Iron Dome", after Jane's).
    "tamir": ("tamir__irondome_missile.zip", ("y", 3.0), 1.0, 0.0, 512, None),
    # Emad length 15.86-16.6 m (CSIS Missile Threat), the shorter taken.
    "emad": ("emad.zip", ("y", 15.86), 1.0, 0.0, 512, None),
    # Ghadr-1 length 15.5-16.58 m (Wikipedia "Ghadr-110"); 15.86 m taken, as the Emad (inferred).
    "ghadr1": ("ghadr-1.zip", ("y", 15.86), 1.0, 0.0, 512, None),
    # Shahab-3 length 16.58 m (CSIS Missile Threat).
    "shahab3": ("shahab-3.zip", ("y", 16.58), 1.0, 0.0, 512, None),
    # Paveh: its length is open; the Soumar's 7.24 m (CSIS Missile Threat) taken (inferred).
    "paveh": ("paveh.zip", ("y", 7.24), 1.0, 180.0, 512, None),
    # The launchers' sizes are not published (CSIS Missile Threat, Army Recognition, Rafael and Wikipedia give none,
    # checked 6 Dec 2026): each is scaled from its canisters (inferred), sized to hold the missile.
    # Iron Dome: the 20-cell box 3.3 m long for the 3 m Tamir; 6.6 m overall.
    "irondome_launcher": ("iron_dome_missile_defense_system.zip", ("y", 6.6), 1.0, 180.0, 1024, None),
    # Arrow: the canisters 7 m tall for the 6.8-7 m Arrow 2 (Wikipedia "Arrow (missile family)"); 12.1 m overall.
    "arrow_launcher": ("israels_arrow-3_missile_defense_system.zip", ("y", 12.1), 1.0, 180.0, 1024, None),
    # David's Sling's launcher is our own (tools/enemy_models/missiles.py).
}
# The campaign's models: the turn about x (degrees) that lays a model standing on its tail nose-first along +Y.
PITCH = {"tamir": -90.0}
# Flying models: the origin at the middle of the body, not on the ground.
AIR = ("tamir", "emad", "ghadr1", "shahab3", "paveh")
# The most triangles a model keeps (the whole model collapsed to it after the join): missiles are seen for a second,
# launchers from the air. The Arrow's lower, so that with its added row (ROWS) it stays within 12,000.
TRIS = {"shahab3": 6000, "emad": 3000, "ghadr1": 3000, "paveh": 3000, "irondome_launcher": 12000,
        "arrow_launcher": 9000}
BIG = 1500
# Parts cut by name: the S-300's spare 9M83 hidden inside the chassis at the origin, the T-72's helper sphere.
DROP = {"s300_5p85": ("Object_4",), "t72": ("Icosphere",)}
# Big parts kept whole: the S-300's frame behind the cab (thin bars).
WHOLE = {"s300_5p85": ("Object_26",)}
# Moving parts kept as their own nodes (docs/ai.md §15.4; air_defence.gd turns them): our node name, the source's node
# (its meshes are those under it, each in the innermost listed node) and the node it hangs on (None: the body). Each
# node keeps the source node's pivot and rest rotation: the turret turns about up, the search radar about up, the
# tracking radar about its x (elevation), a cell cover about its x (open).
PARTS = {
    "tor_m1": (
        ("turret", "Turret_348", None),
        ("search_radar", "Search radar_340", "turret"),
        ("tracking_radar", "Tracking radar_343", "turret"),
        ("cover_l", "Hinge L3_315", "turret"),
        ("cover_r", "Hinge R2_321", "turret"),
    ),
}

# The convoy's vehicles: their wheels as nodes of their own (wheels.py), by axle front to back: (y, height, radius) in
# the finished model, and how far out a wheel's pieces lie at least; the T-72's tracks (longer than 6 m) run round its
# idler, six road wheels and sprocket.
WHEELS = {
    "ural4320": (((2.41, 0.58, 0.58), (-1.03, 0.58, 0.58), (-2.38, 0.58, 0.58)), 0.9),
    "t72": (((3.24, 0.89, 0.30), (2.44, 0.48, 0.41), (1.535, 0.48, 0.41), (0.645, 0.48, 0.41), (-0.245, 0.48, 0.41),
             (-1.135, 0.48, 0.41), (-2.03, 0.48, 0.41), (-2.76, 0.855, 0.33)), 1.2),
}
TRACKS = {"t72": 6.0}


def strip_jpeg(d):
    """The JPEG without its comments and ICC profile (APP2): Godot 4.7's loader refuses Blender's profile."""
    out, i = bytearray(d[:2]), 2
    while d[i + 1] != 0xDA:
        n = struct.unpack(">H", d[i + 2:i + 4])[0]
        if d[i + 1] not in (0xE2, 0xFE):
            out += d[i:i + 2 + n]
        i += 2 + n
    return bytes(out + d[i:])


def clean_images(path):
    doc, blob = read_glb(path)
    views = doc["bufferViews"]
    chunks = [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in views]
    for im in doc.get("images", []):
        if im.get("mimeType") == "image/jpeg":
            chunks[im["bufferView"]] = strip_jpeg(chunks[im["bufferView"]])
    write_glb(path, doc, chunks)


def bounds(objs):
    ws = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return Vector([min(w[i] for w in ws) for i in range(3)]), Vector([max(w[i] for w in ws) for i in range(3)])


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def loose_parts(bm):
    """Each connected piece of the bmesh as a list of its vertices."""
    bm.verts.ensure_lookup_table()
    seen, parts = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, part = [v], []
        seen.add(v.index)
        while stack:
            x = stack.pop()
            part.append(x)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        parts.append(part)
    return parts


def material_colour(name, rgb):
    """A plain material's base colour (sRGB 0-255) set, its texture links cut."""
    m = bpy.data.materials[name]
    bsdf = m.node_tree.nodes["Principled BSDF"]
    for link in list(bsdf.inputs["Base Color"].links):
        m.node_tree.links.remove(link)
    lin = [(c / 255) ** 2.2 for c in rgb]
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)


def sketchup_clean(objs, back, small):
    """A SketchUp export's back faces (their own meshes in `back` materials, lying on the front faces: they flicker
    through them), its edge lines (meshes with no faces) and its parts under `small` (source units: bolts, nuts)
    cut. Returns the meshes left."""
    keep = []
    for o in objs:
        a, b = bounds([o])
        if not o.data.polygons or any(m and m.name in back for m in o.data.materials) or (b - a).length < small:
            bpy.data.objects.remove(o)
        else:
            keep.append(o)
    return keep


# The Iron Dome launcher's box in the source (Blender axes after the import, source units; measured from its side
# view): its long axis lies at IRON_DOME_TILT degrees in the y-z plane, its cells towards -y; s runs along the axis to
# the cells, t across it upwards, IRON_DOME_BOX their ranges.
IRON_DOME_TILT = 26.4
IRON_DOME_BOX = ((-0.67, 0.40), (-0.105, 0.47))
# Its lower rear corner (y, z) and the s of its cell face.
IRON_DOME_CORNER = (0.55, -0.36)
IRON_DOME_FACE = 0.362
# The cradle and rails the box rests on, just under it.
IRON_DOME_CRADLE = 0.08
# The box raised to IRON_DOME_ELEVATION (degrees) about its lower rear corner, then moved so that corner sits at
# IRON_DOME_PIVOT (y, z): over the rear frame, clear of the bed, as in Iron_Dome_Battery_Deployed_Near_Ashkelon.jpg.
IRON_DOME_ELEVATION = 68.0
IRON_DOME_PIVOT = (0.37, -0.33)
# The erector struts (foot, top; y, z), which would no longer reach the box, give way to two hydraulic rams of ours
# (the photograph's silver cylinders) from their feet, IRON_DOME_RAM_X either side, to the box's underside at
# IRON_DOME_LIFT (the s where they push it up), IRON_DOME_RAM their radius.
IRON_DOME_STRUT = ((0.20, -0.52), (-0.205, 0.015))
IRON_DOME_LIFT = -0.25
IRON_DOME_RAM_X = 0.08
IRON_DOME_RAM = 0.012
# The launcher's body: the sand of the IDF's air-defence vehicles, sampled from the sunlit box in that photograph
# and lifted to a surface colour (sRGB).
IRON_DOME_SAND = (182, 160, 108)
# Its radio mast, ours (the photograph's thin pole rising behind the box with a small antenna on top): foot (x, y,
# z) on the rear frame, height and radius (source units).
IRON_DOME_MAST = ((0.27, 0.62, -0.40), 1.38, 0.008)
# Filled in by fix_irondome, printed in the model's frame: the middle of the cell face and the box's axis.
LAUNCH = {}


def fix_irondome(objs):
    import bmesh
    import numpy as np

    a = math.radians(IRON_DOME_TILT)
    u = Vector((0.0, -math.cos(a), math.sin(a)))
    n = Vector((0.0, math.sin(a), math.cos(a)))
    (s0, s1), (t0, t1) = IRON_DOME_BOX
    corner = Vector((0.0, *IRON_DOME_CORNER))
    turn = Matrix.Rotation(math.radians(IRON_DOME_TILT - IRON_DOME_ELEVATION), 4, "X")
    box_m = Matrix.Translation(Vector((0.0, *IRON_DOME_PIVOT))) @ turn @ Matrix.Translation(-corner)
    foot, top = (Vector((0.0, *p)) for p in IRON_DOME_STRUT)
    d, lift = top - foot, box_m @ (u * IRON_DOME_LIFT + n * t0)

    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        gone = []
        for part in loose_parts(bm):
            c = sum((v.co for v in part), Vector()) / len(part)
            zs = [v.co.z for v in part]
            s, t = c.dot(u), c.dot(n)
            # The arrow-headed mast on the box's top: not on the real launcher (its thin mast stands behind the box).
            if abs(c.x) < 0.12 and 0.15 < c.y < 0.32 and min(zs) > 0.395:
                gone += part
            # A piece floating clear above the cabinet.
            elif c.y < -0.8 and min(zs) > -0.15:
                gone += part
            elif t < t0 and -0.05 < (c - foot).dot(d) / d.length_squared < 1.05 and (
                    c - foot - d * ((c - foot).dot(d) / d.length_squared)).yz.length < 0.06:
                gone += part
            # The box and the cradle under it (IRON_DOME_CRADLE deep) go up together.
            elif s0 < s < s1 and t0 - IRON_DOME_CRADLE < t < t1:
                for v in part:
                    v.co = box_m @ v.co
        bmesh.ops.delete(bm, geom=list(set(gone)), context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
        # The import's own normals stay where the parts were: smooth by angle instead.
        bpy.context.view_layer.objects.active = o
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(30))
    # Our parts: the mast and the rams, plain sand.
    (mx, my, mz), mh, mr = IRON_DOME_MAST
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, segments=8, radius1=mr, radius2=mr * 0.6, depth=mh,
                          matrix=Matrix.Translation((mx, my, mz + mh / 2)))
    bmesh.ops.create_cone(bm, segments=8, radius1=mr * 3, radius2=mr * 3, depth=mr * 6,
                          matrix=Matrix.Translation((mx, my, mz + mh)))
    for x in (-IRON_DOME_RAM_X, IRON_DOME_RAM_X):
        a, b = Vector((x, foot.y, foot.z)), Vector((x, lift.y, lift.z))
        q = (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, segments=8, radius1=IRON_DOME_RAM, radius2=IRON_DOME_RAM * 0.7,
                              depth=(b - a).length, matrix=Matrix.Translation((a + b) / 2) @ q)
    me = bpy.data.meshes.new("ours")
    bm.to_mesh(me)
    bm.free()
    m = bpy.data.materials.new("ours")
    m.use_nodes = True
    me.materials.append(m)
    material_colour("ours", IRON_DOME_SAND)
    o = bpy.data.objects.new("ours", me)
    bpy.context.scene.collection.objects.link(o)
    o["group"] = "irondome_launcher"
    LAUNCH["face"] = box_m @ (u * IRON_DOME_FACE + n * (t0 + t1) / 2)
    LAUNCH["axis"] = (turn.to_3x3() @ u).normalized()
    # The blotched brown texture evened to the sand: its panel lines and shading kept (each pixel against its
    # surroundings), its large stains gone.
    im = bpy.data.images["material_0_baseColor.png"]
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    lum = px[..., :3] @ np.array([0.299, 0.587, 0.114], dtype=np.float32)

    def blur(x, r):
        for _ in (0, 1):
            c = np.cumsum(np.pad(x, ((r + 1, r), (0, 0)), mode="edge"), axis=0)
            x = ((c[2 * r + 1:] - c[:-2 * r - 1]) / (2 * r + 1)).T
        return x

    detail = np.clip(lum / np.maximum(blur(blur(lum, 12), 12), 1e-3), 0.25, 1.25) ** 0.7
    px[..., :3] = np.array(IRON_DOME_SAND, dtype=np.float32) / 255 * detail[..., None]
    im.pixels.foreach_set(px.ravel())
    im.update()


# The Shahab-3's and the Ghadr-1's paint in Iranian photographs (sRGB), on the body and fins: the Shahab-3 the
# yellow of Sacred_Defence_Week_parade,_2009,_in_Tehran_(010).jpg (its source a deeper gold), the Ghadr-1 the khaki
# of Ghaqr_F_Missile_at_the_Anniversary_of_Islamic_Revolution_2018_01.jpg (its source grey); both Wikimedia
# Commons, CC BY 4.0.
SHAHAB_YELLOW = (228, 212, 118)
GHADR_KHAKI = (178, 165, 112)


# The Shahab-3's four fins: the source's are rounded shells of about 21,800 triangles each, which the budget's
# collapse tears open. Each is rebuilt as a plate on the source's outline (source units, inches: root chord from the
# tail end, tip chord, span beyond the body, thickness), its axis at SHAHAB_AXIS (x, z). In the 2009 parade
# photograph the fins reach about half a body width out and run about an eighth of the length, as these do.
SHAHAB_FIN = (-300.7, 64.5, 30.0, 23.0, 2.87)
SHAHAB_AXIS = (0.0, 290.43)


def fix_shahab3(objs):
    import bmesh

    for o in objs:
        a, b = bounds([o])
        if sum(len(p.vertices) - 2 for p in o.data.polygons) > 20000 and (b - a).y < 70:
            bpy.data.objects.remove(o)
    objs = sketchup_clean(meshes(), ("Translucent_Glass_Blue",), 2.0)
    material_colour("Color_D07", SHAHAB_YELLOW)
    tail, root, tip, span, t = SHAHAB_FIN
    bm = bmesh.new()
    for roll in (0, 90, 180, 270):
        fin(bm, tail, tail, root, tip, span, roll, r0=24.6, t=t)
    bmesh.ops.translate(bm, vec=(SHAHAB_AXIS[0], 0, SHAHAB_AXIS[1]), verts=bm.verts)
    me = bpy.data.meshes.new("fins")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(bpy.data.materials["Color_D07"])
    o = bpy.data.objects.new("fins", me)
    bpy.context.scene.collection.objects.link(o)
    o["group"] = "shahab3"


def fix_ghadr1(objs):
    objs = sketchup_clean(objs, (), 2.0)
    for name in ("material_0", "material"):
        material_colour(name, GHADR_KHAKI)


def add_row(o, move, copy, shift, zmin):
    """One more row of canisters along the length (metres, the model's frame, front +y): the parts between `move`
    (y range) shifted by `shift`, the row between `copy` copied into the gap, all above `zmin`."""
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(o.data)

    def inside(co, r):
        return r[0] < co.y < r[1] and co.z > zmin

    # Whole pieces, so no face is stretched across the cut: those wholly in `copy` copied, those centred in `move`
    # shifted.
    parts = loose_parts(bm)
    faces = list({f for p in parts if all(inside(v.co, copy) for v in p) for v in p for f in v.link_faces})
    moving = [v for p in parts if inside(sum((v.co for v in p), Vector()) / len(p), move) for v in p]
    new = bmesh.ops.duplicate(bm, geom=faces)["geom"]
    bmesh.ops.translate(bm, vec=(0, shift, 0), verts=[g for g in new if isinstance(g, bmesh.types.BMVert)] + moving)
    bm.to_mesh(o.data)
    bm.free()


# Launchers whose source has a row of canisters too few (metres, the model's frame): the Arrow's launcher holds six
# missiles (CSIS Missile Threat, "Arrow 2"), the source four (2 x 2); it gets a third row along the trailer, its front
# row and erector top moved forward. The layout (2 x 3) is inferred.
ROWS = {
    "arrow_launcher": ((-4.39, -2.4), (-5.6, -4.39), 1.165, 2.0),
}


# The Paveh against Sacred_Defence_Week_parade,_2023,_in_Tehran_(107).jpg (Wikimedia Commons, CC BY 4.0): its tail
# is four tan fins in an X and a swept fin stands on its back mid-way; the source has one blue fin under the tail,
# two stubs beside it and no dorsal fin, and its right side's lettering mirrored. Source units (the body 0.072 in
# radius, the nose at -y); the fins (root y, tip y, root chord, tip chord, span) ours.
PAVEH_TAIL = (0.80, 0.86, 0.13, 0.06, 0.15)
PAVEH_DORSAL = (-0.16, -0.06, 0.16, 0.07, 0.13)
PAVEH_TAN = (222, 190, 95)
PAVEH_BLUE = (112, 160, 196)
# The mirrored lettering on the texture (pixels of the 2,048 px base colour: x range, then each block's y range),
# each block flipped along the body.
PAVEH_MIRRORED = ((273, 421), ((455, 671), (1115, 1525)))


def fin(bm, root_y, tip_y, root, tip, span, roll, r0=0.07, t=0.006):
    """A swept plate fin on the body's surface: root chord at root_y back, tip chord at tip_y, `span` out,
    turned `roll` degrees about the body's axis from straight up."""
    import bmesh

    pts = [(root_y, 0), (root_y + root, 0), (tip_y + tip, span), (tip_y, span)]
    q = Matrix.Rotation(math.radians(roll), 3, "Y")
    vs = [bm.verts.new(q @ Vector((side, y, r0 + h))) for side in (-t, t) for y, h in pts]
    faces = [bm.faces.new([vs[i] for i in f])
             for f in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0))]
    # Facing out: the Shahab-3's materials are one-sided.
    bmesh.ops.recalc_face_normals(bm, faces=faces)


def fix_paveh(objs):
    import bmesh
    import numpy as np

    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        gone = []
        for part in loose_parts(bm):
            c = sum((v.co for v in part), Vector()) / len(part)
            # The fin under the tail and the two stubs beside it.
            if c.y > 0.68 and (c.z < -0.06 or (abs(c.z - 0.01) < 0.01 and abs(c.x) > 0.07)):
                gone += part
        bmesh.ops.delete(bm, geom=gone, context="VERTS")
        bm.to_mesh(o.data)
        bm.free()
    for name, rgb, fins in (("paveh_tail", PAVEH_TAN, [(PAVEH_TAIL, r) for r in (45, 135, 225, 315)]),
                            ("paveh_dorsal", PAVEH_BLUE, [(PAVEH_DORSAL, 0)])):
        bm = bmesh.new()
        for f, roll in fins:
            fin(bm, *f, roll)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        me.materials.append(m)
        material_colour(name, rgb)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        o["group"] = "paveh"
    im = bpy.data.images["material_0_baseColor.png"]
    w, h = im.size
    px = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    (x0, x1), blocks = PAVEH_MIRRORED
    for y0, y1 in blocks:
        # The image's rows run from the bottom: y counted from the top as in an image viewer.
        a, b = h - y1, h - y0
        px[a:b, x0:x1] = px[a:b, x0:x1][::-1].copy()
    im.pixels.foreach_set(px.ravel())
    im.update()


# Fixes to a source's parts, made in its own units after the import, before the join.
FIX = {"paveh": fix_paveh, "irondome_launcher": fix_irondome, "shahab3": fix_shahab3, "ghadr1": fix_ghadr1}


def convert(mid, src_dir, out_root):
    zname, (axis, real), ratio, turn, side, cut = MODELS[mid]
    tmp = tempfile.mkdtemp()
    with zipfile.ZipFile(os.path.join(src_dir, zname)) as z:
        z.extractall(tmp)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(tmp, "scene.gltf"))
    bpy.context.view_layer.update()
    # The display props beside the vehicle (a spare missile, a reload rack) go.
    for o in meshes():
        if o.name in DROP.get(mid, ()):
            bpy.data.objects.remove(o)
    if cut is not None:
        for o in meshes():
            a, b = bounds([o])
            if abs((a.x + b.x) / 2) > cut:
                bpy.data.objects.remove(o)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    # The moving parts: each mesh's group (the innermost listed node above it, else the body) and each pivot.
    parts = PARTS.get(mid, ())
    src = {p[1]: p[0] for p in parts}
    pivot = {p[0]: bpy.data.objects[p[1]].matrix_world.copy() for p in parts}

    def group(o):
        while o is not None and o.name not in src:
            o = o.parent
        return src[o.name] if o is not None else mid

    objs = meshes()
    for o in objs:
        o["group"] = group(o)
    # Every mesh in world space, then one object per group; one UV map each (the join keeps every name as its own
    # map).
    for o in objs:
        uv = o.data.uv_layers
        while len(uv) > 1:
            uv.remove(uv[-1])
        if len(uv):
            uv[0].name = "UVMap"
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if mid in FIX:
        FIX[mid](objs)
        objs = meshes()
    # Each part's flat faces merged (lossless: one polygon per plane, the UV seams kept); a big part (over BIG
    # triangles: the hull, the wheels) collapsed to `ratio`, the small ones (barrels, antennas, rails) left whole, as
    # a collapse turns a thin part into scattered points.
    for o in objs:
        if mid in TRIS:
            continue  # the budget's collapse below works on the triangles as they are: long merged faces turn to spikes
        m = o.modifiers.new("planar", "DECIMATE")
        m.decimate_type = "DISSOLVE"
        m.angle_limit = math.radians(0.5)
        m.delimit = {"UV", "MATERIAL", "SHARP"}
        if ratio < 1.0 and o.name not in WHOLE.get(mid, ()) and sum(len(p.vertices) - 2 for p in o.data.polygons) > BIG:
            o.modifiers.new("collapse", "DECIMATE").ratio = ratio
    bpy.ops.object.convert(target="MESH")
    joined = {}
    for g in dict.fromkeys(o["group"] for o in meshes()):
        bpy.ops.object.select_all(action="DESELECT")
        mine = [o for o in meshes() if o["group"] == g]
        for o in mine:
            o.select_set(True)
        bpy.context.view_layer.objects.active = mine[0]
        bpy.ops.object.join()
        joined[g] = bpy.context.view_layer.objects.active
    for o in list(bpy.context.scene.objects):
        if o not in joined.values():
            bpy.data.objects.remove(o)
    for g, o in joined.items():
        o.name = g
    whole = list(joined.values())
    if mid in TRIS:
        o = whole[0]
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        # The collapse stops short at seams: repeated, at most four times, until the budget holds.
        for _ in range(4):
            tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
            if tris <= TRIS[mid]:
                break
            o.modifiers.new("budget", "DECIMATE").ratio = TRIS[mid] / tris
            bpy.ops.object.convert(target="MESH")
        # The points the collapse leaves without a face go (the glTF drops them; the ground is set on the faces).
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.delete_loose()
        bpy.ops.object.mode_set(mode="OBJECT")
    turn_m = Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Rotation(math.radians(PITCH.get(mid, 0.0)), 4, "X")
    for o in whole:
        o.data.transform(turn_m)
        o.data.update()
    bpy.context.view_layer.update()
    mn, mx = bounds(whole)
    k = real / (mx - mn)["xyz".index(axis)]
    # The origin at the middle of the footprint (the lowest quarter: wheels, tracks, the mast's feet; a traversed
    # gun or a raised antenna does not shift it), on the ground.
    low = [v.co for o in whole for v in o.data.vertices if v.co.z < mn.z + 0.25 * (mx.z - mn.z)]
    foot = Vector([(min(v[i] for v in low) + max(v[i] for v in low)) / 2 for i in range(2)] + [min(v.z for v in low)])
    if mid in AIR:
        foot = (mn + mx) / 2
    place = Matrix.Scale(k, 4) @ Matrix.Translation(-foot)
    for o in whole:
        o.data.transform(place)
        o.matrix_world = Matrix.Identity(4)
    if mid in ROWS:
        add_row(whole[0], *ROWS[mid])
    # Each moving part in its pivot's frame (the source node's place and rest rotation, scaled with the model), hung
    # on its parent.
    for name, _, _ in parts:
        m = turn_m @ pivot[name]
        at = Matrix.Translation(place @ m.translation) @ m.to_quaternion().to_matrix().to_4x4()
        joined[name].data.transform(at.inverted())
        joined[name].matrix_world = at
    for name, _, parent in parts:
        o, up = joined[name], joined[parent or mid]
        o.parent = up
        o.matrix_parent_inverse = up.matrix_world.inverted()
    if mid in WHEELS:
        whole += wheels.split_wheels(whole[0], *WHEELS[mid])
    if mid in TRACKS:
        whole += wheels.split_tracks(whole[0], TRACKS[mid])
    for im in bpy.data.images:
        if im.size[0] > side or im.size[1] > side:
            f = side / max(im.size)
            im.scale(max(1, round(im.size[0] * f)), max(1, round(im.size[1] * f)))
    out = os.path.join(out_root, mid)
    os.makedirs(out, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(out, mid + ".glb"),
        export_format="GLB",
        export_image_format="JPEG",
        export_jpeg_quality=85,
        export_animations=False,
        export_tangents=False,
        export_cameras=False,
        export_lights=False,
    )
    clean_images(os.path.join(out, mid + ".glb"))
    shutil.copy(os.path.join(tmp, "license.txt"), os.path.join(out, "license.txt"))
    mn, mx = bounds(whole)
    tris = sum(len(p.vertices) - 2 for o in whole for p in o.data.polygons)
    if mid == "irondome_launcher":
        # The cell face's middle and the box's axis in the glTF frame (x, y up, z back), for the launch.
        f, ax = place @ turn_m @ LAUNCH["face"], turn_m.to_3x3() @ LAUNCH["axis"]
        print("LAUNCH face", [round(v, 3) for v in (f.x, f.z, -f.y)],
              "axis", [round(v, 4) for v in (ax.x, ax.z, -ax.y)])
    print("MODEL", mid, "scale %.4f" % k, "size", [round(v, 2) for v in mx - mn], "tris", tris)
    shutil.rmtree(tmp)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    # With no ids: every model whose zip is in the source folder.
    for mid in args[2:] or [m for m in MODELS if os.path.exists(os.path.join(args[0], MODELS[m][0]))]:
        convert(mid, args[0], args[1])
