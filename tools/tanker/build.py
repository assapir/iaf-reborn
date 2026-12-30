# Our own low-poly tanker models (no free one is on disk; modern-iaf/docs/research/air-refuelling.md §8.1): the
# KC-46A Gideon (a Boeing 767-2C) and the 707 Re'em (a 707-320C), from the published dimensions, each with its
# refuelling boom as separate nodes the sim moves (shared/ai/tanker.gd). Writes shared/extra/models/tanker/<type>.glb:
#
#   blender -b --factory-startup -P tools/tanker/build.py -- kc46 shared/extra/models/tanker/kc46.glb
#   blender -b --factory-startup -P tools/tanker/build.py -- reem shared/extra/models/tanker/reem.glb
#
# Blender frame: +Y forward (glTF and Godot -Z), +Z up, +X right; metres; the origin at about the wing's quarter
# chord, `z0` under the line the shape's tables measure from. Nodes: <type> (the fuselage), airframe (the rest that does
# not move), boom_pivot (the boom's hinge: its local -Y aft, the boom along it at zero elevation), boom (the fixed
# tube), boom_inner (the telescope at zero extension: tanker.gd moves it aft by the extension), nozzle (the tip, a
# marker), pdl_l / pdl_r (the pilot director lights' rows on the belly, markers: tanker.gd draws their lamps),
# tail_light (the white navigation light at the tail cone's tip, a marker: shared/terrain/night_lights.gd). The boom's
# figures match crates/iaf-ai/src/tanker.rs (KC46, REEM): the hinge `pivot` (forward, right, up), the nozzle at
# `boom_len` + the extension from the hinge.
# Dimensions (sources in modern-iaf/docs/research/air-refuelling.md §8.1 and shared/extra/models/tanker/SOURCES.md):
# KC-46A 50.5 m long, 47.6 m span, 15.9 m high, two engines; 707-320C 46.6 m long, 44.4 m span, 12.9 m high, four
# engines. The shapes between those, the paint and the markings are measured in photographs of the IAF's own aircraft;
# the KC-46A's boom, its fairing and its belly follow US Air Force photographs. All are reference only, listed in
# SOURCES.md.
import math
import os
import sys

import bmesh
import bpy
import mathutils
import numpy as np

KIND, OUT = sys.argv[sys.argv.index("--") + 1 : sys.argv.index("--") + 3]
FT = 0.3048
# Each type's shape is measured in photographs of the IAF's own aircraft: the cameras of several solved together with
# points of the aircraft, held to its published dimensions (SOURCES.md). `s` m aft of the nose's tip, `x` m to the side,
# `z` m above a line through the fuselage; the boom's hinge lands on `pivot`, so s 0 is y `nose` and z 0 is `z0`.
# fuse: s, half width, top, bottom.
# wing, stab: x, the leading edge's s and z, the trailing edge's s and z, the thickness to the chord.
# fin: z, the leading edge's s, the trailing edge's s, the thickness to the chord.
# fairing: the wing root's fairing under the fuselage: s, half width, top, bottom (from the photographs from below and
# from the side, by eye); its first and last rings lie inside the fuselage.
# engines: x, the inlet's s, z, and whether the right and the left pylon's front carry a compressor's fairing with its
# small round inlet (the Re'em's: three of the four, the left outer engine has none).
# nacelle, front to back: m aft of the inlet's lip, radius, how far its underside sags (the Re'em's fan ducts), the
# material of the skin behind (0 cowl, 1 bare metal, 2 dark, 3 the hot section's metal, 4 blow-in doors between strips
# of the cowl): the fan and its spinner, the inlet, the fan cowl, the dark ring facing aft where the fan's air leaves,
# the core.
# pylon: half its width, its outline's front and its aft end: m aft of the lip, m above the nacelle's middle.
TYPES = {
    "kc46": {  # two PW4062
        "nose": 20.6, "z0": 1.55,
        "pivot": (0.0, -20.6, -0.6), "boom_len": (57.5 - 21.0) * FT, "ext_max": 21.0 * FT,
        "grey": (147, 164, 186),  # sRGB: bluer than it reads, as the sim's warm bounce light takes blue off
        "boom": (147, 164, 186), "exhaust": (112, 98, 86),
        "fuse": [
            (0.0, 0.06, -0.62, -0.78), (0.12, 0.34, -0.36, -1.08), (0.4, 0.62, -0.1, -1.42), (1.1, 1.06, 0.36, -1.73),
            (1.9, 1.48, 1.0, -2.08), (2.8, 1.84, 1.54, -2.36), (4.5, 2.27, 2.14, -2.72), (7.0, 2.49, 2.45, -2.97),
            (10.0, 2.515, 2.48, -3.03), (34.0, 2.515, 2.48, -3.01), (37.7, 2.36, 2.45, -2.72), (41.2, 1.95, 2.36, -2.2),
            (43.6, 1.5, 2.05, -1.52), (45.6, 1.04, 1.67, -0.81), (47.4, 0.62, 1.29, -0.21), (48.9, 0.32, 0.88, 0.09),
            (49.1, 0.16, 0.7, 0.3),
        ],
        "wing": [
            (1.8, 14.3, -1.4, 26.7, -1.75, 0.11), (3.7, 17.3, -1.2, 26.8, -1.6, 0.12),
            (7.9, 20.2, -0.72, 27.0, -1.05, 0.11), (22.6, 30.15, 0.95, 32.4, 0.8, 0.09),
            (23.78, 31.6, 1.08, 32.5, 1.0, 0.05),
        ],
        "stab": [(0.6, 39.9, 0.1, 46.4, 0.3, 0.09), (9.0, 47.2, 1.42, 48.85, 1.5, 0.09),
                 (9.31, 48.0, 1.5, 48.87, 1.54, 0.05)],
        "fin": [(1.2, 36.8, 46.3, 0.07), (2.5, 37.5, 46.86, 0.08), (3.1, 39.4, 47.1, 0.1), (11.2, 47.85, 50.4, 0.09),
                (11.35, 48.2, 50.45, 0.05)],
        "fairing": [
            (12.6, 1.5, -1.7, -2.85), (14.2, 2.35, -1.0, -3.1), (17.0, 2.64, -0.62, -3.2), (22.0, 2.7, -0.55, -3.22),
            (26.5, 2.64, -0.62, -3.2), (29.2, 2.3, -1.0, -3.1), (31.2, 1.5, -1.7, -2.85),
        ],
        "engines": [(7.8, 15.9, -2.52, (False, False))],
        "nacelle": [
            (0.95, 0.02, 0, 2), (1.2, 0.26, 0, 2), (1.35, 1.12, 0, 0), (0.06, 1.12, 0, 1), (0.0, 1.21, 0, 1),
            (0.14, 1.31, 0, 0), (0.9, 1.38, 0, 0), (2.5, 1.37, 0, 0), (3.9, 1.2, 0, 2), (3.9, 0.95, 0, 1),
            (5.1, 0.68, 0, 3), (6.4, 0.54, 0, 2), (6.4, 0.5, 0, 2), (5.3, 0.46, 0, 2),
        ],
        "pylon": (0.2, [(1.3, 1.25), (2.7, 1.62)], [(7.6, 0.95), (6.2, 0.42), (5.0, 0.5), (3.7, 1.1)]),
        "tail_no": "301",
    },
    "reem": {  # four JT3D-7
        "nose": 19.0, "z0": 0.6,
        "pivot": (0.0, -19.0, -0.5), "boom_len": (47.0 - 18.0) * FT, "ext_max": 18.0 * FT,
        "grey": (226, 229, 231),  # sRGB: the white of the fuselage's upper half and the fin
        "belly": (188, 189, 187),  # the lower half, the wings, the tailplane: 0.67 of the white's light (No. 275)
        "cowl": (208, 207, 201),  # the nacelles and pylons
        "boom": (58, 61, 67), "exhaust": (128, 123, 118),
        "fuse": [
            (0.0, 0.05, -0.42, -0.58), (0.12, 0.26, -0.24, -0.76), (0.45, 0.5, 0.0, -1.08), (1.4, 0.95, 0.3, -1.68),
            (2.2, 1.24, 0.98, -1.93), (3.1, 1.48, 1.5, -2.08), (4.5, 1.7, 1.88, -2.24), (6.5, 1.86, 2.08, -2.32),
            (9.0, 1.88, 2.12, -2.32), (28.5, 1.88, 2.12, -2.22), (33.5, 1.79, 2.05, -1.7), (37.0, 1.46, 1.95, -0.87),
            (40.3, 0.98, 1.74, -0.22), (43.6, 0.46, 1.6, 0.42), (44.2, 0.2, 1.3, 0.74),
        ],
        "wing": [
            (1.3, 14.4, -1.42, 25.8, -1.5, 0.1), (3.2, 15.6, -1.18, 25.8, -1.4, 0.115),
            (9.7, 20.7, -0.3, 25.9, -0.85, 0.1),
            (21.6, 30.2, 1.8, 33.0, 1.55, 0.09), (22.2, 31.6, 1.9, 33.2, 1.65, 0.05),
        ],
        "stab": [(0.5, 39.2, 0.5, 44.1, 0.72, 0.1), (6.7, 44.0, 1.6, 46.45, 1.7, 0.08),
                     (6.97, 44.7, 1.67, 46.6, 1.75, 0.05)],
        "fin": [
            (1.3, 36.3, 43.2, 0.075), (2.35, 37.35, 43.45, 0.1), (8.95, 42.25, 44.77, 0.09), (9.08, 42.6, 44.7, 0.05),
        ],
        "fairing": [
            (13.2, 1.1, -1.3, -2.15), (14.6, 1.72, -0.95, -2.36), (17.5, 1.97, -0.75, -2.46),
            (22.5, 2.02, -0.65, -2.47), (26.2, 2.0, -0.6, -2.4), (28.4, 1.86, -0.72, -2.16),
            (30.2, 1.6, -0.92, -1.9), (31.8, 1.2, -1.05, -1.6),
        ],
        "engines": [(10.3, 16.9, -1.58, (True, True)), (16.2, 21.55, -0.62, (True, False))],
        "nacelle": [
            (0.42, 0.02, 0, 1), (0.6, 0.17, 0, 2), (0.75, 0.56, 0, 0), (0.0, 0.645, 0, 1), (0.1, 0.69, 0, 0),
            (0.18, 0.7, 0, 4),
            (0.46, 0.715, 0, 0), (1.72, 0.71, 0, 2), (1.72, 0.6, 0.05, 0), (3.95, 0.59, 0.05, 3), (4.75, 0.52, 0, 3),
            (5.55, 0.42, 0, 2), (5.55, 0.39, 0, 2), (4.7, 0.36, 0, 2),
        ],
        "pylon": (0.17, [(1.45, 0.66), (2.4, 0.98)], [(5.4, 0.62), (4.3, 0.45), (1.9, 0.5)]),
        "tail_no": "275",
    },
}
T = TYPES[KIND]


def smooth(table, step):
    """The table's rows and more between them, at most `step` m apart, on a monotone cubic through them (Fritsch and
    Carlson): the measured stations stay, the body bends between them."""
    a = np.array(table, float)
    s, v = a[:, 0], a[:, 1:]
    h = np.diff(s)[:, None]
    d = np.diff(v, axis=0) / h
    m = np.vstack([d[:1], np.where(d[:-1] * d[1:] > 0, 2 * d[:-1] * d[1:] / np.where(d[:-1] + d[1:] == 0, 1,
                                                                                      d[:-1] + d[1:]), 0), d[-1:]])
    out = [a[0]]
    for i in range(len(h)):
        n = math.ceil(h[i, 0] / step)
        for t in np.arange(1, n + 1) / n:
            p = ((1 + 2 * t) * (1 - t) ** 2 * v[i] + t * (1 - t) ** 2 * h[i] * m[i] + t * t * (3 - 2 * t) * v[i + 1]
                 + t * t * (t - 1) * h[i] * m[i + 1])
            out.append(np.concatenate([[s[i] + t * h[i, 0]], p]))
    return np.array(out)


T["fuse"] = [tuple(r) for r in smooth(T["fuse"], 1.9)]
HERE = os.path.dirname(os.path.abspath(__file__))
# sRGB, roughness, metallic.
PAINT = {
    "grey": (T["grey"], 0.5, 0.0),
    "skin": (T["grey"], 0.5, 0.0),
    "boom": (T["boom"], 0.5, 0.0),  # the boom's tube with its panel lines (boom_image)
    "rudder": ((72, 76, 84), 0.5, 0.0),  # the boom's ruddevators: dark grey (boom_outside_3)
    "dark": ((30, 32, 35), 0.4, 0.0),
    "metal": ((182, 184, 188), 0.3, 0.85),
    # The hot section's metal: the KC-46A's bronze-brown, the 707's bare.
    "exhaust": (T["exhaust"], *((0.35, 0.8) if KIND == "kc46" else (0.5, 0.35))),
    "nozzle": ((206, 208, 212), 0.42, 0.6),  # the nozzle's machined aluminium
    "collar": ((150, 178, 140), 0.5, 0.0),  # the nozzle assembly's pale green housing
    "ring": ((58, 64, 78), 0.4, 0.3),  # the dark blue-grey ring between the housing and the nozzle
    "black": ((18, 18, 18), 0.5, 0.0),
    "lamp": ((255, 250, 235), 0.3, 0.0),  # the boom's lights (emissive)
    "telescope": ((58, 62, 60), 0.45, 0.1),  # the boom's inner tube: dark, its range bands (telescope_image)
    "belly": (T.get("belly", T["grey"]), 0.5, 0.0),
    "cowl": (T.get("cowl", T["grey"]), 0.45, 0.1),
    "wing": (T["grey"], 0.5, 0.0),  # the wings, the tailplane and the fin (wing_image)
    "pod": (T["grey"], 0.5, 0.0),  # the KC-46A's fairing before the hinge (pod_image)
    "door": ((150, 150, 146), 0.5, 0.1),  # the nacelles' blow-in doors, in shade
    "badge": ((34, 104, 168), 0.5, 0.0),  # the squadron's badge: its blue disc
    "blue": ((22, 38, 128), 0.5, 0.0),  # the star's
    "white": ((235, 235, 232), 0.5, 0.0),  # the boom's lettering
}
# The fixed tube ends half a metre before boom_len: the telescope's half metre of tip shows at zero extension.
BOOM_LEN = T["boom_len"] - 0.5
INNER_LEN = T["ext_max"] + 1.0
NOZZLE_LEN = 1.78  # the nozzle assembly: its housing, the ring, the nozzle (boom_outside_3)
TELE_LEN = INNER_LEN + 0.3 - NOZZLE_LEN  # the telescope's tube, to the housing


def lin(c):
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in (v / 255.0 for v in c)]


MATS = {}
SKIN = (1024, 4096)  # px round the fuselage, along it: 1.5 cm and 1.2 cm a pixel on the KC-46A


def packed(name, rgb):
    """An image from an (h, w, 3) array (row 0 at v 0), packed into the .glb."""
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h)
    px = np.ones((h, w, 4), np.float32)
    px[:, :, :3] = rgb
    img.pixels = px.ravel()
    img.file_format = "PNG"
    img.pack()
    return img


def grid(w, h):
    return np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)


def mottle(shape, cells, amp, seed):
    """Paint that is not quite even: 1 +- `amp`, smooth between `cells` (down, across) random points."""
    g = np.random.default_rng(seed).uniform(-1, 1, (cells[0] + 1, cells[1] + 1))
    g[:, -1] = g[:, 0]  # it meets itself round the fuselage
    y, x = (np.linspace(0, c, k, endpoint=False, dtype=np.float32) for c, k in zip(cells, shape))
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = (np.float32(3) * f * f - np.float32(2) * f ** 3 for f in (y - yi, x - xi))
    g = g.astype(np.float32)
    low, high = (g[yi + k][:, xi] * (1 - fx) + g[yi + k][:, xi + 1] * fx for k in (0, 1))
    return 1 + amp * (low * (1 - fy)[:, None] + high * fy[:, None])


def outline(a, b, a0, a1, b0, b1, w=0.012):
    """A rectangle's outline, its lines 2 w wide."""
    return np.abs(np.maximum(np.abs(a - (a0 + a1) / 2) - (a1 - a0) / 2, np.abs(b - (b0 + b1) / 2) - (b1 - b0) / 2)) < w


def inside(a, b, a0, a1, b0, b1):
    return (a > a0) & (a < a1) & (b > b0) & (b < b1)


def rgb8(*c):
    return np.array(c, np.float32) / 255


def places(n=1):
    """The fuselage image's pixels, `n` x `n` samples each, as places on the aircraft: the turn round from the right
    (deg), s, x, z."""
    uu, vv = (g.astype(np.float32) for g in grid(SKIN[0] * n, SKIN[1] * n))
    st = np.array(T["fuse"])
    s = (1.0 - vv) * st[-1, 0]
    rx, top, bot = (np.interp(s, st[:, 0], st[:, k]).astype(np.float32) for k in (1, 2, 3))
    a = uu * 2 * math.pi
    return uu * 360.0, s, rx * np.cos(a), (top + bot) / 2 + (top - bot) / 2 * np.sin(a)


def kc46_skin_image():
    """The Gideon's fuselage on its lathe's UVs, from the photographs of No. 301 (SOURCES.md): one blue-grey, the
    radome's seam and faint panel lines; the flight deck's windows in white frames; the
    black marks on the head for the receptacle; the front doors outlined in black, the exits over the wing and the aft
    doors dashed; a window behind each front door; the belly's doors, black arcs, vents and lights' slots, and its
    yellow line."""
    deg, s, x, z = places(2)
    up, ax = np.sin(np.radians(deg)) > 0, np.abs(x)
    # One flat colour: the game's texture compression turns a faint shade or mottle into tinted blotches.
    rgb = np.broadcast_to(rgb8(*T["grey"]), (*s.shape, 3)).copy()
    line = np.abs(s - 0.85 - 0.1 * (z + 0.7)) < 0.02
    for at in np.arange(7.0, 48.0, 5.3):
        line |= np.abs(s - at) < 0.014
    for a in (5, 40, 140, 175, 215, 240, 300, 325):
        line |= (np.abs(deg - a) < 0.12) & (s > 4) & (s < 44)
    rgb[line] *= 0.86
    faint = np.zeros(s.shape, bool)
    for at in np.arange(4.35, 46.0, 1.77):  # the skin's joints between
        faint |= np.abs(s - at) < 0.009
    faint |= inside(s, np.abs(z - 1.3), 10, 34, -1, 0.01)
    rgb[faint] *= 0.95
    down = ~up
    rgb[down & (outline(s, ax, 5.2, 7.9, -0.42, 0.42) | ((ax < 0.01) & (s > 5.2) & (s < 7.9)))] *= 0.55  # nose gear
    # The belly between the wings: the bays' and the main gear's doors, their joints, two small vents with light rims,
    # the scoops at the wing's root.
    door = outline(s, ax, 14.9, 21.2, 0.34, 1.62) | outline(s, ax, 21.6, 26.4, 0.34, 2.3)
    door |= outline(s, ax, 23.6, 26.4, 1.25, 2.3, 0.008) | outline(s, ax, 27.0, 28.6, 1.2, 1.75, 0.008)
    door |= outline(s, ax, 33.9, 35.9, 0.0, 0.78, 0.008)  # the hatch ahead of the boom operator's cameras
    rgb[down & door] *= 0.55
    rgb[down & inside(s, ax, 17.0, 17.42, 0.42, 0.72)] = rgb8(205, 208, 210)
    rgb[down & inside(s, ax, 17.06, 17.36, 0.48, 0.66)] = rgb8(84, 92, 104)
    rgb[down & (np.abs(s - 14.35) < 0.22) & (np.abs(ax - 1.45) < 0.5 * (s - 14.1))] = rgb8(36, 40, 46)
    # Black arcs across the belly beside the cameras' fairing and the pod; the blisters' dark tips beside the fairing;
    # a window on its left with a red rim; the side cameras aft of it.
    for at, x0, x1 in ((28.9, 0.16, 1.0), (32.2, 0.62, 1.2), (36.45, 0.0, 1.15), (39.5, 0.8, 1.45), (42.4, 0.66, 1.4)):
        rgb[down & (np.abs(s - at + 0.12 * ax * ax) < 0.022) & (ax > x0) & (ax < x1)] = rgb8(30, 33, 38)
    for bx, bs in ((0.98, 38.0), (1.22, 38.25), (1.46, 38.5)):
        rgb[down & (np.hypot(ax - bx, (s - bs) * 0.6) < 0.05)] = rgb8(30, 33, 38)
    rgb[down & inside(s, x, 38.75, 39.2, -1.42, -1.02)] = rgb8(186, 88, 84)
    rgb[down & inside(s, x, 38.775, 39.175, -1.395, -1.045)] = rgb8(66, 76, 88)
    # The pilot director lights' slots, rimmed, and the small aerials between them.
    slot = np.hypot(ax - 0.8, np.clip(np.abs(s - 9.82) - 1.55, 0, None))
    rgb[down & (slot < 0.29)] = rgb8(196, 200, 202)
    rgb[down & (slot < 0.25)] = rgb8(34, 37, 43)
    for at in (8.6, 9.6, 10.7):
        rgb[down & (np.hypot(ax - 0.33, s - at) < 0.035)] = rgb8(222, 225, 226)
    # Small light plates, dark ports and an access panel on the sides.
    for at, zc, r in ((10.5, -0.62, 0.07), (12.0, 0.18, 0.07), (12.7, 0.34, 0.09), (29.7, -0.95, 0.07),
                      (31.6, -1.1, 0.08), (31.6, -1.5, 0.08), (31.0, -2.0, 0.07)):
        rgb[np.hypot(s - at, z - zc) < r] = rgb8(214, 218, 220)
    for at, zc, r in ((15.0, 0.3, 0.06), (26.0, 0.35, 0.06), (35.1, 0.36, 0.13), (17.2, 0.22, 0.1)):
        rgb[np.hypot(s - at, z - zc) < r] = rgb8(34, 38, 44)
    rgb[outline(s, z, 5.8, 6.8, -1.42, -1.02)] *= 0.55
    black, white = (rgb8(*c) for c in ((24, 27, 32), (225, 228, 228)))
    zone = up & (z > 0.3) & (z < 0.98) & (s < 2.95)  # the windows: a white band round the head, its panes
    rgb[zone & (s > 0.9)] = white
    post = ax + 0.15 * (z - 0.36)  # the windscreen's posts lean inward, the side windows' aft
    side = s - 0.5 * (z - 0.36)
    pane = ((ax > 0.05) & (post < 0.84)) | ((post > 0.91) & (side < 2.2)) | ((side > 2.28) & (s < 2.88))
    rgb[zone & (z > 0.36) & (z < 0.92) & pane] = black
    marks = (ax < 0.04) & (s > 3.05) & (s < 3.85)
    for at, half in ((3.1, 0.5), (3.3, 0.42), (3.5, 0.32), (3.7, 0.17)):
        marks |= (np.abs(s - at + 0.1 * ax) < 0.05) & (ax < half)
    rgb[marks & up & (z > 0.98)] = black
    dash = ((s + z) % 0.36) < 0.22
    for at, zc, hw, hh, on in ((5.75, 0.3, 0.54, 0.93, True), (20.15, 0.28, 0.31, 0.56, dash),
                               (37.0, 0.26, 0.55, 0.95, dash)):
        rgb[(np.abs(np.maximum(np.abs(s - at) - hw, np.abs(z - zc) - hh)) < 0.035) & on] = black
    for at, zc in ((7.92, 0.36), (20.15, 0.42)):
        rgb[(np.abs(s - at) < 0.11) & (np.abs(z - zc) < 0.17)] = black
    rgb[down & (ax < 0.12) & (s > 13.0) & (s < 36.3)] = rgb8(222, 170, 34)
    rgb[down & (ax < 0.12) & (np.abs(s - 23.2) < 0.32)] = rgb8(150, 160, 172)
    return packed("skin", rgb.reshape(SKIN[1], 2, SKIN[0], 2, 3).mean((1, 3)))


def reem_skin_image():
    """The Re'em's fuselage on its lathe's UVs, painted by the place on the aircraft (s aft of the nose, x, z), from the
    photographs (SOURCES.md): white above, grey below a line under the windows, rising to the tailplane; the black tip
    of the nose; the flight deck's windows; the cabin windows in their two groups; the doors and the exits over the wing
    outlined in yellow; on the belly the red stripe right of the middle and the two dark strips; faint panel lines."""
    deg, s, x, z = places(2)
    left, up, ax = x < 0, np.sin(np.radians(deg)) > 0, np.abs(x)
    down = ~up
    white, grey = (rgb8(*T[k]) for k in ("grey", "belly"))
    split = np.interp(s, (0.5, 2.7, 6.0, 25.0, 30.0, 35.0, 39.0, 44.2), (-0.35, -0.3, 0.0, 0.0, 0.2, 0.35, 0.68, 0.85))
    rgb = np.where((z < split)[:, :, None], grey, white)
    # The belly's wear between the wings and aft of them, oil run back along it, two lighter patches aft.
    run = mottle(s.shape, (9, 60), 1.0, 5) - 1
    worn = np.exp(-(((s - 22.5) / 6.5) ** 4)) * np.clip((-1.2 - z) / 0.9, 0, 1)
    rgb *= (1 - worn * (0.17 + 0.13 * run))[:, :, None]
    rgb[(outline(s, z, 37.9, 38.7, -0.2, 0.25, 0.01)) | (outline(s, z, 31.0, 31.7, -0.45, -0.05, 0.01))] *= 1.05
    line = np.zeros(s.shape, bool)
    for at in np.arange(5.9, 36.0, 5.1):
        line |= np.abs(s - at) < 0.013
    for a in (35, 65, 115, 145, 200, 215, 240, 300, 325, 340):
        line |= (np.abs(deg - a) < 0.15) & (s > 5) & (s < 42)
    line |= outline(s, ax, 3.5, 5.5, -0.4, 0.4) | (down & (ax < 0.01) & (s > 3.5) & (s < 5.5))
    line |= np.abs(s - 0.95) < 0.012  # the radome's seam
    rgb[line] *= 0.87
    faint = np.zeros(s.shape, bool)
    for at in np.arange(3.35, 43.0, 1.27):
        faint |= np.abs(s - at) < 0.008
    rgb[faint] *= 0.955
    # The main gear's doors and the panels round them, the keel's joints; the pale oval between the two dark strips.
    door = outline(s, ax, 20.4, 25.4, 0.12, 1.02) | outline(s, ax, 14.8, 20.0, 0.12, 0.8, 0.008)
    door |= outline(s, ax, 22.4, 25.4, 1.02, 1.6, 0.009) | outline(s, ax, 25.8, 27.6, 0.12, 0.8, 0.008)
    rgb[down & door] *= 0.55
    rgb[down & (inside(s, x, 21.3, 21.75, -0.4, -0.1) | inside(s, x, 24.2, 24.5, -0.75, -0.5))] = rgb8(62, 62, 60)
    oval = np.hypot(ax / 0.36, (s - 30.6) / 1.05)
    rgb[down & (oval < 1.07)] = rgb8(96, 96, 92)
    rgb[down & (oval < 1.0)] = rgb8(204, 203, 190)
    rgb[down & (np.abs(np.hypot(ax / 1.15, (s - 28.0) / 2.2) - 1) < 0.012) & (s < 28.0)] *= 0.6
    yellow, dark = np.array((232, 176, 40), float) / 255.0, np.array((24, 27, 32), float) / 255.0
    for lf, at, zc, hw, hh in ((1, 5.05, 0.6, 0.45, 0.95), (1, 36.3, 0.5, 0.45, 0.92), (0, 7.55, 0.2, 0.42, 0.64),
                               (0, 34.85, 0.17, 0.42, 0.62), (1, 18.3, 0.47, 0.27, 0.53), (0, 18.3, 0.47, 0.27, 0.53),
                               (1, 20.3, 0.47, 0.27, 0.53), (0, 20.3, 0.47, 0.27, 0.53)):
        d = np.maximum(np.abs(s - at) - hw, np.abs(z - zc) - hh)
        mine = left == bool(lf)
        rgb[mine & (np.abs(d) < 0.032)] = yellow
        if hh > 0.6:  # a door's window and handle
            rgb[mine & (np.hypot(s - at, z - zc - 0.45 * hh) < 0.07)] = dark
            rgb[mine & (np.abs(s - at) < 0.16) & (np.abs(z - zc) < 0.02)] *= 0.6
    for lf, groups in ((1, ((6.08, 24.0), (27.5, 35.2))), (0, ((9.1, 24.0), (27.5, 33.0)))):
        for s0, s1 in groups:
            rim = (np.abs((s - s0 + 0.254) % 0.508 - 0.254) < 0.15) & (np.abs(z - 0.56) < 0.205)
            rgb[rim & (left == bool(lf)) & (s > s0 - 0.2) & (s < s1 + 0.2)] = rgb8(200, 203, 205)
            pane = (np.abs((s - s0 + 0.254) % 0.508 - 0.254) < 0.115) & (np.abs(z - 0.56) < 0.17)
            rgb[pane & (left == bool(lf)) & (s > s0 - 0.2) & (s < s1 + 0.2)] = dark
    wind = up & (s > 1.45) & (s < 2.12) & (ax > 0.03) & (ax < 0.66) & (z > 0.36)  # the windshield's two panes
    wind |= up & (s > 1.62) & (s < 2.42) & (ax > 0.74) & (z > 0.36) & (z < 0.98 - 0.2 * (2.42 - s))
    wind |= up & (s > 2.52) & (s < 3.2) & (z > 0.4 + 0.35 * np.clip(s - 2.8, 0, 1)) & (z < 1.02)
    wind |= up & (s > 2.5) & (s < 2.78) & (ax > 0.32) & (ax < 0.7)  # the small ones above
    rgb[wind & (s < 3.3)] = dark
    rgb[s < 0.42] = np.array((22, 23, 26), float) / 255.0
    for lo, hi in ((286.5, 293.5), (246.0, 253.5)):
        rgb[(s > 28.6) & (s < 32.3) & (deg > lo) & (deg < hi)] = dark
    rgb[(s > 17.9) & (s < 26.0) & (np.abs(deg - 312.0) < 1.5)] = np.array((196, 44, 34), float) / 255.0
    return packed("skin", rgb.reshape(SKIN[1], 2, SKIN[0], 2, 3).mean((1, 3)))


# The wings', the tailplane's and the fin's image, in bands (v from, to): along u the span from the root's station to
# the tip's, along v the chord from the leading edge to the trailing one. Each side shares them.
BANDS = {"wing_top": (0.0, 0.33), "wing_low": (0.335, 0.665), "stab": (0.67, 0.83), "fin": (0.835, 1.0)}
WINGS = (2048, 2048)


def wing_image():
    """The flying surfaces' paint: the leading edge's metal, the slats', flaps', ailerons', spoilers', elevators' and
    rudder's outlines, the tanks' oval covers, the skin's joints; the Re'em's dark ailerons and the soot by its engines
    (SOURCES.md; the joints and the upper sides inferred)."""
    kc = KIND == "kc46"
    img = np.ones((WINGS[1], WINGS[0], 3), np.float32)
    for band, (v0, v1) in BANDS.items():
        r0, r1 = (round(v * WINGS[1]) for v in (v0, v1))
        table = T["fin" if band == "fin" else "stab" if band == "stab" else "wing"]
        xs = np.array([r[0] for r in table])
        s0, s1 = ([r[k] for r in table] for k in ((1, 2) if band == "fin" else (1, 3)))
        u, f = (g.astype(np.float32) for g in grid(WINGS[0] * 2, (r1 - r0) * 2))
        x = xs[0] + u * (xs[-1] - xs[0])
        chord = np.interp(x, xs, np.array(s1) - np.array(s0)).astype(np.float32)
        base = rgb8(*(T["grey"] if kc or band == "fin" else T["belly"]))
        a = np.broadcast_to(base, (*x.shape, 3)).copy()

        def along(at, x0, x1, w=0.012):  # a line at a share of the chord, w m each side of it
            return (np.abs(f - at) * chord < w) & (x > x0) & (x < x1)

        def across(at, f0, f1, w=0.012):
            return (np.abs(x - at) < w) & (f > f0) & (f < f1)

        line, faint = np.zeros(x.shape, bool), np.zeros(x.shape, bool)
        if band == "stab":
            tip = xs[-2]
            hinge = 0.66 if kc else 0.72
            line = along(hinge, 0, tip) | across(tip - 0.25, hinge, 1) | across(0.42 * tip, hinge, 1)
            faint = along(0.12, 0, 99) | along(0.4, 0, 99)
            for at in np.arange(1.6, tip, 1.5):
                faint |= across(at, 0.12, hinge)
        elif band == "fin":
            if kc:
                line = along(0.67, 2.6, 11.0) | across(2.6, 0.67, 1) | across(11.0, 0.2, 1) | across(10.6, 0.3, 1)
                for at in (6.9, 7.7, 8.5):  # the rudder's light dashes
                    a[along(0.7, at, at + 0.4, 0.03)] = rgb8(206, 210, 212)
            faint = along(0.14, 0, 99) | along(0.42, 0, 99)
            for at in np.arange(2.4, xs[-1], 1.4):
                faint |= across(at, 0.14, 0.64)
        else:
            low = band == "wing_low"
            flap, ail = (0.74, (17.3, 21.9)) if kc else (0.75, (16.7, 20.9))
            inner = (7.3, 8.8) if kc else (10.7, 12.9)
            line = along(flap, 0, ail[1]) | across(ail[0], flap, 1) | across(ail[1], flap, 1)
            line |= across(inner[0], flap, 1) | across(inner[1], flap, 1)
            line |= along(0.1, 3.0, xs[-2], 0.01)
            for at in (4.9, 7.3, 8.4, 11.3, 14.2, 17.1, 20.0) if kc else (4.6, 10.3, 13.2, 16.2, 19.0):
                line |= across(at, 0, 0.1)
            for at in (0.24, 0.42, 0.6):
                faint |= along(at, 0, 99)
            for at in np.arange(3.4, xs[-1], 1.55):
                faint |= across(at, 0.1, flap)
            if low:
                for at in np.arange(9.4, 21.5, 1.35) if kc else np.arange(17.2, 21.0, 0.78):  # the tanks' covers
                    oval = np.hypot((x - at) / 0.27, (f - (0.36 if kc else 0.4)) * chord / 0.16)
                    line |= np.abs(oval - 1) < 0.07
                a *= (1 - 0.13 * np.exp(-((x - xs[0]) / 2.2)))[:, :, None]  # shade by the fuselage
            else:  # the spoilers, two groups a side
                for x0, x1, n in ((3.6, 7.0, 2), (9.2, 16.6, 4)) if kc else ((4.2, 9.6, 2), (13.2, 16.4, 2)):
                    line |= along(flap - 0.11, x0, x1)
                    for at in np.linspace(x0, x1, n + 1):
                        line |= across(at, flap - 0.11, flap)
            if not kc and low:
                # Soot by the engines, inboard of each at the leading edge, thinning aft; grime toward the flaps.
                for at, k in ((8.9, 0.42), (14.4, 0.55)):
                    near = np.exp(-((x - at) / 1.15) ** 2 - ((f - 0.2) / 0.16) ** 2)
                    trail = 0.3 * np.exp(-((x - at) / 0.9) ** 2) * np.clip(f, 0, 1)
                    a *= (1 - k * near - 0.4 * trail)[:, :, None]
                a *= (1 - 0.1 * np.clip(mottle(x.shape, (4, 70), 1.0, 8) - 1, 0, 1) * f)[:, :, None]
                a[(f > flap + 0.02) & (inside(x, f, *ail, 0, 2) | inside(x, f, *inner, 0, 2))] = rgb8(44, 48, 56)
        a[faint] *= 0.94
        a[line] *= 0.66
        if kc:  # the leading edges' bare metal
            a[(f * chord < 0.2) & (x < xs[-1] - 0.3)] = rgb8(214, 217, 220)
        elif band != "fin":
            a[f * chord < 0.09] *= 1.06
        a = np.clip(a, 0, 1)
        img[r0:r1] = a.reshape(r1 - r0, 2, WINGS[0], 2, 3).mean((1, 3))
    return packed("wing", img)


def pod_image():
    """The KC-46A's fairing before the boom's hinge seen from below: u across it (1.8 m), v aft (s 36.8 to 41): the
    round camera in its dark panel, the white plate, the dark window behind them, the lamps' strip, the hinge's seal
    (a US Air Force photograph from below, SOURCES.md)."""
    n = 1024
    uu, vv = grid(n, n)
    x, s = (uu - 0.5) * 1.8, 36.8 + vv * 4.2
    ax = np.abs(x)
    rgb = np.broadcast_to(rgb8(*T["grey"]), (n, n, 3)).copy()
    rgb[(np.abs(s - 40.35) < 0.01) | (np.abs(ax - 0.3 - 0.06 * (40.4 - s)) < 0.007) & (s > 39.0) & (s < 40.35)] *= 0.6
    panel = (s > 37.25) & (s < 38.2) & (ax < 0.36 + 0.13 * (s - 37.25))
    rgb[panel] = rgb8(108, 110, 106)
    d = np.hypot(x, s - 37.62)
    rgb[d < 0.25] = rgb8(26, 27, 29)
    spokes = (np.abs(np.sin(8 * np.arctan2(x, s - 37.62))) < 0.3) & (d > 0.07) & (d < 0.17)
    rgb[spokes] = rgb8(116, 118, 116)
    rgb[(ax < 0.29) & (np.abs(s - 38.13 - 0.25 * x * x) < 0.05)] = rgb8(232, 234, 232)
    for at in (-0.18, 0.0, 0.18):
        rgb[(np.abs(x - at) < 0.055) & (np.abs(s - 38.36) < 0.05)] = rgb8(196, 200, 196)
    rgb[(s > 38.5) & (s < 38.88) & (ax < 0.36 + 0.35 * (s - 38.5))] = rgb8(24, 26, 29)
    rgb[(s > 38.66) & (s < 38.82) & (ax < 0.33)] = rgb8(92, 104, 112)
    rgb[inside(s, ax, 39.05, 40.15, -1, 0.095)] = rgb8(92, 100, 110)
    for at in (39.33, 39.86):
        rgb[(ax < 0.045) & (np.abs(s - at) < 0.18)] = rgb8(226, 230, 206)
    rgb[(np.abs(s - 40.62 + 0.35 * ax * ax) < 0.045)] = rgb8(24, 26, 29)
    return packed("pod", rgb)


def cowl_image():
    """The engines' cowls on the lathe's UVs: their joints, the split along the bottom with its latches, and on the
    Re'em the soot and streaks aft (No. 272's photograph). v runs from the lathe's first ring to its last."""
    n = 1024
    uu, vv = grid(n, n)
    d0, d1 = T["nacelle"][0][0], T["nacelle"][-1][0]
    d = d0 + vv * (d1 - d0)
    d = np.where(d > T["nacelle"][-2][0], d - (d1 - d0), d)  # the lip lies before the first ring: v below 0, wrapped
    rgb = np.broadcast_to(rgb8(*T.get("cowl", T["grey"])), (n, n, 3)).copy()
    line = np.abs(uu - 0.75) < 0.0016
    for at in (0.9, 2.45) if KIND == "kc46" else (0.46, 1.1, 2.3, 3.1):
        line |= np.abs(d - at) < 0.012
    for u in (0.12, 0.38, 0.62, 0.88):
        line |= (np.abs(uu - u) < 0.0014) & (d > (0.9 if KIND == "kc46" else 1.72))
    for at in np.arange(1.1, 3.8, 0.45):
        line |= (np.abs(uu - 0.75) < 0.006) & (np.abs(d - at) < 0.05)
    rgb[line] *= 0.6
    if KIND == "reem":
        aft = np.clip((d - 1.9) / 2.0, 0, 1)
        run = np.clip(mottle((n, n), (3, 34), 1.0, 11) - 0.7, 0, 1)
        rgb *= (1 - 0.3 * aft * run)[:, :, None]
    return packed("cowl", rgb)


def boom_image():
    """The boom's tube on its lathe's UVs (u round, v from the hinge to the end): its paint, a joint every 1.2 m, a
    seam along each rounded corner and access panels on its sides (boom_outside_3; places inferred)."""
    w, h = 128, 1024
    uu, vv = grid(w, h)
    along = vv * (BOOM_LEN + 0.9)
    line = np.zeros((h, w), bool)
    for yy in np.arange(1.6, BOOM_LEN, 1.2):
        line |= np.abs(along - yy) < 0.012
    for u in (0.125, 0.375, 0.625, 0.875):
        line |= np.abs(uu - u) < 0.6 / w
    for yy, l in ((2.2, 0.7), (4.4, 0.5), (6.6, 0.9), (BOOM_LEN - 0.4, 0.8)):
        for u in (0.0, 0.5, 1.0):
            inside = (along > yy - 0.01) & (along < yy + l + 0.01) & (np.abs(uu - u) < 0.065)
            edge = (np.abs(along - yy) < 0.012) | (np.abs(along - yy - l) < 0.012)
            edge |= np.abs(np.abs(uu - u) - 0.06) < 0.6 / w
            line |= inside & edge
    base = np.array(T["boom"], float) / 255.0
    rgb = np.broadcast_to(base, (h, w, 3)).copy()
    rgb[line] *= 0.82
    return packed("boom", rgb)


def telescope_image():
    """The telescope on its lathe's UVs (u round from the right, v from its inner end to the nozzle's housing): dark,
    and on each side the range bands toward the nozzle: from the housing pale yellow-green, orange, red, orange with
    black ticks, yellow and green ticks; a dark rail along each side's middle (boom_outside_3; the KC-46A's). The
    Re'em's: bare toward the nozzle, then red, yellow with black marks and green (SOURCES.md)."""
    w, h = 64, 1024
    uu, vv = grid(w, h)
    d = (1.0 - vv) * TELE_LEN  # m from the housing
    side = np.abs(np.sin(uu * 2 * math.pi)) < 0.8
    base = np.array(PAINT["telescope"][0], float) / 255.0
    rgb = np.broadcast_to(base, (h, w, 3)).copy()
    col = lambda c: np.array(c, float) / 255.0  # noqa: E731
    if KIND == "kc46":
        zones = ((0.0, 1.2, (196, 206, 120), False), (1.2, 1.8, (232, 118, 30), False),
                 (1.8, 2.8, (214, 58, 40), False), (2.8, 3.2, (232, 118, 30), True),
                 (3.2, 3.5, (236, 196, 40), True), (3.5, 3.8, (90, 170, 60), True))
        for d0, d1, c, ticks in zones:
            z = side & (d >= d0) & (d < d1)
            rgb[z] = col(c)
            if ticks:
                rgb[z & ((d % 0.08) < 0.025)] = 0.05
        rgb[np.abs(np.cos(uu * 2 * math.pi)) > 0.995] = 0.06  # the rails
    else:
        rgb[:] = col((128, 126, 122))  # bare metal, then red, yellow with black marks, green (No. 275's)
        rgb[(d >= 1.25) & (d < 2.05)] = col((226, 74, 40))
        rgb[(d >= 2.05) & (d < 2.65)] = col((236, 196, 40))
        rgb[(d >= 2.05) & (d < 2.65) & (((d + 0.1 * np.sin(uu * 2 * math.pi)) % 0.16) < 0.04)] = 0.05
        rgb[(d >= 2.65) & (d < 2.95)] = col((70, 160, 60))
    return packed("telescope", rgb)


IMAGES = {"skin": reem_skin_image if KIND == "reem" else kc46_skin_image, "boom": boom_image,
          "telescope": telescope_image, "wing": wing_image, "pod": pod_image, "cowl": cowl_image}


def material(name):
    if name in MATS:
        return MATS[name]
    rgb, rough, metal = PAINT[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*lin(rgb), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if name in IMAGES:  # a painted image on the lathe's UVs
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = IMAGES[name]()
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if name == "lamp":
        bsdf.inputs["Emission Color"].default_value = (*lin(rgb), 1.0)
        bsdf.inputs["Emission Strength"].default_value = 1.5
    MATS[name] = m
    return m


def obj(name, bm, mats, parent=None, loc=(0, 0, 0)):
    """A mesh object; `mats` one material name, or a list the faces' material_index picks from."""
    me = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for m in [mats] if isinstance(mats, str) else mats:
        me.materials.append(material(m))
    for p in me.polygons:
        p.use_smooth = me.materials[p.material_index].name != "rudder"
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = loc
    return o


def empty(name, parent, loc):
    o = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(o)
    o.parent = parent
    o.location = loc
    return o


def lathe(bm, stations, n=24, mats=None, caps=None, sq=2.0, vspan=None):
    """Rings along Y: (y, rx, rz, zc) each; the ends closed. `mats`: each segment's material index; `caps` the first
    and the last ring's (else the end segments'). `sq`: the section's superellipse exponent (2 an ellipse, 4 a
    rounded square). `vspan`: the length v runs 0 to 1 over (else the first ring to the last)."""
    e = 2.0 / sq

    def round_(c):
        return math.copysign(abs(c) ** e, c)

    rings = []
    for y, rx, rz, zc in stations:
        rings.append([bm.verts.new((rx * round_(math.cos(a)), y, zc + rz * round_(math.sin(a)))) for a in
                      (2 * math.pi * j / n for j in range(n))])
    uv = bm.loops.layers.uv.verify()  # u round from the right side (0.25 the top), v along from the first ring
    y0, y1 = stations[0][0], stations[-1][0]
    if vspan is not None:
        y1 = y0 + vspan
    for i, (a, b) in enumerate(zip(rings, rings[1:])):
        for j in range(n):
            f = bm.faces.new((a[j], a[(j + 1) % n], b[(j + 1) % n], b[j]))
            f.material_index = mats[i] if mats else 0
            for loop, (jj, k) in zip(f.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                loop[uv].uv = (jj / n, (stations[k][0] - y0) / (y1 - y0))
    caps = caps or ((mats[0], mats[-1]) if mats else (0, 0))
    bm.faces.new(rings[0][::-1]).material_index = caps[0]
    bm.faces.new(rings[-1]).material_index = caps[1]


def plate(bm, root, tip, t_root, t_tip, axis="x"):
    """A tapered slab: root / tip = ((x, y_le, z), chord). axis x: a wing (span along x); z: a fin (span up)."""
    vs = []
    for (p, c), t in ((root, t_root), (tip, t_tip)):
        x, y, z = p
        for yy, off in ((y, 0.0), (y - 0.3 * c, t * c / 2), (y - c, 0.0), (y - 0.3 * c, -t * c / 2)):
            vs.append(bm.verts.new((x + off, yy, z) if axis == "z" else (x, yy, z + off)))
    for j in range(4):
        bm.faces.new((vs[j], vs[(j + 1) % 4], vs[4 + (j + 1) % 4], vs[4 + j]))
    bm.faces.new(vs[0:4][::-1])
    bm.faces.new(vs[4:8])


bpy.ops.wm.read_factory_settings(use_empty=True)

nose, Z0 = T["nose"], T["z0"]
FUSE = [(nose - s, w, (t - b) / 2, (t + b) / 2 + Z0) for s, w, t, b in reversed(T["fuse"])]
bm = bmesh.new()
lathe(bm, FUSE, 40)
body = obj(KIND, bm, "skin")


def section(y):
    """The fuselage's (rx, rz, zc) at `y`, between its stations."""
    for (y0, *a), (y1, *b) in zip(FUSE, FUSE[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0)
            return [u + (v - u) * t for u, v in zip(a, b)]
    return FUSE[-1][1:] if y > nose else FUSE[0][1:]


# The flying surfaces' section: its points' shares of the chord, front to back, and half the thickness there (the NACA
# four-digit series' form, 0.5 at its thickest).
CHORD = np.array((0.0, 0.007, 0.03, 0.09, 0.2, 0.36, 0.56, 0.78, 1.0))
HALF = 5 * (0.2969 * np.sqrt(CHORD) - 0.126 * CHORD - 0.3516 * CHORD**2 + 0.2843 * CHORD**3 - 0.1036 * CHORD**4)


def flight_surface(name, stations, bands, vertical=False):
    """A wing, a tailplane half or the fin lofted through `stations`: (x, the leading edge's s and z, the trailing
    edge's s and z, thickness to chord); vertical: x is the height and the z's the sideways place.
    `bands`: the image's band (BANDS) of its upper and its lower side."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.verify()
    a = np.array(stations, float)
    span = lambda x: (x - a[0, 0]) / (a[-1, 0] - a[0, 0])  # noqa: E731
    full = [a[0]]
    for p, q in zip(a, a[1:]):  # shorter pieces, so that the image follows the chord's taper
        n = math.ceil(abs(q[0] - p[0]) / 2.0)
        full += [p + (q - p) * k / n for k in range(1, n + 1)]
    pts = [(f, h) for f, h in zip(CHORD, HALF)] + [(f, -h) for f, h in zip(CHORD[-2:0:-1], HALF[-2:0:-1])]
    m = len(CHORD) - 1
    rings = []
    for x, s0, z0, s1, z1, t in full:
        ring = []
        for f, up in pts:
            y, z = nose - s0 - f * (s1 - s0), z0 + f * (z1 - z0) + up * t * (s1 - s0)
            ring.append(bm.verts.new((z, y, x + Z0) if vertical else (x, y, z + Z0)))
        rings.append(ring)
    k = len(pts)
    for (r0, r1), (s0, s1) in zip(zip(rings, rings[1:]), zip(full, full[1:])):
        for j in range(k):
            f = bm.faces.new((r0[j], r0[(j + 1) % k], r1[(j + 1) % k], r1[j]))
            v0, v1 = BANDS[bands[int(j >= m)]]
            # A mipmap's reach inside the band's edges.
            for loop, (jj, st) in zip(f.loops, ((j, s0), (j + 1, s0), (j + 1, s1), (j, s1))):
                loop[uv].uv = (0.004 + 0.992 * span(st[0]), v0 + (v1 - v0) * (0.012 + 0.976 * pts[jj % k][0]))
    for ring, st in ((rings[0][::-1], full[0]), (rings[-1], full[-1])):
        f = bm.faces.new(ring)
        for loop in f.loops:
            loop[uv].uv = (0.004 + 0.992 * span(st[0]), sum(BANDS[bands[0]]) / 2)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return sharp(obj(name, bm, "wing", body))


def root_fairing():
    """The wing root's fairing under the fuselage, on the fuselage's image by the angle round it."""
    rows = smooth(T["fairing"], 0.9)[::-1]
    bm = bmesh.new()
    lathe(bm, [(nose - s, w, (t - b) / 2, (t + b) / 2 + Z0) for s, w, t, b in rows], 36, sq=2.35)
    uv = bm.loops.layers.uv.verify()
    length = T["fuse"][-1][0]
    for f in bm.faces:
        for loop in f.loops:
            x, y, z = loop.vert.co
            rx, rz, zc = section(y)
            u = math.atan2((z - zc) / rz, x / rx) / (2 * math.pi) % 1.0
            loop[uv].uv = (u, 1.0 - (nose - y) / length)
        us = [loop[uv].uv.x for loop in f.loops]
        if max(us) - min(us) > 0.5:  # a face across the image's seam
            for loop in f.loops:
                if loop[uv].uv.x < 0.5:
                    loop[uv].uv.x += 1.0
    sharp(obj("root_fairing", bm, "skin", body), 60)


def sharp(o, deg=35):
    """Smooth shading, but edges sharper than `deg` stay edges."""
    o.data.set_sharp_from_angle(angle=math.radians(deg))
    return o


def rod(bm, a, b, r0, r1, n=6, k=0):
    """A thin tapered rod from a to b."""
    a, b = mathutils.Vector(a), mathutils.Vector(b)
    q = (b - a).to_track_quat("Z", "Y")
    ends = [[bm.verts.new(p + q @ mathutils.Vector((r * math.cos(t), r * math.sin(t), 0)))
             for t in (2 * math.pi * j / n for j in range(n))] for p, r in ((a, r0), (b, r1))]
    for j in range(n):
        bm.faces.new((ends[0][j], ends[0][(j + 1) % n], ends[1][(j + 1) % n], ends[1][j])).material_index = k
    bm.faces.new(ends[0][::-1]).material_index = k
    bm.faces.new(ends[1]).material_index = k


def lettering(name, text, size, mat, place, parent):
    """Flat text, centred, each of its points (u along the line, v up from its middle) put by `place`(u, v)."""
    bpy.ops.object.text_add()
    t = bpy.context.object
    t.data.body, t.data.size = text, size
    t.data.align_x, t.data.align_y = "CENTER", "CENTER"
    t.data.resolution_u = 2
    bpy.ops.object.convert(target="MESH")
    for v in t.data.vertices:
        v.co = place(v.co.x, v.co.y)
    t.name = name
    t.data.materials.append(material(mat))
    t.parent = parent


def on_side(side, s, z, out=0.02):
    """The point of the fuselage's skin `s` aft of the nose at height `z`, on the right (1) or the left (-1)."""
    rx, rz, zc = section(nose - s)
    q = max(1.0 - ((z + Z0 - zc) / rz) ** 2, 0.0)
    return (side * (rx * math.sqrt(q) + out), nose - s, z + Z0)


def star(bm, side, s, z, r):
    """The air force's mark: a solid blue star on a white disc, on the fuselage's side."""
    def ring(n, r, out, k, turn):
        c = [bm.verts.new(on_side(side, s - side * r * math.cos(a), z + r * math.sin(a), out)) for a in
             (turn + 2 * math.pi * j / n for j in range(n))]
        bm.faces.new(c).material_index = k

    ring(16, r, 0.02, 0, 0.0)
    ring(3, 0.8 * r, 0.03, 1, math.pi / 2)
    ring(3, 0.8 * r, 0.03, 1, -math.pi / 2)


def nacelle(name, x, s, z, side):
    """One engine in its nacelle."""
    bm = bmesh.new()
    mats = [k for *_, k in T["nacelle"][:-1]]
    n = 32 if KIND == "kc46" else 24
    lathe(bm, [(-d, r, r + sag, -sag) for d, r, sag, _ in T["nacelle"]], n, [k % 4 for k in mats],
          (1, T["nacelle"][-1][3]))
    bm.faces.ensure_lookup_table()
    for j in range(n if 4 in mats else 0):  # the blow-in doors: every other face of their ring
        bm.faces[n * mats.index(4) + j].material_index = 4 if j % 2 else 0
    sharp(obj(name, bm, ["cowl", "metal", "dark", "exhaust", "door"], body, (side * x, nose - s, z + Z0)))
    if KIND == "kc46":  # the strake on the cowl's inner shoulder
        bm = bmesh.new()
        a = math.radians(48)
        c, h = np.array((-side * math.cos(a), math.sin(a))), z + Z0
        for w in (0.012, -0.012):
            q = [(1.33, 1.5), (1.72, 2.0), (1.72, 2.55), (1.33, 2.75)]
            bm.faces.new([bm.verts.new((side * x + r * c[0] + w * c[1], nose - s - d, h + r * c[1] - w * c[0]))
                          for r, d in (q if w > 0 else q[::-1])])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        obj("strake", bm, "grey", body)


def pylon(name, x, s, z, side, fairing):
    """The pylon: a thin slab from the nacelle's top to the wing's leading edge and back under the wing. With `fairing`,
    its front carries the cabin air compressor's rounded housing out over the fan cowl, open in front."""
    le, zle = (np.interp(x, [w[0] for w in T["wing"]], [w[k] for w in T["wing"]]) for k in (1, 2))
    at = le - s  # the leading edge, m aft of the inlet
    up = zle - z
    half, front, aft = T["pylon"]
    if fairing:
        front = [(0.75, 0.68), (1.3, 1.02)]
    outline = front + [(at - 0.1, up + 0.12), (at + 0.9, up + 0.1), (at + 3.2, up - 0.35)] + aft
    bm = bmesh.new()
    sides = [[bm.verts.new((side * x + w, nose - s - d, z + h + Z0)) for d, h in outline] for w in (-half, half)]
    n = len(outline)
    for j in range(n):
        bm.faces.new((sides[0][j], sides[0][(j + 1) % n], sides[1][(j + 1) % n], sides[1][j]))
    bm.faces.new(sides[0][::-1])
    bm.faces.new(sides[1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if fairing:
        lathe(bm, [(-0.55, 0.1, 0.09, 0), (-0.32, 0.13, 0.12, 0), (-0.8, 0.24, 0.25, 0.02), (-1.6, 0.27, 0.3, 0.1),
                   (-2.6, 0.2, 0.28, 0.2), (-3.6, 0.1, 0.16, 0.3)], 8, [1, 0, 0, 0, 0], (1, 0))
        bm.verts.ensure_lookup_table()
        for v in bm.verts[2 * n:]:
            v.co += mathutils.Vector((side * x, nose - s, z + 0.8 + Z0))
    sharp(obj(name, bm, ["cowl", "dark"], body))


def airframe():
    """The engines, the wings and the tail."""
    root_fairing()
    for i, (x, s, z, fairings) in enumerate(T["engines"]):
        for side, end, fairing in ((1, "r", fairings[0]), (-1, "l", fairings[1])):
            nacelle("engine_%s%d" % (end, i), x, s, z, side)
            pylon("pylon_%s%d" % (end, i), x, s, z, side, fairing)
    for side, end in ((1, "r"), (-1, "l")):
        flight_surface("wing_" + end, [(side * x, *rest) for x, *rest in T["wing"]], ("wing_top", "wing_low"))
        flight_surface("stab_" + end, [(side * x, *rest) for x, *rest in T["stab"]], ("stab", "stab"))
    flight_surface("fin", [(z, s0, 0.0, s1, 0.0, t) for z, s0, s1, t in T["fin"]],
                   ("fin", "fin"), True)


def fin_half(s, z):
    """Half the fin's thickness at (s, z): flight_surface's section."""
    s0, s1, t = (np.interp(z, [f[0] for f in T["fin"]], [f[k] for f in T["fin"]]) for k in (1, 2, 3))
    return np.interp((s - s0) / (s1 - s0), CHORD, HALF) * t * (s1 - s0)


def kc46_details():
    """What the photographs of No. 301 show on the Gideon's airframe besides its paint image."""
    for s, up, size, mat in ((14.8, 1, 0.75, "white"), (18.8, 1, 0.35, "dark"), (31.5, 1, 0.35, "dark"),
                             (13.2, -1, 0.3, "dark")):
        rx, rz, zc = section(nose - s)
        z = zc + up * (rz - 0.02)
        bm = bmesh.new()
        y = nose - s + 0.2
        plate(bm, ((0.0, y, z), 0.7 * size), ((0.0, y - 0.6 * size, z + up * size), 0.35 * size), 0.12, 0.1, "z")
        obj("antenna", bm, mat, body)
    # The fairing before the boom's hinge: a teardrop with the boom operator's cameras on its underside (pod_image).
    bm = bmesh.new()
    rows = smooth([(36.8, 0.08, 0.03), (37.1, 0.5, 0.2), (37.7, 0.7, 0.33), (38.6, 0.76, 0.38), (39.6, 0.68, 0.37),
                   (40.4, 0.52, 0.3), (40.9, 0.46, 0.16)], 0.35)[::-1]
    lathe(bm, [(nose - s, w, h, section(nose - s)[2] - section(nose - s)[1]) for s, w, h in rows], 28, sq=2.5)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for loop in f.loops:
            loop[uv].uv = (0.5 + loop.vert.co.x / 1.8, (nose - loop.vert.co.y - 36.8) / 4.2)
    sharp(obj("camera_fairing", bm, "pod", body), 50)
    # The blisters beside it (the image draws their tips), the side cameras aft, the drains on the belly.
    bm = bmesh.new()
    for x, s, r in ((0.98, 38.0, 0.06), (1.22, 38.25, 0.06), (1.46, 38.5, 0.06), (1.5, 42.9, 0.08)):
        for side in (1, -1):
            rx, rz, zc = section(nose - s)
            z = zc - rz * math.sqrt(1 - (x / rx) ** 2)
            first = len(bm.verts)
            lathe(bm, [(-0.16, 0.7 * r, 0.7 * r, 0), (-0.13, r, r, 0), (0.05, r, r, 0), (0.4, 0.01, 0.01, 0.03)], 8,
                  [1, 0, 0], (1, 0))
            bm.verts.ensure_lookup_table()
            for v in bm.verts[first:]:
                v.co += mathutils.Vector((side * x, nose - s, z - 0.3 * r))
    for x, s in ((0.95, 34.2), (0.4, 33.95), (-0.4, 33.95), (0.0, 27.6)):
        rx, rz, zc = section(nose - s)
        plate(bm, ((x, nose - s + 0.15, zc - rz + 0.06), 0.3), ((x, nose - s - 0.05, zc - rz - 0.28), 0.16), 0.12, 0.1,
              "z")
    sharp(obj("blisters", bm, ["grey", "dark"], body), 50)
    # The pod on the belly behind the wing; the flap tracks' fairings under the wing.
    bm = bmesh.new()
    pod = ((30.5, 0.1, 0.05), (30.9, 0.55, 0.36), (32.6, 0.55, 0.42), (33.6, 0.1, 0.06))
    lathe(bm, [(nose - s, w, h, Z0 - 3.03) for s, w, h in smooth(pod, 0.6)], 20, sq=3.0)
    for side in (1, -1):
        for x, s in ((6.4, 24.9), (10.9, 25.9), (16.2, 28.6)):
            z = np.interp(x, [w[0] for w in T["wing"]], [w[4] for w in T["wing"]]) + Z0 - 0.28
            first = len(bm.verts)
            lathe(bm, [(nose - s - d, w, h, z + 0.05 * d) for d, w, h in
                       ((-1.0, 0.03, 0.03), (-0.7, 0.13, 0.17), (-0.2, 0.2, 0.27), (1.2, 0.2, 0.27),
                        (2.2, 0.12, 0.16), (2.9, 0.03, 0.03))], 12)
            bm.verts.ensure_lookup_table()
            for v in bm.verts[first:]:
                v.co.x += side * x
    sharp(obj("fairings", bm, "grey", body), 50)
    # The markings: the number each side of the nose, the star aft of it on the right side only, the framed serial on
    # the fin.
    bm = bmesh.new()
    star(bm, 1, 4.62, -0.66, 0.33)
    for side in (1, -1):
        def on_fin(u, v, sd=side):
            return (sd * (fin_half(43.6 - sd * u, 5.15 + v) + 0.04), nose - 43.6 + sd * u, 5.15 + v + Z0)

        lettering("nose_number", T["tail_no"], 0.88, "black",
                  lambda u, v, sd=side: on_side(sd, 3.55 - sd * u, -0.66 + v), body)
        lettering("serial", "25-46421", 0.55, "black", on_fin, body)
        cuts = np.linspace(-1.27, 1.27, 7)  # the frame bends with the fin
        for u0, u1, v0, v1 in [(a, b, v, v + 0.04) for a, b in zip(cuts, cuts[1:]) for v in (0.32, -0.36)] + [
                (-1.27, -1.23, -0.32, 0.32), (1.23, 1.27, -0.32, 0.32)]:
            bm.faces.new([bm.verts.new(on_fin(u, v)) for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))])
    obj("markings", bm, ["white", "blue"], body)


def reem_details():
    """What the photographs show on the Re'em's airframe besides its paint image."""
    # The probe forward of the fin's tip, the rods aft of the wing's tips; the antennas on the spine and the belly, the
    # dark dome on the spine; the rudder's outline.
    bm = bmesh.new()
    zt = Z0
    rod(bm, (0, nose - 42.7, 8.92 + zt), (0, nose - 41.7, 8.97 + zt), 0.12, 0.06)
    rod(bm, (0, nose - 41.7, 8.97 + zt), (0, nose - 40.0, 9.02 + zt), 0.05, 0.02, 6, 1)
    for side in (1, -1):
        rod(bm, (side * 22.1, nose - 33.0, 1.62 + zt), (side * 22.12, nose - 35.5, 1.75 + zt), 0.035, 0.012, 4, 1)
    obj("probes", bm, ["grey", "dark"], body)
    bm = bmesh.new()
    for s, up in ((8.6, 1), (9.8, 1), (21.0, 1), (9.2, -1), (13.5, -1), (27.0, -1)):
        rx, rz, zc = section(nose - s)
        z = zc + up * (rz - 0.02)
        plate(bm, ((0.0, nose - s + 0.2, z), 0.4), ((0.0, nose - s, z + up * 0.32), 0.2), 0.12, 0.1, "z")
    obj("antenna", bm, "grey", body)
    bm = bmesh.new()
    lathe(bm, [(-16.5, 0.03, 0.03, 0), (-16.35, 0.2, 0.16, 0), (-16.0, 0.2, 0.16, 0), (-15.8, 0.03, 0.03, 0)], 8)
    obj("dome", bm, "dark", body, (0, nose, 2.14 + zt))
    bm = bmesh.new()
    for side in (1, -1):
        for (s0, z0), (s1, z1) in (((41.45, 2.0), (41.57, 2.35)), ((41.57, 2.35), (43.25, 7.62)),
                                   ((43.25, 7.62), (44.45, 7.7))):
            q = []
            for s, z, w in ((s0, z0, 0.0), (s1, z1, 0.0), (s1, z1, 0.035), (s0, z0, 0.035)):
                q.append(bm.verts.new((side * (fin_half(s + w, z) + 0.025), nose - s - w,
                                       z + zt - (w if z0 > 7 else 0))))
            bm.faces.new(q)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj("rudder_lines", bm, "dark", body)
    # The boom operator's camera fairing, a wedge open aft; the fairing before the boom's hinge.
    bm = bmesh.new()
    for at, prof, k in ((33.6, ((0.0, 0.04), (0.6, 0.24), (1.2, 0.4), (1.35, 0.34)), 1),
                        (35.6, ((0.0, 0.05), (1.2, 0.36), (2.2, 0.5), (2.35, 0.42)), 1)):
        first = len(bm.verts)
        lathe(bm, [(nose - at - d, r, r, 0.0) for d, r in prof], 12, [0] * 3, (0, k))
        bm.verts.ensure_lookup_table()
        for v in bm.verts[first:]:
            rx, rz, zc = section(v.co.y)
            v.co.z += zc - rz + (0.02 if k and at < 35 else 0.12)
    sharp(obj("fairings", bm, ["belly", "dark"], body), 50)
    # The markings: the number on the nose and the fin, the star on its disc aft of the last door.
    bm = bmesh.new()
    for side in (1, -1):
        star(bm, side, 37.2, 0.76, 0.4)
        disc = [2 * math.pi * j / 12 for j in range(12)]
        bm.faces.new([bm.verts.new(on_side(side, 1.85 - side * 0.2 * math.cos(a), -0.52 + 0.2 * math.sin(a))) for a in
                      disc]).material_index = 2
        lettering("nose_number", T["tail_no"], 0.5, "black", lambda u, v, sd=side: on_side(sd, 2.62 - sd * u, 0.06 + v),
                  body)
        z0, s0 = 4.05, 40.45
        e = [np.interp(z0, [f[0] for f in T["fin"]], [f[k] for f in T["fin"]]) for k in (1, 2, 3)]
        half = 0.5 * e[2] * (e[1] - e[0]) + 0.02
        lettering("tail_number", T["tail_no"], 0.78, "black",
                  lambda u, v, sd=side: (sd * half, nose - s0 + sd * u, z0 + v + Z0), body)
    obj("star", bm, ["grey", "blue", "badge"], body)


airframe()
if KIND == "reem":
    reem_details()
else:
    kc46_details()

# The boom: its hinge under the tail cone; at zero elevation it lies along -Y (aft).
pivot = empty("boom_pivot", body, T["pivot"])
def cube(bm, centre, size, k):
    """A box `size` (x, y, z) at `centre`, material index k."""
    r = bmesh.ops.create_cube(bm, size=1.0)
    for v in r["verts"]:
        v.co = (centre[0] + v.co.x * size[0], centre[1] + v.co.y * size[1], centre[2] + v.co.z * size[2])
    for f in {f for v in r["verts"] for f in v.link_faces}:
        f.material_index = k


# The boom (boom_outside_3): a rounded square tube with its panel lines (boom_image); the root a wider box in the
# hinge's opening; its end a wider open shroud, dark inside, that the telescope runs out of; the ruddevators on the
# shroud. The Re'em's (SOURCES.md): round, thick at the hinge, slim, a bulge at the ruddevators, slim to its end.
BOOM = [(0.9, 0.12, 0.12, 0.1), (0.6, 0.36, 0.4, 0.05), (-0.5, 0.36, 0.38, 0.0), (-1.4, 0.26, 0.28, 0),
           (-(BOOM_LEN - 2.3), 0.26, 0.28, 0), (-(BOOM_LEN - 1.7), 0.37, 0.37, 0), (-BOOM_LEN, 0.38, 0.38, 0),
           (-BOOM_LEN, 0.31, 0.31, 0), (-(BOOM_LEN - 0.4), 0.3, 0.3, 0)]
if KIND == "reem":
    BOOM = [(0.5, 0.2, 0.2, 0.05), (0.25, 0.34, 0.34, 0.0), (-0.8, 0.33, 0.34, 0.0), (-3.2, 0.2, 0.21, 0),
            (-(BOOM_LEN - 3.2), 0.19, 0.2, 0), (-(BOOM_LEN - 1.7), 0.33, 0.35, 0), (-(BOOM_LEN - 1.1), 0.32, 0.34, 0),
            (-(BOOM_LEN - 0.35), 0.21, 0.21, 0), (-BOOM_LEN, 0.21, 0.21, 0), (-BOOM_LEN, 0.18, 0.18, 0),
            (-(BOOM_LEN - 0.3), 0.17, 0.17, 0)]
bm = bmesh.new()
lathe(bm, BOOM, 24,
      [0] * (len(BOOM) - 2) + [1], (0, 1),
      sq=4.0 if KIND == "kc46" else 2.0, vspan=-(BOOM_LEN + 0.9))  # the shroud's inside dark
boom = obj("boom", bm, ["boom", "dark"], pivot)
for s, side in ((1, "r"), (-1, "l")):  # the ruddevators: a V on the shroud, swept, their tips toward the tanker
    bm = bmesh.new()
    if KIND == "kc46":
        plate(bm, ((s * 0.3, -BOOM_LEN + 1.75, 0.0), 1.35), ((s * 1.95, -BOOM_LEN + 1.55, 0.0), 1.15), 0.1, 0.08)
        # The end plates across the tips, swept, higher above than below.
        plate(bm, ((s * 1.95, -BOOM_LEN + 1.75, -0.02), 1.35), ((s * 2.0, -BOOM_LEN + 1.15, 0.8), 0.7), 0.06, 0.05, "z")
        plate(bm, ((s * 1.95, -BOOM_LEN + 1.75, 0.02), 1.35), ((s * 1.98, -BOOM_LEN + 1.3, -0.55), 0.85), 0.06, 0.05,
              "z")
    else:
        plate(bm, ((s * 0.2, -BOOM_LEN + 1.9, 0.0), 1.05), ((s * 1.95, -BOOM_LEN + 1.75, 0.0), 0.95), 0.08, 0.07)
    o = obj("ruddevator_" + side, bm, "rudder", boom)
    o.rotation_euler = (0, -s * math.radians(35), 0)
    # No. 275's lettering, along the span: DESERT from the tip on the right one's inner face and the left one's outer,
    # GIANTS toward the tip on the right one's outer (SOURCES.md); the left one's inner face is in no photograph.
    for text, face, run in ((("DESERT", 1, -1), ("GIANTS", -1, 1)) if s > 0 else (("DESERT", -1, 1),)) if (
            KIND == "reem") else ():
        lettering("ruddevator_text", text, 0.36, "white", lambda u, v, f=face, d=run: (
            s * 1.15 + d * u, -BOOM_LEN + 1.3 + f * d * v, f * 0.055), o)
# The telescope: dark, its range bands toward the nozzle (telescope_image); then the nozzle assembly: the pale green
# housing, a dark ring, the machined aluminium nozzle stepping down to its tip, its latches and its light
# (boom_outside_3; sizes by eye).
bm = bmesh.new()
lathe(bm, [(0.0, 0.15, 0.15, 0), (-TELE_LEN, 0.15, 0.15, 0)], 16, sq=3.0)
inner = obj("boom_inner", bm, "telescope", boom, (0, -BOOM_LEN + INNER_LEN - 0.2, 0))
y0 = -TELE_LEN
bm = bmesh.new()
lathe(bm, [(y0 + 0.02, 0.17, 0.17, 0), (y0 - 0.1, 0.21, 0.22, 0), (y0 - 0.72, 0.21, 0.22, 0)], 16, sq=3.5)
NOZ = [(0.72, 0.17, 1), (0.86, 0.17, 1), (0.86, 0.19, 3), (0.94, 0.19, 3), (0.94, 0.2, 2), (1.36, 0.2, 2),
       (1.4, 0.16, 2), (1.56, 0.15, 2), (1.6, 0.12, 2), (1.72, 0.12, 2), (NOZZLE_LEN, 0.08, 2)]
lathe(bm, [(y0 - d, r, r, 0) for d, r, _ in NOZ], 20, [k for _, _, k in NOZ[1:]], (1, 3))
cube(bm, (0.0, y0 - 0.4, 0.25), (0.14, 0.5, 0.08), 0)  # the housing's top fitting
cube(bm, (0.0, y0 - 0.12, 0.3), (0.06, 0.06, 0.04), 4)  # the nozzle's light (inferred)
for s in (1, -1):
    cube(bm, (s * 0.15, y0 - 1.5, 0.0), (0.06, 0.2, 0.07), 3)  # the toggle latches
obj("nozzle_assembly", bm, ["collar", "ring", "nozzle", "dark", "lamp"], inner)
empty("nozzle", inner, (0, -INNER_LEN - 0.3, 0))

# The pilot director lights: two rows on the belly behind the nose gear, left elevation, right telescope.
L = T["fuse"][-1][0]
pdl_z = Z0 - (2.14 if KIND == "reem" else 2.92)  # the belly there
empty("pdl_l", body, (-0.8, nose - 0.2 * L, pdl_z))
empty("pdl_r", body, (0.8, nose - 0.2 * L, pdl_z))
empty("tail_light", body, (0.0, nose - L - 0.05, FUSE[0][3]))

# Everything that does not move, but the fuselage (<type>, the tail light's reference in test_air_refuel.gd), is one
# mesh, a surface a material: fewer draw calls.
bpy.ops.object.select_all(action="DESELECT")
rest = [o for o in body.children if o.type == "MESH"]
fin = next(o for o in rest if o.name == "fin")
for o in rest:
    o.select_set(True)
bpy.context.view_layer.objects.active = fin
bpy.ops.object.join()
fin.name = "airframe"
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=True,
                          export_image_format="JPEG", export_image_quality=88)
print("wrote", OUT)
