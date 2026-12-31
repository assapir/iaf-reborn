# The Ra'am's own parts for Modern IAF's exterior (docs/f15i.md §7.1; modern-iaf/docs/research/f15i.md §6): the
# F-15E gear and the intake pods, modelled in Blender from the published dimensions and the reference photos of
# docs/f15i.md §7, and the points the game reads. Setup (iaf-sim models, crates/iaf-tools/src/raam.rs) puts them on the
# FlightGear F-15 it downloads and paints 69 Squadron's camouflage on it (raam_paint.rs); this script writes
#
#   crates/iaf-tools/data/raam/parts.glb      the gear legs (LdgF, LdgL, LdgR on their hinges) and the pods, with the
#                                             stations, eye, gun, wingtips and wheels' height as helpers
#   crates/iaf-tools/data/raam/aircraft.json  the descriptor's points, the landing light and the cockpit cut
#
#   blender -b --python tools/f15i/raam.py
#
# Coordinates: Blender's (x right, y forward, z up, metres); the converted F-15's origin (nose tip at y 10.13, the
# wheels' foot at z -2.28: assets/converted/planes/f15/aircraft.json "height"). The glTF export turns them into the
# game's (+Y up, nose -Z). The rest of the airframe below (body, wings, fins, canopy) is the shape the parts and points
# were placed on, checked on 232's side photo and the 2016 plan view.
import json
import math
import os
import sys

import bmesh
import numpy as np
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "plane"), os.path.join(HERE, "..", "stores")]
import kit  # noqa: E402
import store_paint  # noqa: E402
from hud import combiner  # noqa: E402

DATA = os.path.join(HERE, "..", "..", "crates", "iaf-tools", "data", "raam")

# --- the airframe's dimensions (TO 1F-15E-1 §I and the USAF fact sheet: length 63 ft 9 in = 19.43 m, span 42 ft
# 9.75 in = 13.05 m, height 18 ft 5.5 in = 5.63 m, wing area 608 sq ft = 56.5 m2, wheelbase 17 ft 9.5 in = 5.42 m,
# track 9 ft 0.25 in = 2.75 m; docs/f15i.md §1) -------------------------------------------------------------------
NOSE_Y = 10.13  # the converted F-15's radome tip
LENGTH = 19.43
GROUND = -2.28  # the wheels' foot (descriptor "height")
SPAN = 13.05
FIN_TOP = GROUND + 5.63  # 5.69 m on 232
MAIN_Y = -1.47  # main wheels' axle: 11.6 m behind the nose tip (232's side, docs/f15i.md §7)
NOSE_GEAR_Y = MAIN_Y + 5.18  # 6.42 m behind the nose tip on 232 (the published wheelbase 5.42 m with the strut's rake)
TRACK = 2.75
MAIN_R, MAIN_W = 0.457, 0.28  # F-15E main tyres 36 x 11 in (the E's larger wheels, docs/f15i.md §7)
NOSE_R, NOSE_W = 0.28, 0.19  # 22 x 7.75 in
# The crew's eyes: the helmets 4.65 m and 6.2 m behind the nose tip, 3.28 m over the ground on 232's side photo.
EYE_FRONT = Vector((0.0, 5.56, 0.97))
EYE_REAR = Vector((0.0, 4.01, 1.02))

# Heights below are measured on 232's left side (Hatzerim, 24 June 2013, at 64 px/m) as metres over the ground,
# written as z = height + GROUND. The fuselage: stations y -> (half-width, top, bottom, squareness); linear between.
BODY = [
    (NOSE_Y, 0.0, -0.60, -0.60, 2.0),
    (9.83, 0.14, -0.43, -0.75, 2.0),
    (9.13, 0.33, -0.16, -0.83, 2.1),
    (8.13, 0.50, 0.18, -0.88, 2.3),
    (7.13, 0.60, 0.42, -0.93, 2.6),
    (6.83, 0.62, 0.52, -0.94, 2.8),
    (6.0, 0.66, 0.58, -0.95, 3.0),
    (4.6, 0.68, 0.58, -0.95, 3.2),
    (3.4, 0.70, 0.60, -0.95, 3.4),
    (2.83, 0.72, 0.80, -0.95, 3.4),
    (2.0, 0.78, 0.74, -0.94, 3.6),
    (1.0, 0.80, 0.69, -0.94, 3.8),
    (-1.0, 0.82, 0.67, -0.94, 3.8),
    (-3.0, 0.80, 0.58, -0.94, 3.8),
    (-4.5, 0.72, 0.45, -0.90, 3.6),
    (-6.0, 0.55, 0.25, -0.80, 3.0),
    (-7.2, 0.32, 0.05, -0.66, 2.6),
    (-7.7, 0.12, -0.10, -0.56, 2.4),
]
# The intake trunks (each side): y -> (inner x, outer x, top, bottom).
INTAKE_LIP = (4.33, 3.13)  # the lip's top and bottom stations (5.8 m and 7.0 m from the nose tip): the face leans aft
INTAKE = [
    (4.33, 0.80, 1.64, 0.30, -0.85),
    (2.6, 0.79, 1.66, 0.36, -0.86),
    (1.0, 0.78, 1.68, 0.42, -0.88),
    (-0.5, 0.70, 1.68, 0.42, -0.90),
    (-2.0, 0.55, 1.64, 0.36, -0.90),
    (-3.4, 0.45, 1.58, 0.26, -0.80),
]
# The engine nacelles: centres x, z; y -> radius.
NACELLE_X, NACELLE_Z = 0.72, -0.40
NACELLE = [(-1.0, 0.58), (-3.0, 0.58), (-5.0, 0.56), (-6.4, 0.52), (-7.1, 0.49)]
NOZZLE = (-7.1, -7.85, 0.49, 0.42)  # y start, y exit (17.95 m from the nose tip on 232), radius at start and exit
# The tail booms (each side): y -> (inner x, outer x, top, bottom).
BOOM = [(-3.6, 1.25, 1.95, 0.20, -0.32), (-5.0, 1.30, 1.98, 0.20, -0.30), (-7.4, 1.38, 1.98, 0.18, -0.28),
        (-8.75, 1.50, 1.92, 0.10, -0.20)]
# Wing (each side): planform in (x, y) at the root and the tip; the raked tip clips the leading edge's corner.
WING_Z, WING_DIHEDRAL = 0.42, -1.0  # the root chord's plane, the anhedral (deg)
# Fitted on the 2016 plan view (Commons "F-15I.jpg", a homography on the nose, canopy, intakes and nozzles): the
# leading edge 45 deg from the intake's side, the clipped tip raking inboard from the leading edge's corner (the span)
# to the trailing edge's.
WING = {"root_x": 1.55, "root_le": 1.30, "root_te": -4.55, "tip_x": SPAN / 2, "tip_te": -5.20, "rake_x": 5.85,
        "t_root": 0.066, "t_tip": 0.03}
FLAP = (1.96, 3.72, 0.72)  # inboard x, outboard x, chord (m ahead of the trailing edge)
AILERON = (3.72, 5.32, 0.62)
# Stabilators (each side), the pivot at y -7.3.
STAB = {"root_x": 1.98, "root_le": -5.85, "root_te": -8.80, "tip_x": 4.30, "tip_le": -8.30, "tip_te": -9.28,
        "z": -0.16, "t": 0.045, "pivot_y": -7.30, "snag": 0.12}
# Fins (each side): on 232 the leading edge's root 14.74 m and its tip 16.7 m from the nose tip, the tip's chord 1.2 m.
FIN_X = 1.72
FIN = {"root_z": 0.18, "root_le": -4.61, "root_te": -7.62, "tip_le": -6.57, "tip_te": -7.77, "t": 0.05}
RUDDER = (0.25, 1.70, 0.62)  # bottom z, top z, chord
# The conformal fuel tanks (each side, against the intake and the boom below the wing): y -> (outer x, top, bottom).
CFT = [(2.9, 1.74, 0.20, -0.50), (2.4, 1.92, 0.28, -0.68), (1.4, 2.00, 0.30, -0.76), (-1.0, 2.02, 0.30, -0.78),
       (-3.2, 1.98, 0.30, -0.72), (-4.4, 1.92, 0.28, -0.55), (-4.95, 1.84, 0.22, -0.30)]
CFT_IN = 1.52  # the tank's inner face (against the intake trunk)
# The canopy: the windscreen from its base (3.3 m from the nose tip) to the front bow (4.1 m), the canopy from the bow
# to its aft end (7.3 m); its top 3.67 m over the ground.
WINDSCREEN = (6.83, 6.03)
CANOPY_AFT = 2.83
SILL_Z, SILL_W = 0.58, 0.58
CANOPY_TOP = 1.39


def to_linear(rgb255):
    """sRGB 0-255 -> linear 0-1."""
    c = np.array(rgb255, np.float32) / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def mat(name, rgb, metallic=0.0, roughness=0.6, alpha=None):
    """The material `name`, made once (both crew members share theirs: one surface each in the game)."""
    return bpy.data.materials.get(name) or kit.material(name, rgb, metallic=metallic, roughness=roughness, alpha=alpha)


def ring_mesh(name, rings, m, cap0=True, cap1=True, smooth=True):
    """A closed tube through `rings` (lists of points, equal counts), the ends capped."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    for r0, r1 in zip(vs, vs[1:]):
        for k in range(n):
            bm.faces.new((r0[k], r1[k], r1[(k + 1) % n], r0[(k + 1) % n]))
    if cap0:
        bm.faces.new(list(reversed(vs[0])))
    if cap1:
        bm.faces.new(vs[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = smooth
    return o


INTAKE_LIP_T = 0.045  # the lip's thickness, rounded over a half circle


def revolve(name, m, centre, axis, prof, n=16, smooth=True):
    """A body of revolution about `axis` (a unit Vector) through `centre`: prof [(t along the axis, radius)], in
    order; closed at both ends. Pods, probes, tyres and hubs."""
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    rings = []
    for t, r in prof:
        c = Vector(centre) + axis * t
        rings.append([tuple(c + (u * math.cos(a) + v * math.sin(a)) * max(r, 0.002))
                      for a in np.linspace(0, 2 * math.pi, n, False)])
    return ring_mesh(name, rings, m, smooth=smooth)


def rod(name, a, b, r, m, verts=10):
    """A round rod from a to b."""
    a, b = Vector(a), Vector(b)
    return revolve(name, m, a, b - a, ((0, r), ((b - a).length, r)), verts)


def store_pod(name, at):
    """The F-16s' pod `name` (its painted glb) with its axis' nose at `at`, in the paint's flat tones: setup reads one
    colour a surface."""
    paint = store_paint.PODS[name]
    doc, blob = store_paint.read_glb(os.path.join(HERE, "..", "..", "shared", "extra", "models", "stores", name + ".glb"))
    (prim,) = doc["meshes"][0]["primitives"]
    pos = store_paint.accessor(doc, blob, prim["attributes"]["POSITION"])
    idx = store_paint.accessor(doc, blob, prim["indices"]).reshape(-1, 3)
    pos = np.column_stack([pos[:, 0] - paint["axis"][0], pos[:, 2].min() - pos[:, 2], pos[:, 1] - paint["axis"][1]])
    me = bpy.data.meshes.new(name)
    me.from_pydata((pos + np.array(at)).tolist(), [], idx.tolist())
    for part in ("body", "head", "window"):
        # Seen from the side the Litening's windows are dark; the AN/AAQ-13's is amber (215).
        rgb = ((0.05, 0.055, 0.065) if name == "litening" else (0.62, 0.36, 0.14)) if part == "window" else paint[part]
        me.materials.append(mat(f"{name}_{part}", to_linear(np.array(rgb) * 255).tolist(), roughness=0.55))
    mid = pos[idx].mean(axis=1)
    if name == "litening":
        glass = [(-x, y, r) for x, y, r in store_paint.LITENING_WINDOWS]  # seen from ahead: the pod's right on the left
    else:
        x, y, w, _ = store_paint.LANTIRN_WINDOW
        glass = [(-x, y, w * 0.55)]
    for poly, (x, y, z) in zip(me.polygons, mid):
        # The AN/AAQ-13's radome is its nose below the FLIR's box.
        head = -y < paint["u"] and (name == "litening" or z < 0.15)
        window = poly.normal.y > 0.96 and any(math.hypot(x - gx, z - gz) < r for gx, gz, r in glass)
        poly.material_index = 2 if window else int(head)
        poly.use_smooth = True  # the glb's points are apart along its hard edges
    o = bpy.data.objects.new("pod_" + name, me)
    kit.scene().collection.objects.link(o)
    return o


def pods(grey):
    """The Ra'am's pods under the intakes (modern-iaf/docs/research/pods.md §4): the Litening left, the LANTIRN
    navigation pod (AN/AAQ-13) right, the F-16s' own models. Each hangs on a deep light grey pylon swept at its front,
    its nose under the intake's lip, as on 217 and 215 (docs/f15i.md §7.1)."""
    out = []
    lip, foot = 2.60, -0.72  # the intake's lower lip (y) and its underside there (z); it falls 0.06 m a metre aft
    for x, name, hang in ((-1.22, "litening", 0.34), (1.22, "lantirn", 0.22)):
        r = store_paint.PODS[name]["r"]
        axis = foot - 0.05 - hang - r if name == "litening" else foot - 0.05 - hang - 0.40  # below its mount
        low = axis + r * 0.8 if name == "litening" else axis + 0.38
        out.append(store_pod(name, (x, lip + 0.05, axis)))
        out.append(kit.loft(f"pylon_{name}", grey, [(x, lip - 1.08, low, 0.055, 0.42, 0.55),
                                                    (x, lip - 0.98, foot + 0.04, 0.055, 0.56, 0.62)], n=24, power=2.6))
    return out


def hud(frame_m, glass_m):
    """The HUD's combiner as the 3D cockpit's (hud.py: its frame, lower posts and glass), one object `hud` about the
    eye; setup puts it at the made model's eye on FlightGear's HUD glare shield (raam.rs HUD)."""
    parts = combiner(frame_m, glass_m, "hud_glass")
    kit.bake_transforms(solid(parts))
    return kit.join(parts, "hud")


def wing_point(x, s):
    """The wing's leading and trailing edge (x, y, z) at |x| on side s."""
    w = WING
    t = min(1.0, (x - w["root_x"]) / (w["rake_x"] - w["root_x"]))
    le = w["root_le"] - (x - w["root_x"]) * math.tan(math.radians(45))
    te = w["root_te"] + (w["tip_te"] - w["root_te"]) * t
    if x > w["rake_x"]:  # the clipped tip: the trailing edge's corner to the leading edge's
        le_tip = w["root_le"] - (w["tip_x"] - w["root_x"])
        te = w["tip_te"] + (le_tip - 0.05 - w["tip_te"]) * (x - w["rake_x"]) / (w["tip_x"] - w["rake_x"])
    z = WING_Z + (x - w["root_x"]) * math.tan(math.radians(WING_DIHEDRAL))
    return Vector((s * x, le, z)), Vector((s * x, te, z)), w["t_root"] + (w["t_tip"] - w["t_root"]) * t


def solid(objs):
    """Apply each object's modifiers (kit.box's bevel) before a join, which keeps only the first object's."""
    for o in objs:
        if o.modifiers:
            kit.deselect()
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.convert(target='MESH')
    return objs


def tyre(name, m, axle, r, w, n=32):
    """A tyre about the x axis: its rounded shoulders, the tread flat."""
    prof = [(-w / 2, 0.60 * r), (-w / 2, 0.80 * r), (-0.47 * w, 0.92 * r), (-0.38 * w, 0.985 * r), (-0.2 * w, r),
            (0.2 * w, r), (0.38 * w, 0.985 * r), (0.47 * w, 0.92 * r), (w / 2, 0.80 * r), (w / 2, 0.60 * r)]
    return revolve(name, m, axle, (1, 0, 0), prof, n)


def hub(name, m, axle, r, w, s, dark=None):
    """The wheel's hub: a dished disc with its rim, the axle's cap and, with `dark`, a ring of eight lightening holes
    on the tyre's outer side `s` (232's main wheels)."""
    prof = [(-w / 2 + 0.01, 0.02), (-w / 2 + 0.01, 0.6 * r), (-w / 2 + 0.03, 0.62 * r), (w / 2 - 0.03, 0.62 * r),
            (w / 2 - 0.01, 0.6 * r), (w / 2 - 0.01, 0.02)]
    parts = [revolve(name, m, axle, (1, 0, 0), prof, 24)]
    face = axle + Vector((s * (w / 2 - 0.005), 0, 0))
    parts.append(revolve(name + "_cap", m, face - Vector((s * 0.03, 0, 0)), (s, 0, 0),
                         ((0, 0.16 * r), (0.04, 0.16 * r), (0.05, 0.1 * r)), 12))
    parts.append(revolve(name + "_rim", m, face - Vector((s * 0.02, 0, 0)), (s, 0, 0),
                         ((0, 0.62 * r), (0.025, 0.62 * r), (0.025, 0.55 * r), (0, 0.55 * r)), 32))
    if dark is not None:
        for k in range(8):
            a = 2 * math.pi * (k + 0.5) / 8
            c = face + Vector((s * 0.002, 0.36 * r * math.cos(a), 0.36 * r * math.sin(a)))
            parts.append(revolve(f"{name}_hole{k}", dark, c - Vector((s * 0.01, 0, 0)), (s, 0, 0),
                                 ((0, 0.075 * r), (0.012, 0.075 * r)), 10))
    kit.bake_transforms(solid(parts))
    return kit.join(parts, name)


def gear(white, tyre_m, hub_m, chrome):
    """F-15E gear (the E's larger main wheels): oleo struts with their pistons, torque links and braces, the fork and
    lights of the nose leg, the strut doors; legs hinged at their tops on the x axis (TO 1F-15E-1's gear drawings,
    232's and 259's photos)."""
    parts = {}
    # Nose gear: one wheel in a fork, the strut leaning slightly forward, the drag brace aft, the lights on the strut.
    top = Vector((0, NOSE_GEAR_Y - 0.08, -0.92))
    axle = Vector((0, NOSE_GEAR_Y, GROUND + NOSE_R))
    knee = top + (axle + Vector((0, 0, 0.30)) - top) * 0.62
    piston_end = axle + Vector((0, 0, 0.30))
    leg = [rod("ldgf_cyl", top, knee, 0.068, white, 14), rod("ldgf_piston", knee, piston_end, 0.048, chrome, 12),
           rod("ldgf_brace", knee + (top - knee) * 0.3, Vector((0, NOSE_GEAR_Y - 0.62, -0.95)), 0.03, white),
           kit.box("ldgf_yoke", piston_end + Vector((0, 0, 0.01)), (NOSE_W + 0.08, 0.12, 0.06), white, bevel=0.01)]
    for k in (-1, 1):
        leg.append(kit.box(f"ldgf_fork{k}", axle + Vector((k * (NOSE_W / 2 + 0.03), 0, 0.15)), (0.025, 0.09, 0.32),
                           white, bevel=0.008))
    for k in (0, 1):  # torque link: two arms in a V ahead of the piston
        a = knee + Vector((0, 0.06, -0.02)) if k == 0 else piston_end + Vector((0, 0.06, 0.02))
        leg.append(rod(f"ldgf_torque{k}", a, (knee + piston_end) / 2 + Vector((0, 0.16, 0)), 0.018, white, 8))
    for k, dz in enumerate((0.0, 0.11)):  # the landing and taxi lights
        c = knee + Vector((0, 0.10, -0.05 - dz))
        leg.append(revolve(f"ldgf_lamp{k}", hub_m, c, (0, 1, 0), ((0, 0.045), (0.06, 0.05), (0.065, 0.04)), 12))
    leg += [tyre("ldgf_tyre", tyre_m, axle, NOSE_R, NOSE_W), hub("ldgf_hub", hub_m, axle, NOSE_R, NOSE_W, 1)]
    kit.bake_transforms(solid(leg))
    parts["LdgF"] = (kit.join(leg, "LdgF"), top, (1, 0, 0))
    for s, side in ((1, "R"), (-1, "L")):
        top = Vector((s * 1.18, MAIN_Y - 0.25, -0.86))
        axle = Vector((s * TRACK / 2, MAIN_Y, GROUND + MAIN_R))
        foot = Vector((s * (TRACK / 2 - MAIN_W / 2 - 0.07), MAIN_Y, axle.z + 0.06))
        knee = top + (foot + Vector((0, 0, 0.42)) - top) * 0.55
        piston_end = foot + Vector((0, 0, 0.12))
        leg = [rod(f"ldg{side}_cyl", top, knee, 0.088, white, 14), rod(f"ldg{side}_piston", knee, piston_end, 0.062,
                                                                       chrome, 12),
               kit.box(f"ldg{side}_axle", foot, (0.12, 0.2, 0.2), white, bevel=0.015),
               rod(f"ldg{side}_axlepin", foot, axle, 0.05, white, 10),
               rod(f"ldg{side}_brace", top + (knee - top) * 0.35, Vector((s * 0.72, MAIN_Y - 0.05, -0.80)), 0.035,
                   white),
               rod(f"ldg{side}_torque0", knee + Vector((0, 0.07, -0.04)), (knee + piston_end) / 2 + Vector((0, 0.2, 0)),
                   0.02, white, 8),
               rod(f"ldg{side}_torque1", piston_end + Vector((0, 0.07, 0.02)),
                   (knee + piston_end) / 2 + Vector((0, 0.2, 0)), 0.02, white, 8),
               tyre(f"ldg{side}_tyre", tyre_m, axle, MAIN_R, MAIN_W),
               hub(f"ldg{side}_hub", hub_m, axle, MAIN_R, MAIN_W, s, tyre_m)]
        # The strut's door, outboard of the leg.
        door = kit.box(f"ldg{side}_door", (top + knee) / 2 + Vector((s * 0.11, 0.0, 0)), (0.015, 0.42, 0.62), white,
                       bevel=0.006)
        leg.append(door)
        kit.bake_transforms(solid(leg))
        parts["Ldg" + side] = (kit.join(leg, "Ldg" + side), top, (s, 0, 0))
    # The doors that stand open with the gear down (LdgDr): the nose bay's two, each main bay's big outer door.
    doors = [kit.box("door_n_l", (-0.21, NOSE_GEAR_Y + 0.35, -1.13), (0.012, 1.0, 0.38), white, bevel=0.005),
             kit.box("door_n_r", (0.21, NOSE_GEAR_Y + 0.35, -1.13), (0.012, 1.0, 0.38), white, bevel=0.005)]
    for s in (1, -1):
        doors.append(kit.box(f"door_m_{s}", (s * 1.62, MAIN_Y + 0.25, -1.20), (0.014, 1.25, 0.62), white,
                             rot=(0, s * -12, 0), bevel=0.006))
    kit.bake_transforms(solid(doors))
    parts["LdgDr"] = (kit.join(doors, "LdgDr"), Vector((0, NOSE_GEAR_Y, -1.0)), None)
    return parts


# The points the game reads (docs/adding-a-plane.md §2.2), in the airframe's frame. Stations as reborn's F-15I maps
# them (docs/f15i.md §3): A / I the wing pylons' outer rails, B / H the wing pylons, C / G the CFTs' aft lower racks,
# D / F their forward ones, E the centreline; the gun in the right wing root (the M61A1's port over the intake).
def points():
    pts = {"Camera": EYE_FRONT, "height": (0, 0, GROUND), "StationGun": (1.25, 1.75, 0.50),
           "EndWingL": (-SPAN / 2, -4.2, WING_Z - 0.09), "EndWingR": (SPAN / 2, -4.2, WING_Z - 0.09),
           "StationE": (0, -0.4, -1.14), "StationCha": (1.0, -3.0, -0.92), "StationFla": (-1.0, -3.0, -0.92)}
    for s, inner, outer, fwd, aft in ((-1, "B", "A", "D", "C"), (1, "H", "I", "F", "G")):
        le, te, _ = wing_point(2.95, s)
        y = (le.y + te.y) / 2 + 0.25
        pts[inner] = (s * 2.95, y, WING_Z - 0.50)
        pts[outer] = (s * 3.12, y + 0.1, WING_Z - 0.42)
        pts[fwd] = (s * 1.80, 1.0, -0.92)
        pts[aft] = (s * 1.80, -2.2, -0.92)
    for side, s in (("L", -1), ("R", 1)):
        e = Vector((s * NACELLE_X, NOZZLE[1], NACELLE_Z))
        pts["Engine" + side] = e
        pts["Engine%s1" % side] = e + Vector((0, 0, NOZZLE[3] - 0.03))
    return {(k if len(k) > 1 else "Station" + k): Vector(v) for k, v in pts.items()}


def export_parts():
    """The gear legs, the pods on their pylons and the HUD's combiner (`hud`, about the eye) as parts.glb, each
    leg on its hinge, with the points."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    white = mat("gear_white", (0.78, 0.79, 0.78), roughness=0.5)
    tyre_m = mat("tyre", (0.05, 0.05, 0.05), roughness=0.9)
    hub_m = mat("hub", (0.55, 0.56, 0.56), metallic=0.4, roughness=0.5)
    chrome = mat("chrome", (0.75, 0.76, 0.78), metallic=1.0, roughness=0.2)
    legs = {k: v for k, v in gear(white, tyre_m, hub_m, chrome).items() if k != "LdgDr"}  # FlightGear's doors stay
    root = kit.join(pods(mat("pod_grey", to_linear((150, 155, 158)).tolist(), roughness=0.6)), "f15i")
    kit.bake_transforms([root])
    hud_obj = hud(mat("hud_frame", (0.026, 0.027, 0.030), roughness=0.38),
                  mat("hud_glass", (0.03, 0.04, 0.035), roughness=0.05, alpha=0.3))
    rig = kit.Rig(root, {**{k: v[0] for k, v in legs.items()}, "hud": hud_obj}, (0, 0, 0))
    for k, (o, pivot, axis) in legs.items():
        o.name = k
        rig.part(k, pivot, axis)
    rig.place_centre("hud")
    for k, v in points().items():
        rig.empty(k, v)
    os.makedirs(DATA, exist_ok=True)
    out = os.path.join(DATA, "parts.glb")
    tree = {root, *root.children_recursive}
    for o in kit.scene().objects:
        o.select_set(o in tree)
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_yup=True, use_selection=True,
                              export_apply=True)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in tree if o.type == 'MESH')
    print(f"F15I parts triangles {tris}")
    describe(os.path.join(DATA, "aircraft.json"))


def gl(v):
    """A point of ours in the glTF's frame (+Y up, nose -Z), rounded."""
    return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]


def describe(path):
    """The descriptor's own points (docs/adding-a-plane.md §2.3), the landing light and the cockpit cut; setup adds
    the parts, engines and model from the model it makes (raam.rs)."""
    pts = points()
    d = {
        "format": 1, "name": "f15i", "root": "f15i", "label": "F15I", "fm_section": "F-15", "type": 110, "types": [],
        "objects": [], "scale": 5.0, "eye": gl(EYE_FRONT), "eye_rear": gl(EYE_REAR), "height": GROUND,
        "gun": gl(pts["StationGun"]),
        "end_wing": {"left": gl(pts["EndWingL"]), "right": gl(pts["EndWingR"])},
        "stations": {k: gl(v) for k, v in sorted(pts.items()) if k.startswith("Station")},
        # The pylons' and the CFTs' bottoms, where a bomb's or a tank's lugs hang (stores.gd attach_point): the stations'
        # own points, set on the pylons' and racks' bottoms (Modern IAF's weapons.md §10).
        "lugs": {"Station" + c: gl(pts["Station" + c]) for c in "BCDEFGH"},
        # A wing pylon's two missile rails, 2A / 2B (8A / 8B), its outer one the station's point and its inner one as
        # far in (stores.gd place: two missiles on a station).
        "rails": {"Station" + c: [gl(pts["Station" + c]), gl(pts["Station" + c] + Vector((s * 0.34, 0, 0)))]
                  for c, s in (("A", 1), ("I", -1))},
        "landing_light": {"part": "LdgF", "at": [0.0, -0.55, -0.13]},
        # The cockpit view's own jet cut from this model (aircraft_model.gd cockpit_cut): the front cockpit's box round
        # the eye cleared for the 3D cockpit (tools/f15i/cockpit3d.py): out to the sills (SILL_W) and 4 cm more, down
        # to 6 cm under them, from the windscreen's base (WINDSCREEN) to behind the seat's head box.
        "cockpit_cut": {"half": round(SILL_W + 0.04, 3), "below": round(EYE_FRONT.z - SILL_Z + 0.06, 3),
                        "ahead": round(WINDSCREEN[0] - EYE_FRONT.y + 0.08, 3), "aft": 0.5,
                        "drop": ["pilot", "canopy", "LdgF", "LdgL", "LdgR", "LdgDr"]},
        "notes": {"types": "none: type 110 stays the converted F-15's (reborn); Modern IAF flies this folder by the "
                  "definition's plane key (modern-iaf/data/planes/f15i.json, PlayerAircraft.plane_for)",
                  "eye": "the front seat's eye on 232's side photo (raam.py EYE_FRONT); the rear seat's is pilotB's",
                  "canopy": "one piece, turning up about its aft end (hinge)",
                  "cockpit_cut": "the wings, intakes, rear cockpit and tails seen from the front seat: the front "
                  "crew, canopy and gear out, the front cockpit's box (m about the eye) left to the 3D cockpit"},
    }
    with open(path, "w") as f:
        json.dump(d, f, indent=1)
        f.write("\n")


if __name__ == "__main__":
    export_parts()
