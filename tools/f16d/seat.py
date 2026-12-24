# The F-16 3D cockpit's ejection seat, rudder pedals, throttle knobs and floor (modern-iaf/docs/cockpit.md §5.15), put
# into f16.glb after a tools/f16d/cockpit3d.py build (which leaves the seat out). Blender 5 with Cycles:
#   blender -b --python tools/f16d/seat.py -- <FlightGear f16 checkout> shared/extra/models/cockpit3d/f16.glb
#   python3 tools/plane/glb_ktx2.py --bc7 seat_sheet shared/extra/models/cockpit3d/f16.glb
# Run again it replaces its own nodes.
# - SEAT, EJECT_HANDLE: FlightGear's ACES II (Models/Cockpit/chair/chair.ac), its colours after the photographs of the
#   F-16's seat named in SOURCES.md: a black wool pan cover, a sage back cushion, grey metal, yellow handle; the lap
#   belts and the shoulder harness are ours. The safety lever stands down (armed).
# - PEDALS: FlightGear's (rudder_pedals.ac) with a grooved bar of ours along each foot, in place of the body's.
# - the throttle's knobs (their nodes keep their names and hinge): ours, grey and grooved; its arm grey, its grip black.
# - the floor's sheet (floor.png) drawn again: plain grey paint and rivets.
# All but the grip and the floor share one baked sheet (colour x ambient occlusion). Its material is named pilot_seat,
# so cockpit3d.gd gives it the dim fill of the pilot's place (UNLIT "pilot_") and no backlit labels.
import json
import math
import os
import struct
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "plane"))
import kit  # noqa: E402

FG, GLB = map(os.path.abspath, sys.argv[sys.argv.index("--") + 1:][:2])
COCKPIT = os.path.join(FG, "Models/Cockpit")
SIZE = 2048  # the sheet
C = Matrix(((0, 1, 0, 0), (-1, 0, 0, 0), (0, 0, 1, 0), (0, 0, 0, 1)))  # FlightGear's frame -> Blender's
SHIFT = Vector((0.0, -1.05, 0.0))  # tools/f16d/cockpit3d.py's
BLACK, GREY, METAL = (0.018, 0.019, 0.020), (0.12, 0.13, 0.135), (0.22, 0.225, 0.225)
WEBBING = (0.20, 0.26, 0.275)  # the belts: grey-blue nylon (the EFKA photograph)
SAGE = np.array([0.27, 0.30, 0.205])  # the back cushion's cloth, linear
DAY = 0.3  # the sheet's level: cockpit3d.gd's fill and the sun lift it about this much back
# The parts whose print must read get more of the sheet: name -> times its size.
CLOSE = {"eject-handle": 2.6, "ejection-safety-lever": 2.6, "restreint-handle": 2.2, "seat-cushion": 1.3}
# The dense parts, thinned before the bake to this much of their triangles: on the Iris Xe their number is what the seat
# costs. back-structure and restreint-handle stay whole: thinned, the slot and the lettering printed on them shear.
THIN = {"seat-cushion": 0.3, "back-cushion": 0.35, "bucket-structure": 0.4, "bottle": 0.25, "main-chute-container": 0.4,
        "main-chute-extractor": 0.25, "cables": 0.4, "cables.001": 0.2, "cables.002": 0.1, "oxygen-pull-ring": 0.5,
        "pitot-tubes": 0.6, "inertia-reel-handle": 0.4}
KNOBS = {"anim011": "comm", "anim012": "cursor", "anim016": "antenna", "anim017": "dogfight", "anim019": "range",
         "anim020": "speed_brake"}  # the throttle's nodes in f16.glb and their FlightGear objects


def picture(name, rgb):
    """An sRGB image from linear rows (the top row first)."""
    h, w = rgb.shape[:2]
    s = np.where(rgb <= 0.0031308, rgb * 12.92, 1.055 * np.maximum(rgb, 1e-6) ** (1 / 2.4) - 0.055)
    img = bpy.data.images.new(name, w, h)
    img.pixels = np.dstack([s, np.ones((h, w))])[::-1].astype(np.float32).ravel()
    img.pack()
    return img


def place(objs):
    for o in objs:
        o.data.transform(Matrix.Translation(SHIFT - ROOT))


def ribbon(name, path, across, width, mat, thick=0.0022):
    """A strap `width` wide along `path`, `across` its side to side direction at each point (one, or one a point)."""
    verts, faces = [], []
    side = across if isinstance(across, list) else [across] * len(path)
    for i, p in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        s = (side[i] - along * side[i].dot(along)).normalized()
        up = s.cross(along)
        for a, b in ((-1, 0), (1, 0), (1, 1), (-1, 1)):
            verts.append(p + s * (a * width / 2) + up * (b * thick))
        if i:
            k = 4 * (i - 1)
            faces += [(k + a, k + (a + 1) % 4, k + 4 + (a + 1) % 4, k + 4 + a) for a in range(4)]
    faces += [(3, 2, 1, 0), tuple(range(len(verts) - 4, len(verts)))]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    bpy.context.view_layer.update()
    return o


def laid(objs, points, down, lift, width):
    """`points` dropped along `down` onto the surfaces `objs`, a strap `width` wide (across x) resting on the highest
    ground under it, `lift` off."""
    trees = [BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons]) for o in objs]
    drop = []  # how far each point falls: the least over the strap's width
    for p in points:
        hits = [t.ray_cast(p - down * 0.4 + Vector((w * width / 2, 0, 0)), down)
                for t in trees for w in (-1, -0.5, 0, 0.5, 1)]
        drop.append(min((h[3] for h in hits if h[0] is not None), default=0.4))
    drop = [min(drop[max(i - 1, 0):i + 2]) for i in range(len(drop))]  # it bridges the quilting's grooves
    drop = [(drop[max(i - 1, 0)] + 2 * d + drop[min(i + 1, len(drop) - 1)]) / 4 for i, d in enumerate(drop)]
    return [p + down * (d - 0.4 - lift) for p, d in zip(points, drop)]


def between(a, b, n=14):
    return [Vector(a).lerp(Vector(b), i / (n - 1)) for i in range(n)]


def buckle(name, at, along, up, mats, w=0.048):
    """A lap belt's or a harness's end fitting: a metal frame, its bar and its dark latch."""
    x = along.cross(up).normalized()
    m = Matrix((x, along.normalized(), x.cross(along).normalized())).transposed().to_4x4()
    out = [kit.box(name + "_f%d" % i, c, s, mats["metal"], bevel=0.0015) for i, (c, s) in enumerate((
        ((-w / 2, 0, 0), (0.005, 0.038, 0.006)), ((w / 2, 0, 0), (0.005, 0.038, 0.006)),
        ((0, 0.017, 0), (w, 0.005, 0.006)), ((0, -0.016, 0), (w, 0.006, 0.006))))]
    out.append(kit.box(name + "_l", (0, 0.002, 0.002), (w - 0.010, 0.022, 0.007), mats["black"], bevel=0.002))
    for o in out:
        o.data.transform(Matrix.Translation(at) @ m @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    return out


def fluted(name, at, axis, r, depth, mat, teeth=14):
    """A grooved knob (the throttle's, as the photograph of Clark's F-16 and the grip's diagram show them)."""
    n = teeth * 4
    ring = [(r * (1.0 if k % 4 in (0, 1) else 0.88), 2 * math.pi * k / n) for k in range(n)]
    cap = [(r * 0.8, a) for _r, a in ring]
    verts = [Vector((q * math.cos(a), q * math.sin(a), z)) for row, z in ((ring, 0), (ring, depth * 0.85), (cap, depth))
             for q, a in row]
    faces = [(i * n + k, i * n + (k + 1) % n, (i + 1) * n + (k + 1) % n, (i + 1) * n + k)
             for i in (0, 1) for k in range(n)]
    faces.append(tuple(range(2 * n, 3 * n)))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.materials.append(mat)
    me.transform(Matrix.Translation(at) @ axis.to_track_quat('Z', 'Y').to_matrix().to_4x4())
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    return o


def seat(mats):
    ac = kit.import_ac(os.path.join(COCKPIT, "chair/chair.ac"), prefix="")
    del ac["rocket-catapult"]  # behind the seat's back
    # FlightGear's sheets recoloured: the back cushion's green cloth sage, its quilting's shading kept; the handle amber
    # (the egress photograph); the seat's light grey paint half as light, as the Twenthe photograph shows it.
    for img in bpy.data.images:
        if len(img.pixels) == 0:
            continue
        px = np.array(img.pixels, dtype=np.float32).reshape(-1, 4)
        rgb = px[:, :3]
        lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
        if img.name.startswith("seat-cushion.png"):
            lum = rgb @ np.array([0.3, 0.59, 0.11], np.float32)
            shade = np.clip(lum / np.percentile(lum, 85), 0.25, 1.15)[:, None] ** 1.1
            lin = np.clip(SAGE * shade, 0, 1)
        elif img.name.startswith("eject-handle"):
            yellow = rgb[:, 0] - rgb[:, 2] > 0.3  # its stripes, and the safety lever's grey on the same sheet, stay
            lin[yellow] *= (1.0, 0.72, 1.0)
        else:
            grey = np.clip(1.5 - 5 * np.ptp(rgb, axis=1) / np.maximum(rgb.max(axis=1), 0.01), 0, 1)
            lin = lin * (1 - 0.5 * grey)[:, None]
        px[:, :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.maximum(lin, 1e-6) ** (1 / 2.4) - 0.055)
        img.pixels = px.ravel()
    # The pan's cover: black wool, its pile in the shape and the paint.
    pan = ac["seat-cushion"]
    pan.data.materials.clear()
    pan.data.materials.append(mats["wool"])
    for p in pan.data.polygons:
        p.material_index = 0
        p.use_smooth = True
    sub = pan.modifiers.new("s", 'SUBSURF')
    sub.subdivision_type, sub.levels = 'SIMPLE', 1
    tex = bpy.data.textures.new("wool", 'CLOUDS')
    tex.noise_scale = 0.016
    d = pan.modifiers.new("d", 'DISPLACE')
    d.texture, d.texture_coords, d.strength, d.mid_level = tex, 'GLOBAL', 0.008, 0.3
    dg = bpy.context.evaluated_depsgraph_get()
    pan.data = bpy.data.meshes.new_from_object(pan.evaluated_get(dg))
    pan.modifiers.clear()
    pan.data.attributes.remove(pan.data.attributes["sharp_edge"]) if "sharp_edge" in pan.data.attributes else None
    for n, ratio in THIN.items():
        kit.decimate(ac[n], ratio)
    # The side plates' tops, 4 cm lower: in the F-16's tub FlightGear's stand over the gear handle when it is down; in
    # the Twenthe photograph it is clear of them.
    for v in ac["bucket-structure"].data.vertices:
        if v.co.y > 4.45 and v.co.z > 0.24:
            v.co.z = 0.24 + (v.co.z - 0.24) * 0.55
    # The harness knob, a black ball; the headrest, dark grey (the Kauhava photograph).
    for n, m in (("inertia-reel-handle", "black"), ("head-rest", "headrest")):
        ac[n].data.materials.clear()
        ac[n].data.materials.append(mats[m])
        for p in ac[n].data.polygons:
            p.material_index = 0
    belts = []
    down = Vector((0, 0, -1))
    for s in (-1, 1):
        # The lap belt: from the pan's back corner along the cushion's side to its front, the fitting at its end.
        path = laid([pan], between((s * 0.150, 4.215, 0.1), (s * 0.168, 4.50, 0.1), 16), down, 0.003, 0.044)
        belts.append(ribbon("lap%d" % s, path, Vector((1, 0, 0)), 0.044, mats["webbing"]))
        belts.append(ribbon("lapd%d" % s, [p + Vector((0, 0, 0.0024)) for p in path[9:15]], Vector((1, 0, 0)), 0.046,
                            mats["webbing"]))  # its doubled, stitched end
        belts += buckle("lapb%d" % s, path[-1] + Vector((0, 0.012, 0.005)), path[-1] - path[-3], Vector((0, 0, 1)), mats)
        # The shoulder harness: out of the reel's slot in the seat's back and down the back cushion.
        out = Vector((0, -0.92, -0.39)).normalized()  # into the back cushion
        path = between((s * 0.033, 3.877, 0.643), (s * 0.072, 4.06, 0.30), 18)
        path = laid([ac["back-cushion"], ac["back-structure"]], path, out, 0.004, 0.042)
        path = [path[0] + out * 0.012 + Vector((0, 0, 0.004))] + path  # its end inside the slot
        belts.append(ribbon("sh%d" % s, path, Vector((1, 0, 0)), 0.042, mats["webbing"]))
        belts += buckle("shb%d" % s, path[-1] - out * 0.004, path[-1] - path[-3], -out, mats)
    return ac.pop("eject-handle"), list(ac.values()) + belts


def pedals(mats):
    m = C @ Matrix.Translation((-5.05, 0, 0.14)) @ C.inverted()
    out = list(kit.import_ac(os.path.join(COCKPIT, "rudder_pedals.ac"), matrix=m, prefix="").values())
    for o in out:
        o.data.materials.clear()
        o.data.materials.append(mats["pedal"])
    for s in (-1, 1):  # the grooved bar along the foot (the Twenthe photograph)
        for i in range(5):
            out.append(kit.cyl("bar%d%d" % (s, i), (s * 0.135, 4.992 - 0.003 * i, 0.128 + 0.0085 * i), 0.0052, 0.176,
                               mats["pedal_bar"], rot=(0, 90, 0), verts=10))
    return out


def throttle(mats):
    ac = kit.import_ac(os.path.join(COCKPIT, "throttle.ac"), prefix="t_")
    out = {}
    grip = ac["GRIP"].data
    middle = sum((v.co for v in grip.vertices), Vector()) / len(grip.vertices)
    for node, n in KNOBS.items():
        vs = [v.co for v in ac[n].data.vertices]
        lo, hi = Vector(map(min, *vs)), Vector(map(max, *vs))
        c, size = (lo + hi) / 2, hi - lo
        thin = min(range(3), key=lambda i: size[i])
        r = sorted(size)[1] / 2
        axis = Vector((0, 0, 0))
        axis[thin] = math.copysign(1.0, (c - middle)[thin])
        if max(size) - min(size) < 0.004:  # FlightGear's ball: the knob stands out of the grip there
            tree = BVHTree.FromPolygons([v.co for v in grip.vertices], [p.vertices for p in grip.polygons])
            hit = tree.find_nearest(c)
            axis = hit[1] if hit[1].dot(c - middle) > 0 else (c - middle).normalized()
            r *= 0.95
        big = {"range": 0.0095, "antenna": 0.0125}.get(n, r)
        depth = {"range": 0.018, "antenna": 0.007}.get(n, 0.011)
        out[node] = [fluted(node, c - axis * depth * 0.55, axis, big, depth, mats["knob"], 10 if big < 0.009 else 16)]
    base = ac["BASE"]
    base.data.materials.clear()
    base.data.materials.append(mats["grey"])
    out["anim010"] = [base]
    for n, o in ac.items():
        if n != "BASE":
            bpy.data.objects.remove(o)
    return out


def flat(name, rgb, vary=0.0):
    """A plain colour, or with `vary` a mottled one (3D noise, so it needs no UV)."""
    m = kit.material(name, rgb, roughness=0.8)
    if vary:
        nt = m.node_tree
        co, no, mr = (nt.nodes.new(t) for t in ("ShaderNodeTexCoord", "ShaderNodeTexNoise", "ShaderNodeMapRange"))
        no.inputs["Scale"].default_value, no.inputs["Detail"].default_value = vary, 5.0
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        lo, hi = (0.6, 1.5) if name == "wool" else (0.85, 1.12)
        mix.inputs[6].default_value = (*[c * lo for c in rgb], 1)
        mix.inputs[7].default_value = (*[c * hi for c in rgb], 1)
        mr.inputs[1].default_value, mr.inputs[2].default_value = 0.3, 0.7
        nt.links.new(co.outputs["Object"], no.inputs["Vector"])
        nt.links.new(no.outputs[0], mr.inputs[0])
        nt.links.new(mr.outputs[0], mix.inputs[0])
        bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
        nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    m.use_backface_culling = False
    return m


def bake(objs, away):
    """One sheet for `objs`: their colour times their ambient occlusion, on the UV layer `atlas`. `away`: the objects
    that stand apart from the seat in the bake (the throttle's parts, modelled at their own origin)."""
    for i, o in enumerate(away):
        o.location = Vector((3 + 0.5 * i, 0, 0))
    for o in objs:
        me = o.data
        if not me.uv_layers:
            me.uv_layers.new(name="UVMap")
        me.uv_layers[0].name = "UVMap"
        me.uv_layers[0].active_render = True
        me.uv_layers.new(name="atlas")
        me.uv_layers["atlas"].active = True
    kit.deselect()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.001)
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode='OBJECT')
    for o in objs:
        k = CLOSE.get(o.name, 1.6 if o in away else 1.0)
        if k != 1.0:
            uv = np.empty(len(o.data.loops) * 2, np.float32)
            o.data.uv_layers["atlas"].data.foreach_get("uv", uv)
            o.data.uv_layers["atlas"].data.foreach_set("uv", uv * k)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, scale=True, margin=0.0015)
    bpy.ops.object.mode_set(mode='OBJECT')
    # The consoles' sides, the floor and the pedestal shade the seat, not baked themselves.
    dark = flat("shade", (0.1, 0.1, 0.1))
    shade = [kit.box("shade%d" % i, c, s, dark, bevel=0) for i, (c, s) in enumerate((
        ((-0.41, 4.4, -0.05), (0.29, 1.7, 0.40)), ((0.41, 4.4, -0.05), (0.29, 1.7, 0.40)),
        ((0, 4.4, -0.26), (0.6, 1.7, 0.02)), ((0, 5.1, 0.02), (0.09, 0.5, 0.3))))]
    for o in shade:
        o.location -= Vector(ROOT) - SHIFT
    # One joined copy is baked: Cycles reads the whole scene again for every object it bakes.
    kit.deselect()
    copies = [o.copy() for o in objs]
    for o, c in zip(objs, copies):
        c.data = o.data.copy()
        kit.scene().collection.objects.link(c)
        c.select_set(True)
        o.hide_render = True
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    whole = copies[0]
    sc = kit.scene()
    sc.render.engine = 'CYCLES'
    sc.world = sc.world or bpy.data.worlds.new("w")
    sc.world.light_settings.distance = 0.25
    sc.render.bake.margin = 6
    got = {}
    for what in ("colour", "ao"):
        img = bpy.data.images.new("bake_" + what, SIZE, SIZE, float_buffer=True)
        for m in set(whole.data.materials):
            t = m.node_tree.nodes.new("ShaderNodeTexImage")
            t.image = img
            m.node_tree.nodes.active = t
        sc.cycles.samples = 2 if what == "colour" else 32
        if what == "colour":
            bpy.ops.object.bake(type='DIFFUSE', pass_filter={'COLOR'})
        else:
            bpy.ops.object.bake(type='AO')
        print("baked", what, flush=True)
        got[what] = np.array(img.pixels, dtype=np.float32).reshape(SIZE, SIZE, 4)[::-1, :, :3]
    for o in [*shade, whole]:
        bpy.data.objects.remove(o)
    for o in away:
        o.location = Vector()
    return picture("seat_sheet", np.clip(got["colour"] * (0.22 + 0.78 * got["ao"]) * DAY, 0, 1))


def encoded(img, form='PNG', quality=88):
    path = os.path.join(bpy.app.tempdir, img.name)
    sc = kit.scene()
    s = sc.render.image_settings
    s.file_format, s.quality, s.color_mode = form, quality, 'RGB'
    sc.view_settings.view_transform = 'Standard'
    img.save_render(path, scene=sc)
    return open(path, "rb").read()


def floor():
    """The floor's sheet on FlightGear's UVs (u fore and aft, v across, 0.17..0.87 of it the floor's width): one cool
    grey, a seam and a row of rivets along each side, as the Twenthe photograph shows the ramp. The colours are steps of
    BC1's (gltf.gd packs the sheet so): any mottle between them came out in pink and green blotches."""
    w, h = 1024, 512
    rgb = np.full((h, w, 3), (74, 77, 82)) / 255.0
    y, x = np.mgrid[0:h, 0:w]
    for v, side in ((0.215, 1), (0.825, -1)):
        d = np.hypot((x + 13) % 26 - 13, y - v * h)
        rgb[np.abs(y - v * h - side * 14) < 1] = (49 / 255.0, 53 / 255.0, 57 / 255.0)
        rgb[d < 4.5] = (58 / 255.0, 61 / 255.0, 66 / 255.0)
        rgb[d < 3] = (90 / 255.0, 93 / 255.0, 99 / 255.0)
    return picture("floor", ((rgb + 0.055) / 1.055) ** 2.4)


# --- f16.glb -----------------------------------------------------------------------------------------------------------
data = open(GLB, "rb").read()
jn = struct.unpack("<I", data[12:16])[0]
gl = json.loads(data[20:20 + jn])
binc = bytearray(data[20 + jn + 8:])
by_name = {n.get("name"): n for n in gl["nodes"]}
root = next(n for n in gl["nodes"] if "children" in n)
t = root["translation"]
ROOT = Vector((t[0], -t[2], t[1]))


def view(raw, target=None):
    binc.extend(b"\0" * (-len(binc) % 4))
    gl["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": len(raw)})
    if target:
        gl["bufferViews"][-1]["target"] = target
    binc.extend(raw)
    return len(gl["bufferViews"]) - 1


def accessor(arr, target, kind, bounds=False):
    a = {"bufferView": view(arr.tobytes(), target), "count": len(arr), "type": kind,
         "componentType": {np.float32: 5126, np.uint16: 5123, np.uint32: 5125}[arr.dtype.type]}
    if bounds:
        a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
    gl["accessors"].append(a)
    return len(gl["accessors"]) - 1


def mesh_index(name, objs, origin, material):
    """`objs` as one glTF mesh about `origin` (Blender's frame); returns its index and its triangles."""
    rows = []
    for o in objs:
        me = o.data
        me.calc_loop_triangles()
        loops = np.array([l for f in me.loop_triangles for l in f.loops])
        vert = np.array([l.vertex_index for l in me.loops])[loops]
        co = np.array([v.co for v in me.vertices], np.float32)[vert] - np.array(origin, np.float32)
        no = np.array([c.vector for c in me.corner_normals], np.float32)[loops]
        uv = np.array([d.uv for d in me.uv_layers["atlas"].data], np.float32)[loops]
        uv[:, 1] = 1 - uv[:, 1]
        rows.append(np.hstack([co[:, [0, 2, 1]] * (1, 1, -1), no[:, [0, 2, 1]] * (1, 1, -1), uv]).astype(np.float32))
    r = np.vstack(rows)
    r, idx = np.unique(r.round(5), axis=0, return_inverse=True)
    idx = idx.ravel().astype(np.uint16 if len(r) < 65536 else np.uint32)
    gl["meshes"].append({"name": name, "primitives": [{"attributes": {
        "POSITION": accessor(np.ascontiguousarray(r[:, :3]), 34962, "VEC3", True),
        "NORMAL": accessor(np.ascontiguousarray(r[:, 3:6]), 34962, "VEC3"),
        "TEXCOORD_0": accessor(np.ascontiguousarray(r[:, 6:]), 34962, "VEC2")},
        "indices": accessor(idx, 34963, "SCALAR"), "material": material}]})
    return len(gl["meshes"]) - 1, len(idx) // 3


def texture_image(tex):
    return tex.get("extensions", {}).get("KHR_texture_basisu", tex).get("source")


def set_material(rec):
    i = next((i for i, m in enumerate(gl["materials"]) if m.get("name") == rec["name"]), len(gl["materials"]))
    gl["materials"][i:i + 1] = [rec]
    return i


def compact():
    """Drops the meshes no node draws and the buffer views, accessors and images nothing reads any more."""
    used = sorted({n["mesh"] for n in gl["nodes"] if "mesh" in n})
    for n in gl["nodes"]:
        if "mesh" in n:
            n["mesh"] = used.index(n["mesh"])
    gl["meshes"] = [gl["meshes"][i] for i in used]
    prims = [p for m in gl["meshes"] for p in m["primitives"]]
    acc = sorted({i for p in prims for i in [p["indices"], *p["attributes"].values()]})
    at = {a: i for i, a in enumerate(acc)}
    for p in prims:
        p["indices"] = at[p["indices"]]
        p["attributes"] = {k: at[v] for k, v in p["attributes"].items()}
    gl["accessors"] = [gl["accessors"][i] for i in acc]
    holders = gl["accessors"] + gl["images"]
    views = sorted({h["bufferView"] for h in holders})
    out, packed = bytearray(), []
    for i in views:
        v = gl["bufferViews"][i]
        out.extend(b"\0" * (-len(out) % 4))
        raw = binc[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        packed.append({**v, "byteOffset": len(out)})
        out.extend(raw)
    for h in holders:
        h["bufferView"] = views.index(h["bufferView"])
    gl["bufferViews"] = packed
    return out


bpy.ops.wm.read_factory_settings(use_empty=True)
mats = {"wool": flat("wool", (0.03, 0.03, 0.031), 420.0), "webbing": flat("webbing", WEBBING, 400.0),
        "metal": flat("metal", METAL), "headrest": flat("headrest", (0.074, 0.087, 0.102)),
        "black": flat("black", BLACK), "grey": flat("grey", GREY),
        "pedal": flat("pedal", (0.08, 0.085, 0.087), 30.0), "pedal_bar": flat("pedal_bar", (0.13, 0.135, 0.137)),
        "knob": flat("knob", (0.18, 0.187, 0.19))}
handle, chair = seat(mats)
feet = pedals(mats)
knobs = throttle(mats)
for o in kit.scene().objects:  # kit's boxes and cylinders carry their place in the object
    if o.type == 'MESH' and o.matrix_world != Matrix.Identity(4):
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
place([handle] + chair + feet)
lever = [o for objs in knobs.values() for o in objs]
sheet = bake([handle] + chair + feet + lever, lever)

img = {"name": "seat_sheet", "mimeType": "image/png"}
i = next((i for i, m in enumerate(gl["images"]) if m.get("name") == "seat_sheet"), len(gl["images"]))
gl["images"][i:i + 1] = [{**img, "bufferView": view(encoded(sheet))}]
j = next((j for j, m in enumerate(gl["textures"]) if texture_image(m) == i), len(gl["textures"]))
gl["textures"][j:j + 1] = [{"sampler": 0, "source": i}]
m = set_material({"name": "pilot_seat", "pbrMetallicRoughness": {
    "baseColorTexture": {"index": j}, "metallicFactor": 0.0, "roughnessFactor": 0.8}})
count = {}
mid = sum((v.co for v in handle.data.vertices), Vector()) / len(handle.data.vertices)
for name, objs, origin in (("SEAT", chair, Vector()), ("EJECT_HANDLE", [handle], mid), ("PEDALS", feet, Vector())):
    k, count[name] = mesh_index(name, objs, origin, m)
    n = by_name.get(name)
    if n is None:
        n = {"name": name}
        gl["nodes"].append(n)
        root["children"].append(len(gl["nodes"]) - 1)
    n["mesh"], n["translation"] = k, [origin.x, origin.z, -origin.y]
for name, objs in knobs.items():
    by_name[name]["mesh"], count[name] = mesh_index(name, objs, Vector(), m)
# The grip: satin black beside its grey knobs.
grip = json.loads(json.dumps(next(x for x in gl["materials"] if x["name"] == "ac_throttle.png_0")))
grip["name"] = "ac_throttle.png_grip"
grip["pbrMetallicRoughness"].update({"baseColorFactor": [0.42, 0.42, 0.43, 1.0], "roughnessFactor": 0.38})
gl["meshes"][by_name["THROTTLE"]["mesh"]]["primitives"][0]["material"] = set_material(grip)
# The body's own pedals go; the floor's sheet.
body = gl["meshes"][by_name["f16_cockpit3d_body"]["mesh"]]
body["primitives"] = [p for p in body["primitives"] if gl["materials"][p["material"]]["name"] != "pedal"]
tex = gl["textures"][next(x for x in gl["materials"] if x["name"].startswith("ac_floor.png"))
                     ["pbrMetallicRoughness"]["baseColorTexture"]["index"]]
src = texture_image(tex)
tex.pop("extensions", None)
tex["source"] = src
gl["images"][src] = {"name": "floor", "mimeType": "image/jpeg", "bufferView": view(encoded(floor(), 'JPEG'))}

binc = compact()
gl["buffers"][0]["byteLength"] = len(binc)
js = json.dumps(gl, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
binc.extend(b"\0" * (-len(binc) % 4))
out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binc))
out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binc), 0x004E4942) + bytes(binc)
open(GLB, "wb").write(out)
meta_path = GLB[:-4] + ".json"
meta = json.load(open(meta_path))
meta["animations"]["EJECT_HANDLE"] = [{"type": "translate", "prop": "f16/seat/eject", "factor": 0.01, "offset": 0.0,
                                       "centre": [0.0, 0.0, 0.0], "axis": [0.0, 1.0, 0.0]}]
meta["controls"]["EJECT_HANDLE"] = {"prop": "f16/seat/eject", "mode": "push", "press": 1.0, "rest": 0.0, "modelled": 0.0}
open(meta_path, "w", newline="\n").write(json.dumps(meta, indent=1))
print("seat:", count, "triangles", sum(count.values()), "bytes", len(out))
