# Makes a lever merged into the F-16 3D cockpit's body its own node, for a control FlightGear's model has no object of
# its own in tools/f16d/cockpit3d.py's CONTROLS (modern-iaf/docs/cockpit.md §5.1): the triangles of the body within a
# box (the lever's whole shape, nothing else) leave the body and become node <name> (identity: the body's frame), and
# <model>.json gets its turn about the lever's base. Run after each cockpit3d.py build:
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb HUD_MODE \
#       0.420,0.140,-3.332,0.430,0.160,-3.323 f16/avionics/hud-brt-switch 25 -25
# (the HUD remote control panel's DAY / AUTO BRT / NIGHT switch: 0 DAY 25° forward, 1 AUTO as modelled, 2 NIGHT 25°
# aft.) The same panel's DED DATA and DEPR RET switches (FlightGear turns the first by a script, the second not at all,
# so cockpit3d.py leaves both in the body; the top position, DED and STBY, is 2 and 35° forward, 1 as modelled, 0 OFF
# 35° aft; their boxes the FlightGear objects' bounds in the body's frame, 0.5 mm out):
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb deddata-switch \
#       0.4200,0.1444,-3.3667,0.4298,0.1635,-3.3598 f16/avionics/hud-ded -35 35
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb depr-ret-switch \
#       0.4469,0.1492,-3.3666,0.4576,0.1701,-3.3580 f16/avionics/hud-depr -35 35
# The left console's MANUAL TRIM panel's TRIM/AP DISC switch (cockpit3d.py PICK_SKIP leaves it in the body) and the FLT
# CONTROL panel's FLCS RESET switch (FlightGear has no animation for it); both swing across the console, as FlightGear
# turns its neighbours (its axis -x, the body's -z); their boxes FlightGear's objects mapped into the body's frame
# (the console's offsets, fitted on four of its split switches within 0.05 mm), 0.5 mm out:
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb SW_TRIM_DISC_50 \
#       -0.4099,0.1163,-2.8655,-0.4002,0.1352,-2.8586 f16/fcs/trim-ap-disc-switch 40 -20 0,0,-1
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb SW_FLCS-RESET \
#       -0.4523,0.1238,-2.8403,-0.4427,0.1427,-2.8334 f16/fcs/flcs-reset 40 -20 0,0,1
# (cockpit3d.py writes no `controls` record for these: add theirs to <model>.json `controls` again after a build,
# as w_vah-switch's with "modelled": 1.0, so the original game, which loads no control table, shows them at the middle.)
# The FLT CONTROL panel's MANUAL TF FLYUP switch (0 DISABLE, 1 ENABLE: the panel sheet's sides) and the ENG & JET START
# panel's ENG CONT switch with its guard (0 PRI forward, 1 SEC aft, guarded out of SEC: T.O. GR1F-16CJ-1 p. 1-37;
# FlightGear's eec-switch and eec-cover, the guard's hinge its own). Their last argument is a JSON record: "material"
# (only that material's triangles, where two parts' boxes overlap), "centre" (the turn's, else the base's) and
# "control" (the `controls` record, written too). All stand as modelled until the control table sets them:
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb SW_MAN_TF_FLYUP \
#       -0.4907,0.1310,-2.8315,-0.4824,0.1493,-2.8247 f16/fcs/man-tf-flyup 40 -20 0,0,-1 '{"control": {"mode": "cycle",
#       "min": 0, "max": 1, "step": 1, "wrap": true}}'
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb SW_ENG_CONT \
#       -0.4510,0.1407,-3.2761,-0.4398,0.1622,-3.2673 f16/engine/eng-cont -40 20 -0.98481,0.17365,0
#       '{"material": "ac_panels-MLU-left_console.png_9", "control": {"mode": "cycle", "min": 0, "max": 1, "step": 1,
#       "wrap": true, "guard": "f16/engine/eng-cont-cover", "safe": 0}}'
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb SW_ENG_CONT_COVER \
#       -0.4553,0.1402,-3.2851,-0.4371,0.1524,-3.2562 f16/engine/eng-cont-cover 40 0 0.98481,-0.17365,0
#       '{"material": "ac_panels-MLU-left_console.png_9_2s", "centre": [-0.4465, 0.1427, -3.2594], "control": {"mode":
#       "cycle", "min": 0, "max": 1, "step": 1, "wrap": true, "modelled": 0}}'
# The dark eyebrow legends, two parts that stand still (property "-"), so tools/f16d/legends.py's sharp sheet goes on
# them alone:
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb EYEBROW_UNLIT_RIGHT \
#       0.1965,0.5835,-3.6170,0.2622,0.6545,-3.5930 - 0 0 1,0,0 '{"material": "ac_instruments.png_0"}'
#   python3 -I tools/f16d/split_control.py shared/extra/models/cockpit3d/f16.glb EYEBROW_UNLIT_LEFT \
#       -0.2455,0.6005,-3.6080,-0.2125,0.6365,-3.5930 - 0 0 1,0,0 '{"material": "ac_instruments.png_0"}'
# Needs numpy.
import json
import struct
import sys

import numpy as np

GLB, NAME, BOX, PROP, FACTOR, OFFSET = sys.argv[1:7]
AXIS = sys.argv[7] if len(sys.argv) > 7 else ""  # x,y,z: FlightGear's own axis in the body's frame, if it has one
MORE = json.loads(sys.argv[8]) if len(sys.argv) > 8 else {}
lo, hi = np.array(BOX.split(","), float).reshape(2, 3)
data = open(GLB, "rb").read()
jn = struct.unpack("<I", data[12:16])[0]
gl = json.loads(data[20:20 + jn])
binc = bytearray(data[20 + jn + 8:])
if any(n.get("name") == NAME for n in gl["nodes"]):
    sys.exit(f"{NAME}: already split")
CT = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(i):
    a = gl["accessors"][i]
    v = gl["bufferViews"][a["bufferView"]]
    assert "byteStride" not in v, "interleaved accessor"
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(bytes(binc), CT[a["componentType"]], a["count"] * NC[a["type"]], off).reshape(a["count"], -1)


def append(arr, target, like=None):
    """A new accessor over `arr` at the BIN chunk's end (4-byte aligned); its type and min / max as `like`'s."""
    binc.extend(b"\0" * (-len(binc) % 4))
    gl["bufferViews"].append({"buffer": 0, "byteOffset": len(binc), "byteLength": arr.nbytes, "target": target})
    binc.extend(arr.tobytes())
    a = {"bufferView": len(gl["bufferViews"]) - 1, "count": len(arr),
         "componentType": {np.float32: 5126, np.uint16: 5123, np.uint32: 5125}[arr.dtype.type],
         "type": like["type"] if like else "SCALAR"}
    if like and "min" in like:
        a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
    gl["accessors"].append(a)
    return len(gl["accessors"]) - 1


body = next(n for n in gl["nodes"] if n.get("name") == "f16_cockpit3d_body")
prims = []
for p in gl["meshes"][body["mesh"]]["primitives"]:
    if gl["materials"][p["material"]]["name"] != MORE.get("material", gl["materials"][p["material"]]["name"]):
        continue
    pos = read(p["attributes"]["POSITION"])
    idx = read(p["indices"]).reshape(-1, 3)
    inside = np.all((pos >= lo) & (pos <= hi), axis=1)[idx].all(axis=1)
    if not inside.any():
        continue
    # The body keeps the rest, written over its own index view (the tail unused).
    keep = idx[~inside].ravel().astype(read(p["indices"]).dtype)
    a = gl["accessors"][p["indices"]]
    v = gl["bufferViews"][a["bufferView"]]
    off = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    binc[off:off + keep.nbytes] = keep.tobytes()
    a["count"] = len(keep)
    # The lever's own vertices (every attribute), its triangles renumbered.
    used, tri = np.unique(idx[inside].ravel(), return_inverse=True)
    attrs = {k: append(np.ascontiguousarray(read(i)[used]), 34962, gl["accessors"][i]) for k, i in p["attributes"].items()}
    prims.append({"attributes": attrs, "indices": append(tri.astype(np.uint16), 34963), "material": p["material"]})
    lever = read(p["attributes"]["POSITION"])[used]
if not prims:
    sys.exit(f"{NAME}: no triangles inside {BOX}")
gl["meshes"].append({"name": NAME, "primitives": prims})
gl["nodes"].append({"name": NAME, "mesh": len(gl["meshes"]) - 1})
root = next(n for n in gl["nodes"] if body is not n and gl["nodes"].index(body) in n.get("children", []))
root["children"].append(len(gl["nodes"]) - 1)
gl["buffers"][0]["byteLength"] = len(binc)
# The turn: about the lever's base (its lowest tenth's centre), the axis across the shaft and the console (x), so a
# positive angle swings the tip aft (+z).
lever = lever.astype(float)
base = lever[lever[:, 1] <= lever[:, 1].min() + 0.1 * np.ptp(lever[:, 1])].mean(0)
base = np.array(MORE.get("centre", base), float)
shaft = lever.mean(0) - base
axis = np.array(AXIS.split(","), float) if AXIS else np.cross(shaft, [0.0, 0.0, 1.0])
axis /= np.linalg.norm(axis)
meta_path = GLB[:-4] + ".json"
meta = json.load(open(meta_path))
if PROP != "-":
    meta["animations"][NAME] = [{"prop": PROP, "factor": float(FACTOR), "offset": float(OFFSET),
                                 "centre": base.round(5).tolist(), "axis": axis.round(5).tolist()}]
if "control" in MORE:
    meta["controls"][NAME] = {"prop": PROP, **MORE["control"]}
js = json.dumps(gl, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
binc.extend(b"\0" * (-len(binc) % 4))
out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binc))
out += struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binc), 0x004E4942) + bytes(binc)
open(GLB, "wb").write(out)
open(meta_path, "w").write(json.dumps(meta, indent=1))
print(f"{NAME}: {sum(len(read(p['indices'])) // 3 for p in prims)} triangles, base {base.round(4)}, axis {axis.round(3)}")
