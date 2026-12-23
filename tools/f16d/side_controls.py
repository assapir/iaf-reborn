# The F-16 3D cockpit's two controls outboard of the left console, which FlightGear's cockpit lacks (T.O. GR1F-16CJ-1
# fig. 1-3 sheet 2, items 13 and 17; modern-iaf/docs/cockpit.md §5.14), our own geometry. Run after each
# tools/f16d/cockpit3d.py build (Blender only for its font):
#   blender -b --python tools/f16d/side_controls.py -- shared/extra/models/cockpit3d/f16.glb
# - DEFOG: the lever beside the FLT CONTROL panel, sliding from MIN aft to MAX forward (p. 1-80);
# - CANOPY_JETT: the CANOPY JETTISON T-handle beside the fuel panel (p. 1-160), up off its clips when pulled;
# - SIDE_PLATES: their plates, slot, clips and words.
# The places and sizes are read off the figure (inferred). They lie on the ledge (LEDGE_*, measured on the body).
import json
import struct
import sys

import bpy
import numpy as np

GLB = sys.argv[sys.argv.index("--") + 1]
LEDGE_X, LEDGE_Z = -0.578, 0.146  # the ledge's middle (x right, y forward, z up, m; the model's root at its place)
LEDGE_N = np.array([0.17, 0.0, 0.98544])
DEFOG_Y, DEFOG_HALF = 2.785, 0.04  # the slot's middle and half its travel
JETT_Y, JETT_HALF, JETT_PULL = 2.995, 0.05, 0.03
BANDS = 18  # across the T-handle, the word's yellow plate in the middle
MATERIALS = {"spider_yellow": None, "spider_fitting": None, "canopy_switch": None,
             "side_white": {"name": "side_white", "pbrMetallicRoughness": {
                 "baseColorFactor": [0.75, 0.75, 0.72, 1.0], "metallicFactor": 0.0, "roughnessFactor": 0.6}}}
YELLOW, GREY, BLACK, WHITE = MATERIALS

data = open(GLB, "rb").read()
jn = struct.unpack("<I", data[12:16])[0]
gl = json.loads(data[20:20 + jn])
binc = bytearray(data[20 + jn + 8:])
if any(n.get("name") == "DEFOG" for n in gl["nodes"]):
    sys.exit("side_controls: already there")
body = next(i for i, n in enumerate(gl["nodes"]) if n.get("name") == "f16_cockpit3d_body")
root = next(n for n in gl["nodes"] if body in n.get("children", []))
root_at = np.array(root.get("translation", [0.0, 0.0, 0.0]))

U, W = np.array([0.0, 1.0, 0.0]), LEDGE_N  # u forward, v outboard, w up off the ledge
V = np.cross(W, U)


def to_gl(v):  # Blender's frame -> glTF's
    return np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1)


def place(y, uvw):
    uvw = np.asarray(uvw, float)
    p = np.array([LEDGE_X, y, LEDGE_Z]) + uvw[..., :1] * U + uvw[..., 1:2] * V + uvw[..., 2:] * W
    return to_gl(p) - root_at


def box(y, mat, u0, v0, u1, v1, w0, w1):
    c = [(u, v, w) for w in (w0, w1) for v in (v0, v1) for u in (u0, u1)]
    quads = [(4, 5, 7, 6), (1, 0, 2, 3), (0, 1, 5, 4), (3, 2, 6, 7), (2, 0, 4, 6), (1, 3, 7, 5)]
    t = [c[q[k]] for q in quads for k in (0, 1, 2, 0, 2, 3)]
    return mat, place(y, t).reshape(-1, 3, 3)


def word(y, mat, text, u, v, w, size):
    bpy.ops.object.text_add()
    t = bpy.context.active_object
    t.data.body, t.data.size, t.data.resolution_u = text, size, 3
    t.data.align_x = t.data.align_y = 'CENTER'
    bpy.ops.object.convert(target='MESH')
    m = bpy.context.active_object.data
    m.calc_loop_triangles()
    p = np.array([[*m.vertices[i].co] for f in m.loop_triangles for i in f.vertices]) + (u, v, w)
    return mat, place(y, p).reshape(-1, 3, 3)


def append(arr, target, kind, bounds=False):
    binc.extend(b"\0" * (-len(binc) % 4))
    gl["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": arr.nbytes, "target": target})
    binc.extend(arr.tobytes())
    a = {"bufferView": len(gl["bufferViews"]) - 1, "count": len(arr), "type": kind,
         "componentType": 5126 if arr.dtype == np.float32 else 5123}
    if bounds:
        a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
    gl["accessors"].append(a)
    return len(gl["accessors"]) - 1


def material(name):
    i = next((i for i, m in enumerate(gl["materials"]) if m.get("name") == name), -1)
    if i < 0:
        gl["materials"].append(MATERIALS[name] or sys.exit(f"side_controls: no material {name}"))
        i = len(gl["materials"]) - 1
    return i


def node(name, parts):
    centre = np.concatenate([t.reshape(-1, 3) for _m, t in parts])
    centre = (centre.min(0) + centre.max(0)) / 2
    prims = []
    for mat in dict.fromkeys(m for m, _t in parts):
        t = np.concatenate([t for m, t in parts if m == mat])
        n = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])
        n = np.repeat(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12), 3, axis=0)
        p = (t.reshape(-1, 3) - centre).astype(np.float32)
        prims.append({"attributes": {"POSITION": append(p, 34962, "VEC3", True),
                                     "NORMAL": append(n.astype(np.float32), 34962, "VEC3")},
                      "indices": append(np.arange(len(p), dtype=np.uint16), 34963, "SCALAR"),
                      "material": material(mat)})
    gl["meshes"].append({"name": name, "primitives": prims})
    gl["nodes"].append({"name": name, "mesh": len(gl["meshes"]) - 1, "translation": centre.tolist()})
    root["children"].append(len(gl["nodes"]) - 1)


y, h = DEFOG_Y, DEFOG_HALF
plates = [box(y, BLACK, -h - 0.016, -0.014, h + 0.016, 0.012, -0.006, 0.002),
          box(y, GREY, -h - 0.003, 0.003, h + 0.003, 0.006, 0.002, 0.0026),
          word(y, WHITE, "DEFOG", 0.0, -0.0075, 0.0025, 0.0065),
          word(y, WHITE, "MIN", -h, -0.0075, 0.0025, 0.0055),
          word(y, WHITE, "MAX", h, -0.0075, 0.0025, 0.0055)]
node("DEFOG", [box(y, GREY, -0.002, 0.003, 0.002, 0.006, 0.0, 0.008),
               box(y, BLACK, -0.006, 0.0005, 0.006, 0.0095, 0.008, 0.017)])
y, h2 = JETT_Y, JETT_HALF
plates += [box(y, BLACK, -h2 - 0.004, -0.016, h2 + 0.004, 0.016, -0.006, 0.002)]
plates += [box(y, GREY, c - 0.003, -0.011, c + 0.003, 0.011, 0.002, 0.011) for c in (-0.022, 0.022)]
bar = [word(y, BLACK, "CANOPY", 0.0, 0.0032, 0.0235, 0.0068), word(y, BLACK, "JETTISON", 0.0, -0.0032, 0.0235, 0.0068)]
for i in range(BANDS):
    end = min(i, BANDS - 1 - i)
    a, c = -h2 + 2 * h2 * i / BANDS, -h2 + 2 * h2 * (i + 1) / BANDS
    bar.append(box(y, YELLOW if end > 4 or end % 2 else BLACK, a, -0.007, c, 0.007, 0.011, 0.023))
node("CANOPY_JETT", bar)
node("SIDE_PLATES", plates)
gl["buffers"][0]["byteLength"] = len(binc)

meta_path = GLB[:-4] + ".json"
meta = json.load(open(meta_path))
for name, prop, factor, offset, axis, rec in (
        ("DEFOG", "f16/ecs/defog", 2 * h, -h, U, {"mode": "slide", "min": 0.0, "max": 1.0, "step": 0.1, "wrap": False,
                                                  "modelled": 0.5}),
        ("CANOPY_JETT", "f16/canopy/jettison", JETT_PULL, 0.0, W, {"mode": "cycle", "min": 0.0, "max": 1.0, "step": 1.0,
                                                                  "wrap": False, "modelled": 0.0})):
    meta["animations"][name] = [{"prop": prop, "factor": factor, "offset": offset, "centre": [0.0, 0.0, 0.0],
                                 "axis": to_gl(axis).round(5).tolist(), "type": "translate"}]
    meta["controls"][name] = {"prop": prop, **rec}
js = json.dumps(gl, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
binc.extend(b"\0" * (-len(binc) % 4))
out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binc))
out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binc), 0x004E4942) + bytes(binc)
open(GLB, "wb").write(out)
open(meta_path, "w").write(json.dumps(meta, indent=1))
print("side_controls: DEFOG, CANOPY_JETT, SIDE_PLATES")
