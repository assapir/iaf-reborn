# The pilot's body seen from the 3D cockpits (Modern IAF; docs/cockpit.md "3D cockpit", modern-iaf/docs/cockpit.md
# §5.3): FlightGear's `Models/Pilots/pilot_internalview.ac` (github.com/NikolaiVChr/f16 at PIN, GPL-2.0-or-later;
# shared/extra/models/cockpit3d/SOURCES.md), the pilot without head and helmet, the right hand on the stick, the left on
# the throttle, the feet on the rudder pedals. One body for every jet: JETS holds each cockpit's grips, knees and pedals;
# the output's name (<model>_pilot.glb) picks the jet, and <model>.json beside it gives the eye and the model's scale.
# The body is posed in FlightGear's F-16 cockpit frame (FlightGear's model moved SHIFT aft, under a root at the
# original model's origin, as tools/f16d/cockpit3d.py places the cockpit), then carried eye to eye into the jet's
# cockpit, scaled about the eye as its model is, so the game hangs it beside <model>.glb as is. Its textures as JPEG,
# the suit's halved.
#
#   blender -b --python tools/f16d/pilot.py -- <FlightGear f16 checkout> \
#       <assets/converted/planes/f16/f16_h.gltf> shared/extra/models/cockpit3d/<f16|f35i>_pilot.glb
import json
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "plane"))
import kit  # noqa: E402
import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

FG, ORIG, OUT = sys.argv[sys.argv.index("--") + 1:][:3]
MODEL = os.path.basename(OUT).removesuffix("_pilot.glb")
PIN = "ef4f192f06243cf4061c2be794511db0576ac2f9"  # cockpit3d.py's
SHIFT = Vector((0.0, -1.05, 0.0))  # cockpit3d.py's
# FlightGear's F-16 eye (f16.json "eye", Godot's frame): the body's frame is carried from here to each jet's eye.
F16_EYE = Vector((-0.001, 0.8569, -3.054))
# Each jet's pose, in real metres about the eye (Godot's axes: x right, y up, -z forward). `knee`, `ankle`: the left
# leg's knee and ankle joints (the right leg's mirrored; None: FlightGear's); `leg_width`: the thighs' and shins'
# girth across against FlightGear's. `stick`, `throttle`: the right fist's centre on the side-stick's grip and the left
# glove's on the throttle's at its rest (None: the F-16's own moves below).
JETS = {
    # The F-16 (modern-iaf/docs/cockpit.md §5.3 "The legs"): the knees 3 cm lower, 2.5 cm further aft and 2 cm further
    # in than FlightGear's, so each knee ends under the MFDs' lower edge (at x 0.15 m: 0.45 m under the eye, 0.63 m
    # ahead) instead of running on into it; the feet stay on the pedals.
    "f16": {"knee": Vector((-0.14, -0.575, -0.545)), "ankle": None, "leg_width": 0.84,
            "stick": None, "throttle": None},
    # The F-35I (docs/f35i.md §4.1 "Eye position" 6: the knees 0.45 m ahead, behind the panel's bottom edge, the feet
    # on the pedals 0.90 m ahead, 0.79 m under the eye; tools/f35i/cockpit3d.py PEDAL_*): the knees either side of
    # the centre pedestal (PEDESTAL_HALF 0.075 m), the seat's firing handle between the thighs; the grips' centres
    # measured on f35i.glb's side_stick and throttle nodes (cockpit3d.py STICK, THROTTLE_XY).
    "f35i": {"knee": Vector((-0.155, -0.655, -0.45)), "ankle": Vector((-0.165, -0.76, -0.74)), "leg_width": 0.84,
             "stick": Vector((0.351, -0.43, -0.205)), "throttle": Vector((-0.355, -0.465, -0.31))},
}
JET = JETS[MODEL]
META = json.load(open(os.path.join(os.path.dirname(OUT), MODEL + ".json")))
EYE = Vector(META["eye"])
SCALE = float(META.get("scale", 1.0))  # the model against the real jet, about the eye (the F-35I's half size)

head = subprocess.run(["git", "-C", FG, "rev-parse", "HEAD"], capture_output=True, text=True).stdout.strip()
if head != PIN:
    raise SystemExit(f"FlightGear F-16 checkout at {head or '?'}, expected {PIN}")
bpy.ops.wm.read_factory_settings(use_empty=True)
g = json.load(open(ORIG))
n = g["nodes"][g["scenes"][0]["nodes"][0]]
t = n["matrix"][12:15] if "matrix" in n else n.get("translation", (0, 0, 0))
root_at = Vector((t[0], -t[2], t[1]))  # cockpit3d.py original_root
groups = {}
parts = kit.import_ac(os.path.join(FG, "Models/Pilots/pilot_internalview.ac"), prefix="pilot/", groups=groups)
# FlightGear's own meshes marked before the join: the arms (LL-arm: the left upper arm, forearm, wrist and glove;
# LR-armA: the right arm), which alone the throttle's and the stick's moves take, and the parts the poses below turn
# whole. Picked by place alone, the left arm's weights took the left knee too, so the leg moved with the throttle (the
# user, 2026-11-15: "moving the throttle change the left leg?").
PART = {"left_arm": "LL-arm", "right_arm": "LR-armA", "l_upper": "LL-arm1", "r_upper": "LR-arm1",
        "l_fore": "LL-arm2", "r_fore": "LR-arm2", "l_glove": "LL-glove", "r_glove": "LR-glove",
        "l_thigh": "LL-thigh", "l_shin": "LL-leg1", "l_boot": "LL-Boot",
        "r_thigh": "LR-tigh", "r_shin": "LR-leg1", "r_boot": "LR-Boot"}
for name, o in parts.items():
    for side, group in PART.items():
        if name in groups.get(group, [group]):
            o.vertex_groups.new(name=side).add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
body = kit.join(list(parts.values()), "pilot_body")
GI = {side: body.vertex_groups[side].index for side in PART}
LEFT_ARM, RIGHT_ARM = GI["left_arm"], GI["right_arm"]


def in_group(v, gi):
    return any(g.group == gi and g.weight > 0.0 for g in v.groups)


def members(side):
    return [v for v in body.data.vertices if in_group(v, GI[side])]


body.data.transform(Matrix.Translation(SHIFT - root_at))


def godot_of(co):
    w = co + root_at
    return Vector((w.x, w.z, -w.y))


def co_of(g):
    return Vector((g.x, -g.z, g.y)) - root_at


def smooth(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def centre(vs):
    return sum((godot_of(v.co) for v in vs), Vector()) / max(len(vs), 1)


def end(vs, toward):
    """The centre of the 15 % of `vs` (Godot's frame) furthest along `toward`: a part's end, where its joint is."""
    pts = [godot_of(v.co) for v in vs]
    d = [p.dot(toward) for p in pts]
    lo, hi = min(d), max(d)
    sel = [p for p, x in zip(pts, d) if x >= hi - 0.15 * (hi - lo)]
    return sum(sel, Vector()) / len(sel)


def turn_onto(a, b):
    """The least rotation taking direction `a` onto `b`."""
    return a.rotation_difference(b).to_matrix()


def two_bone(root, mid, tip, target):
    """The middle joint of the chain root-mid-tip with its tip at `target`: the bones' lengths kept, the bend on the
    side it was (the elbow's or the knee's pole)."""
    a, b = (mid - root).length, (tip - mid).length
    d = min((target - root).length, a + b - 1e-4)
    u = (target - root).normalized()
    pole = (mid - root) - u * (mid - root).dot(u)
    pole.normalize()
    x = (a * a - b * b + d * d) / (2.0 * d)
    return root + u * x + pole * math.sqrt(max(a * a - x * x, 0.0))


FWD = Vector((0.0, 0.0, -1.0))
UP = Vector((0.0, 1.0, 0.0))
# --- The legs (every jet; the user, 2026-12-03: "the legs seems a bit strange"). FlightGear's legs ran nearly straight
# from the hip to the pedals, the knees in the panel's lower edge, so from the eye two straight tubes ran on into the
# panel with no knee. Each leg's three parts turn whole: the thigh about the hip onto the knee, the shin from the knee
# onto the ankle (each stretched along itself to reach), the boot carried to the ankle unturned (it stays on its
# pedal); the thigh and shin narrowed across (`leg_width`) about their own lines first.
for s, sx in (("l", -1.0), ("r", 1.0)):
    thigh, shin, boot = members(s + "_thigh"), members(s + "_shin"), members(s + "_boot")
    hip = end(thigh, -FWD)
    knee = (end(thigh, FWD) + end(shin, -FWD)) / 2.0
    ankle = (end(shin, FWD) + end(boot, -FWD)) / 2.0
    mirror = Vector((-sx, 1.0, 1.0))  # the data's left leg to this side
    knee2 = F16_EYE + JET["knee"] * mirror if JET["knee"] is not None else knee
    ankle2 = F16_EYE + JET["ankle"] * mirror if JET["ankle"] is not None else ankle
    for vs, a, b, a2, b2 in ((thigh, hip, knee, hip, knee2), (shin, knee, ankle, knee2, ankle2)):
        axis = (b - a).normalized()
        rot = turn_onto(b - a, b2 - a2)
        stretch = (b2 - a2).length / (b - a).length
        axis2 = (b2 - a2).normalized()
        for v in vs:
            p = godot_of(v.co)
            q = a + axis * (p - a).dot(axis)
            p = Vector((q.x + (p.x - q.x) * JET["leg_width"], p.y, p.z))  # narrowed across, about the bone's line
            p = a2 + rot @ (p - a)
            v.co = co_of(p + axis2 * ((p - a2).dot(axis2) * (stretch - 1.0)))
    for v in boot:
        v.co = co_of(godot_of(v.co) + ankle2 - ankle)
    print(f"PILOT {s} leg: hip {hip}, knee {knee} -> {knee2}, ankle {ankle} -> {ankle2}")

# --- The arms.
if JET["throttle"] is None:  # the F-16's: FlightGear's pose fits its own cockpit, small moves onto its grips
    # The left glove on the throttle's grip (the Mac play test's finding 12). FlightGear posed it for its own grip
    # turned about 28° aft (the throttle near idle), 4 cm inboard of the grip and 3 cm over it. The forearm and glove
    # turn about the throttle's pivot to the grip's rest pose (the model's mid throttle) and move onto the grip, fading
    # in from the elbow (no turn) to the wrist (all of it). Shape keys `throttle_idle` / `throttle_full` turn them on by
    # the grip's travel either way (TRAVEL_DEG), so the glove follows the grip (cockpit3d.gd _pilot_throttle).
    # THR_PIVOT is f16.glb's THROTTLE node.
    THR_PIVOT = Vector((-0.491, 0.119, -3.239))
    REST_DEG = -28.0
    # The palm centred over the grip's head (2026-11-13: x −0.08 → −0.055, y −0.05 → −0.04; at −0.08 the glove lay
    # on the console outboard of the head).
    NUDGE = Vector((-0.055, -0.04, 0.045))
    TRAVEL_DEG = 40.0  # f16.json's THROTTLE: 40 − 80 · throttle

    def arm_weight(g):
        """The left forearm and glove: 0 at the elbow, 1 from the wrist on; faded out inboard (the thigh's edge, |x|
        ≤ 0.22 under y 0.23), below (the thigh) and above (the upper arm, y ≥ 0.45)."""
        return (smooth(-2.80, -3.10, g.z) * smooth(-0.17, -0.20, g.x) * smooth(0.21, 0.25, g.y)
                * (1.0 - smooth(0.40, 0.46, g.y)))

    def turn(g, deg):
        """`g` turned about the throttle's pivot, + aft (the grip toward idle), as Godot's Basis(X, deg)."""
        return THR_PIVOT + Matrix.Rotation(math.radians(deg), 3, "X") @ (g - THR_PIVOT)

    arm = [(v, arm_weight(godot_of(v.co)) if in_group(v, LEFT_ARM) else 0.0) for v in body.data.vertices]
    for v, w in arm:
        if w > 0.0:
            v.co = co_of(turn(godot_of(v.co), REST_DEG * w) + NUDGE * w)
    # The fingers and thumb closed around the head (the Mac check of 2026-11-13: FlightGear's glove spread its thumb
    # and index 3 cm inboard of the head, onto the MANUAL PITCH and UHF CHAN panel beside it). From the wrist
    # (GRIP_WRIST_Z) to the knuckles (GRIP_KNUCKLE_Z) whatever lies inboard of the head's middle (HEAD_X) moves toward
    # it by up to GRIP_NARROW of its offset, and the thumb's side drops GRIP_THUMB_DROP along the head's inboard face.
    # f16.glb's THROTTLE at rest: x −0.475 to −0.345, its head's top x −0.40 to −0.345, z −3.29 to −3.25, y 0.31.
    HEAD_X = -0.372
    GRIP_WRIST_Z, GRIP_KNUCKLE_Z = -3.22, -3.26
    GRIP_NARROW = 0.5
    GRIP_THUMB_DROP = 0.015
    for v, w in arm:
        g = godot_of(v.co)
        k = w * smooth(GRIP_WRIST_Z, GRIP_KNUCKLE_Z, g.z)
        if k > 0.0 and g.x > HEAD_X:
            thumb = smooth(-0.35, -0.32, g.x)
            v.co = co_of(Vector((HEAD_X + (g.x - HEAD_X) * (1.0 - GRIP_NARROW * k),
                                 g.y - GRIP_THUMB_DROP * k * thumb, g.z)))
    hand = [godot_of(v.co) for v, w in arm if w > 0.99]
    print("PILOT left glove centre", sum(hand, Vector()) / max(len(hand), 1), "vertices", len(hand))
    # The right glove on the side-stick's grip (the user, 2026-11-13: "hands still not on stick"). FlightGear's
    # cockpit leaves this pilot out (Models/Cockpit/Main/cockpit.xml has it commented out), so nothing posed it for
    # the current stick: its fist closed 9 cm ahead of the grip and 2 cm inboard. The forearm and glove move onto the
    # grip whole; the upper arm takes up the move, fading from the elbow (all of it) to the shoulder (none), and leans
    # back a little.
    STICK_NUDGE = Vector((0.018, -0.012, 0.09))

    def stick_arm_weight(g):
        """The right forearm and glove: 1 up to the elbow's height, faded out up the upper arm (y 0.40-0.58), inboard
        (the right thigh and knee, x ≤ 0.22) and aft (the torso, z ≥ -2.90)."""
        return smooth(0.22, 0.235, g.x) * smooth(-2.85, -2.95, g.z) * (1.0 - smooth(0.40, 0.58, g.y))

    right = 0
    for v in body.data.vertices:
        w = stick_arm_weight(godot_of(v.co)) if in_group(v, RIGHT_ARM) else 0.0
        if w > 0.0:
            v.co = co_of(godot_of(v.co) + STICK_NUDGE * w)
            right += 1
    print("PILOT right arm vertices moved", right)
    keys = {name: {v.index: co_of(turn(godot_of(v.co), deg * w)) for v, w in arm if w > 0.0}
            for name, deg in (("throttle_idle", TRAVEL_DEG), ("throttle_full", -TRAVEL_DEG))}
else:
    # A cockpit whose grips lie tens of cm from FlightGear's (the F-35I's stick 0.2 m further aft and 0.1 m higher,
    # its throttle 0.12 m further forward): each arm reaches its grip as a two-bone chain from the fixed shoulder. The
    # upper arm turns about the shoulder onto the solved elbow, the forearm, wrist and glove turn whole from the elbow
    # onto the wrist (nothing stretched); the wrist's target is corrected until the glove's centre sits on the grip's.
    def reach(s, target):
        """{vertex index: Blender position} of the arm `s` ("l", "r") with its glove's centre at `target` (Godot)."""
        upper = members(s + "_upper")
        ids = set(v.index for v in upper)
        fore = [v for v in members(("left" if s == "l" else "right") + "_arm") if v.index not in ids]
        glove = members(s + "_glove")
        shoulder = end(upper, UP)
        elbow = (end(upper, -UP) + end(members(s + "_fore"), -FWD)) / 2.0
        wrist = end(members(s + "_fore"), FWD)
        aim = target - (centre(glove) - wrist)
        for _ in range(8):
            elbow2 = two_bone(shoulder, elbow, wrist, aim)
            r1 = turn_onto(elbow - shoulder, elbow2 - shoulder)
            r2 = turn_onto(r1 @ (wrist - elbow), aim - elbow2) @ r1
            pos = {v.index: shoulder + r1 @ (godot_of(v.co) - shoulder) for v in upper}
            pos.update({v.index: elbow2 + r2 @ (godot_of(v.co) - elbow) for v in fore})
            got = sum((pos[v.index] for v in glove), Vector()) / len(glove)
            aim += target - got
        print(f"PILOT {s} arm: elbow {elbow} -> {elbow2}, glove {centre(glove)} -> {got} (grip {target})")
        return {i: co_of(p) for i, p in pos.items()}

    # The glove's shape keys at the throttle's slide ends (<model>.json's throttle: model metres along -z).
    slide = META["animations"]["throttle"][0]["table"]
    thr = F16_EYE + JET["throttle"]
    keys = {"throttle_idle": reach("l", thr + FWD * slide[0][1] / SCALE),
            "throttle_full": reach("l", thr + FWD * slide[-1][1] / SCALE)}
    for pos in (reach("r", F16_EYE + JET["stick"]), reach("l", thr)):
        for i, co in pos.items():
            body.data.vertices[i].co = co

body.shape_key_add(name="Basis", from_mix=False)
for name, moved in keys.items():
    key = body.shape_key_add(name=name, from_mix=False)
    for i, co in moved.items():
        key.data[i].co = co


def blender_of(g):
    return Vector((g.x, -g.z, g.y))


# Carried from FlightGear's F-16 eye to the jet's, scaled about it as the jet's model is.
body.data.transform(Matrix.Translation(blender_of(EYE) - root_at) @ Matrix.Scale(SCALE, 4)
                    @ Matrix.Translation(root_at - blender_of(F16_EYE)), shape_keys=True)
# Cloth and rubber, not FlightGear's 0.5 sheen; named for cockpit3d.gd's dim fill. Two-sided: some of the chest's and
# belly's single-sided faces face inward, and from the eye the tub's black floor showed through them.
for m in body.data.materials:
    m.name = "pilot_" + m.name
    m.use_backface_culling = False
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Roughness"].default_value = 0.85
# The suit's sheet (Tex_0008_1, 2048 x 4096) halved: the legs and arms are 0.4-1 m from the eye. The harness and vest
# sheet (Tex_0004_1, 2048 x 2048) kept whole: the vest's pads are 0.2 m under the eye.
for img in bpy.data.images:
    if img.size[1] > 2048:
        img.scale(img.size[0] // 2, img.size[1] // 2)
root = bpy.data.objects.new(MODEL + "_pilot", None)
kit.scene().collection.objects.link(root)
root.location = root_at
body.parent = root
for o in kit.scene().objects:
    o.select_set(o is root or o.parent is root)
# JPEG, not KTX2: at the vest's 8x magnification Basis Universal's 4 x 4 blocks (ETC1S and UASTC alike) showed as
# blotches of green and grey-blue the size of a thumb.
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, use_selection=True, export_apply=True,
                          export_morph=True, export_image_format='JPEG', export_image_quality=90)


def strip_icc(path):
    """The JPEGs in the GLB at `path` without their ICC profile (APP2): Blender 5.3 writes one that Godot's JPEG
    loader refuses (the glTF's images then fail to load)."""
    import struct
    d = open(path, "rb").read()
    jlen = struct.unpack("<I", d[12:16])[0]
    j = json.loads(d[20:20 + jlen])
    bin0 = 20 + jlen + 8
    views = [bytes(d[bin0 + v.get("byteOffset", 0):bin0 + v.get("byteOffset", 0) + v["byteLength"]])
             for v in j["bufferViews"]]
    for im in j.get("images", []):
        b, out, i = views[im["bufferView"]], bytearray(), 2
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
tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
print("PILOT", OUT, "triangles", tris, "bytes", os.path.getsize(OUT))
