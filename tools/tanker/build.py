# Our own low-poly tanker models (no free one is on disk; modern-iaf/docs/research/air-refuelling.md §8.1): the
# KC-46A Gideon (a Boeing 767-2C) and the 707 Re'em (a 707-320C), from the published dimensions, each with its
# refuelling boom as separate nodes the sim moves (shared/ai/tanker.gd). Writes shared/extra/models/tanker/<type>.glb:
#
#   blender -b --factory-startup -P tools/tanker/build.py -- kc46 shared/extra/models/tanker/kc46.glb
#   blender -b --factory-startup -P tools/tanker/build.py -- reem shared/extra/models/tanker/reem.glb
#
# Blender frame: +Y forward (glTF and Godot -Z), +Z up, +X right; metres; the origin on the fuselage axis at about the
# wing's quarter chord. Nodes: <type> (the airframe), boom_pivot (the boom's hinge: its local -Y aft, the boom along it
# at zero elevation), boom (the fixed tube), boom_inner (the telescope at zero extension: tanker.gd moves it aft by the
# extension), nozzle (the tip, a marker), pdl_l / pdl_r (the pilot director lights' rows on the belly, markers:
# tanker.gd draws their lamps). The boom's figures match crates/iaf-ai/src/tanker.rs (KC46, REEM): the hinge `pivot`
# (forward, right, up), the nozzle at `boom_len` + the extension from the hinge.
# Dimensions (sources in modern-iaf/docs/research/air-refuelling.md §8.1 and shared/extra/models/tanker/SOURCES.md):
# KC-46A 50.5 m long, 47.6 m span, 15.9 m high, the 767's 5.03 m wide body and 31.5° sweep, two engines; 707-320C
# 46.6 m long, 44.4 m span, 12.9 m high, a 3.76 m wide body, four engines. The KC-46A's shapes between those are
# inferred; the Re'em's are measured in photographs (the REEM_ tables).
# Paint and details matched side by side to public photographs of the KC-46A (Wikimedia Commons, US Air Force photos;
# reference only, listed in shared/extra/models/tanker/SOURCES.md): the one medium blue-grey all over, the radome a
# shade darker, the dark flight deck windows, the bare-metal inlet lips and bronze exhaust cones, the yellow belly line
# to the boom operator's camera fairing, IAF roundels (tools/eitam/markings.png, ours) where the USAF star sits; the
# boom's rounded square tube with its panel lines between the hinge's box and the open shroud at its end, the dark swept V
# ruddevators on the shroud, the dark telescope with its range bands, the pale green nozzle housing, the dark ring and
# the machined nozzle. The Re'em's paint and markings: photographs of the IAF's 707s, in SOURCES.md.
import math
import os
import sys

import bmesh
import bpy
import mathutils
import numpy as np

KIND, OUT = sys.argv[sys.argv.index("--") + 1 : sys.argv.index("--") + 3]
FT = 0.3048
TYPES = {
    "kc46": {
        "nose": 25.5, "tail": -25.0, "r": 2.515, "h": 2.7,
        "semi": 23.8, "root": 8.6, "tip": 2.2, "sweep": 31.5, "dihedral": 6.0, "wing_y": 4.0, "wing_z": -1.6,
        "engines": [(7.6, 1.4, 5.2)], "eng_z": -2.9,
        "stab": (9.3, 6.2, 2.2, 36.0, -16.0), "fin": (9.0, 9.0, 3.2, 40.0, -14.0),
        "pivot": (0.0, -20.6, -0.6), "boom_len": (57.5 - 21.0) * FT, "ext_max": 21.0 * FT,
        "grey": (156, 165, 177),  # sRGB: matched in the sim to the photographs (kc46_side_1, boom_outside_2)
        "radome": (138, 147, 159), "boom": (156, 165, 177), "exhaust": (168, 138, 104),
    },
    "reem": {
        "nose": 19.0, "tail": -25.2, "r": 1.88, "h": 2.2,
        "pivot": (0.0, -19.0, -0.5), "boom_len": (47.0 - 18.0) * FT, "ext_max": 18.0 * FT,
        "grey": (226, 229, 231),  # sRGB: the white of the fuselage's upper half and the fin
        "belly": (188, 189, 187),  # the lower half, the wings, the tailplane: 0.67 of the white's light (No. 275)
        "cowl": (208, 207, 201),  # the nacelles and pylons
        "radome": (22, 23, 26), "boom": (58, 61, 67), "exhaust": (128, 123, 118),
        "tail_no": "275",
    },
}
# The Re'em's shape, measured in the photographs of the IAF's 707s: the cameras of six of them solved together with 22
# points of the aircraft, held to the published span, length and tailplane (SOURCES.md, "How the Re'em was measured").
# `s` m aft of the nose's tip, `x` m to the side, `z` m above the fuselage's middle. The boom's hinge, 38.0 m aft and
# 1.1 m below the middle, lands on `pivot`; so s 0 is y 19.0 and z 0 is REEM_Z.
REEM_Z = 0.6
REEM_FUSE = [  # s, half width, top, bottom
    (0.0, 0.05, -0.42, -0.58), (0.12, 0.26, -0.24, -0.76), (0.45, 0.5, 0.0, -1.08), (1.4, 0.95, 0.3, -1.68),
    (2.2, 1.24, 0.98, -1.93), (3.1, 1.48, 1.5, -2.08), (4.5, 1.7, 1.88, -2.24), (6.5, 1.86, 2.08, -2.32),
    (9.0, 1.88, 2.12, -2.32), (28.5, 1.88, 2.12, -2.22), (33.5, 1.79, 2.05, -1.7), (37.0, 1.46, 1.95, -0.87),
    (40.3, 0.98, 1.74, -0.22), (43.6, 0.46, 1.6, 0.42), (44.2, 0.2, 1.3, 0.74),
]
REEM_WING = [  # x, the leading edge's s and z, the trailing edge's s and z, the thickness to the chord
    (1.3, 14.4, -1.42, 25.8, -1.5, 0.1), (3.2, 15.6, -1.18, 25.8, -1.4, 0.115), (9.7, 20.7, -0.3, 25.9, -0.85, 0.1),
    (21.6, 30.2, 1.8, 33.0, 1.55, 0.09), (22.2, 31.6, 1.9, 33.2, 1.65, 0.05),
]
REEM_STAB = [(0.5, 39.2, 0.5, 44.1, 0.72, 0.1), (6.7, 44.0, 1.6, 46.45, 1.7, 0.08),
             (6.97, 44.7, 1.67, 46.6, 1.75, 0.05)]
REEM_FIN = [  # z, the leading edge's s, the trailing edge's s, the thickness to the chord
    (1.3, 36.3, 43.2, 0.075), (2.35, 37.35, 43.45, 0.1), (8.95, 42.25, 44.77, 0.09), (9.08, 42.6, 44.7, 0.05),
]
# The engines (JT3D-7): x, the inlet's s, z, and whether the pylon's front carries the cabin air compressor's fairing
# with its small round inlet (three of the four: the left outer engine has none).
REEM_ENGINES = [(10.3, 16.9, -1.58, (True, True)), (16.2, 21.55, -0.62, (True, False))]
# The nacelle front to back: m aft of the inlet's lip, radius, how far its underside sags (the fan's ducts), the
# material of the skin behind (0 cowl, 1 bare metal, 2 dark, 3 the hot section's metal, 4 the blow-in doors between strips
# of the cowl). The fan and its spinner, the inlet, the fan cowl, the dark ring facing aft where the fan's air leaves, the
# narrower core cowl, the bare tail pipe, open at its end.
REEM_NACELLE = [
    (0.42, 0.02, 0, 1), (0.6, 0.17, 0, 2), (0.75, 0.56, 0, 0), (0.0, 0.645, 0, 1), (0.1, 0.69, 0, 0), (0.18, 0.7, 0, 4),
    (0.46, 0.715, 0, 0), (1.72, 0.71, 0, 2), (1.72, 0.6, 0.05, 0), (3.95, 0.59, 0.05, 3), (4.75, 0.52, 0, 3),
    (5.55, 0.42, 0, 2), (5.55, 0.39, 0, 2), (4.7, 0.36, 0, 2),
]
T = TYPES[KIND]
HERE = os.path.dirname(os.path.abspath(__file__))
# sRGB, roughness, metallic.
PAINT = {
    "grey": (T["grey"], 0.5, 0.0),
    "skin": (T["grey"], 0.5, 0.0),
    "radome": (T["radome"], 0.5, 0.0),
    "boom": (T["boom"], 0.5, 0.0),  # the boom's tube with its panel lines (boom_image)
    "rudder": ((72, 76, 84), 0.5, 0.0),  # the boom's ruddevators: dark grey (boom_outside_3)
    "window": ((22, 26, 30), 0.12, 0.0),
    "dark": ((30, 32, 35), 0.4, 0.0),
    "metal": ((182, 184, 188), 0.3, 0.85),
    # The hot section's metal: the KC-46A's bronze-brown, the 707's bare.
    "exhaust": (T["exhaust"], *((0.35, 0.8) if KIND == "kc46" else (0.5, 0.35))),
    "nozzle": ((206, 208, 212), 0.22, 0.9),  # the nozzle's machined aluminium
    "collar": ((150, 178, 140), 0.5, 0.0),  # the nozzle assembly's pale green housing
    "ring": ((58, 64, 78), 0.4, 0.3),  # the dark blue-grey ring between the housing and the nozzle
    "glass": ((14, 16, 20), 0.08, 0.0),  # the boom operator's camera windows
    "black": ((18, 18, 18), 0.5, 0.0),
    "lamp": ((255, 250, 235), 0.3, 0.0),  # the boom's lights (emissive)
    "yellow": ((222, 178, 30), 0.5, 0.0),
    "telescope": ((58, 62, 60), 0.45, 0.1),  # the boom's inner tube: dark, its range bands (telescope_image)
    "decal": ((255, 255, 255), 0.5, 0.0),
    "belly": (T.get("belly", T["grey"]), 0.5, 0.0),
    "cowl": (T.get("cowl", T["grey"]), 0.45, 0.1),
    "door": ((150, 150, 146), 0.5, 0.1),  # the nacelles' blow-in doors, in shade
    "badge": ((34, 104, 168), 0.5, 0.0),  # the squadron's badge: its blue disc
    "blue": ((22, 38, 128), 0.5, 0.0),  # the star's
    "white": ((235, 235, 232), 0.5, 0.0),  # the boom's lettering
}
ROUNDEL = (0, 0, 256, 256)  # its box in tools/eitam/markings.png (1024 x 512 px)
# The fixed tube ends half a metre before boom_len: the telescope's half metre of tip shows at zero extension.
BOOM_LEN = T["boom_len"] - 0.5
INNER_LEN = T["ext_max"] + 1.0
NOZZLE_LEN = 1.78  # the nozzle assembly: its housing, the ring, the nozzle (boom_outside_3)
TELE_LEN = INNER_LEN + 0.3 - NOZZLE_LEN  # the telescope's tube, to the housing


def lin(c):
    return [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in (v / 255.0 for v in c)]


MATS = {}
SKIN = (1024, 1024)  # px round the fuselage, along it (5 cm a pixel along the KC-46A)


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


def skin_image():
    """The KC-46A's fuselage paint as an image on its lathe's UVs (u round from the right side, v from the tail): the
    paint, a shade darker toward the belly (the photographs' shaded underside), faint panel lines (the circumferential joints,
    two lap joints a side, closer on the tail cone), the doors' outlines, access panels on the tail cone's
    belly round the boom and the boom's hinge opening's dark seal (photographs; places inferred)."""
    w, h = SKIN
    nose, tail = T["nose"], T["tail"]
    length = nose - tail
    uu, vv = grid(w, h)
    ang = uu * 360.0  # deg round from the right side, 90 the top
    y = tail + vv * length
    shade = 1.0 - 0.1 * np.clip(-np.sin(np.radians(ang)), 0.0, None)
    line = np.zeros((h, w), bool)
    px_m = length / h
    px_a = 360.0 / w
    cone = tail + 0.26 * length  # the tail cone's forward end
    for yy in np.arange(cone, nose - 0.1 * length, 5.3):  # the circumferential joints
        line |= np.abs(y - yy) < px_m
    for yy in np.arange(tail + 0.03 * length, cone, 1.6):  # the tail cone's
        line |= np.abs(y - yy) < px_m
    for a in (35, 145, 215, 325):  # the lap joints
        line |= (np.abs(ang - a) < px_a) & (y > tail + 0.03 * length) & (y < nose - 0.1 * length)

    def box(y_fwd, y_aft, a_mid, a_half):
        """A panel's outline."""
        inside = (y < y_fwd + px_m) & (y > y_aft - px_m) & (np.abs(ang - a_mid) <= a_half + px_a)
        edge = (np.abs(y - y_fwd) < px_m) | (np.abs(y - y_aft) < px_m) | (np.abs(np.abs(ang - a_mid) - a_half) < px_a)
        return inside & edge

    r = T["r"]
    doors = np.zeros((h, w), bool)
    door_a = math.degrees(0.95 / r)  # a 1.9 m door's half height in degrees round the side
    for a_mid in (5.0, 175.0):  # the right side and the left (round from the right, up)
        for yy in (nose - 0.13 * length, tail + 0.3 * length):
            doors |= box(yy, yy - 1.05, a_mid, door_a)
    doors |= box(nose - 0.2 * length, nose - 0.2 * length - 3.4, 170.0, math.degrees(1.3 / r))  # the cargo door
    py = T["pivot"][1]
    for k, (yy, a, l, wa) in enumerate(((py + 4.0, 270, 0.8, 9), (py + 5.4, 262, 0.6, 5), (py + 5.4, 278, 0.6, 5),
                                        (py + 1.8, 250, 0.7, 6), (py + 1.8, 290, 0.7, 6), (py + 7.5, 270, 1.0, 7))):
        line |= box(yy, yy - l, a, wa)  # the access panels round the boom (boom_outside_3)
    seal = box(py + 0.9, py - 1.2, 270.0, math.degrees(0.48 / r))  # the hinge opening's seal
    seal |= np.roll(seal, 1, axis=1)
    base = np.array(T["grey"], float) / 255.0
    rgb = base[None, None, :] * shade[:, :, None]
    rgb[line] *= 0.93
    rgb[doors] *= 0.9
    rgb[seal] = 0.08
    return packed("skin", rgb)


def reem_skin_image():
    """The Re'em's fuselage on its lathe's UVs, painted by the place on the aircraft (s aft of the nose, x, z), from the
    photographs (SOURCES.md): white above, grey below a line under the windows, rising to the tailplane; the black tip
    of the nose; the flight deck's windows; the cabin windows in their two groups; the doors and the exits over the wing
    outlined in yellow; on the
    belly the red stripe right of the middle and the two dark strips; faint panel lines."""
    w, h = SKIN
    uu, vv = grid(w, h)
    s = (1.0 - vv) * (T["nose"] - T["tail"])
    st = np.array(REEM_FUSE)
    rx, top, bot = (np.interp(s, st[:, 0], st[:, k]) for k in (1, 2, 3))
    a = uu * 2 * math.pi
    x, z = rx * np.cos(a), (top + bot) / 2 + (top - bot) / 2 * np.sin(a)
    left, up = x < 0, np.sin(a) > 0
    white, grey = (np.array(T[k], float) / 255.0 for k in ("grey", "belly"))
    split = np.interp(s, (0.5, 2.7, 6.0, 25.0, 30.0, 35.0, 39.0, 44.2), (-0.35, -0.3, 0.0, 0.0, 0.2, 0.35, 0.68, 0.85))
    rgb = np.where((z < split)[:, :, None], grey, white)
    line = np.zeros((h, w), bool)
    for at in np.arange(5.9, 36.0, 5.1):
        line |= np.abs(s - at) < 0.022
    for deg in (35, 145, 215, 325):
        line |= (np.abs(uu * 360 - deg) < 0.18) & (s > 5) & (s < 42)
    rgb[line] *= 0.93
    yellow, dark = np.array((232, 176, 40), float) / 255.0, np.array((24, 27, 32), float) / 255.0
    for lf, at, zc, hw, hh in ((1, 5.05, 0.6, 0.45, 0.95), (1, 36.3, 0.5, 0.45, 0.92), (0, 7.55, 0.2, 0.42, 0.64),
                               (0, 34.85, 0.17, 0.42, 0.62), (1, 18.3, 0.47, 0.27, 0.53), (0, 18.3, 0.47, 0.27, 0.53),
                               (1, 20.3, 0.47, 0.27, 0.53), (0, 20.3, 0.47, 0.27, 0.53)):
        d = np.maximum(np.abs(s - at) - hw, np.abs(z - zc) - hh)
        rgb[(left == bool(lf)) & (np.abs(d) < 0.032)] = yellow
    for lf, groups in ((1, ((6.08, 24.0), (27.5, 35.2))), (0, ((9.1, 24.0), (27.5, 33.0)))):
        for s0, s1 in groups:
            pane = (np.abs((s - s0 + 0.254) % 0.508 - 0.254) < 0.115) & (np.abs(z - 0.56) < 0.17)
            rgb[pane & (left == bool(lf)) & (s > s0 - 0.2) & (s < s1 + 0.2)] = dark
    ax = np.abs(x)
    wind = up & (s > 1.45) & (s < 2.12) & (ax > 0.03) & (ax < 0.66) & (z > 0.36)  # the windshield's two panes
    wind |= up & (s > 1.62) & (s < 2.42) & (ax > 0.74) & (z > 0.36) & (z < 0.98 - 0.2 * (2.42 - s))
    wind |= up & (s > 2.52) & (s < 3.2) & (z > 0.4 + 0.35 * np.clip(s - 2.8, 0, 1)) & (z < 1.02)
    wind |= up & (s > 2.5) & (s < 2.78) & (ax > 0.32) & (ax < 0.7)  # the small ones above
    rgb[wind & (s < 3.3)] = dark
    rgb[s < 0.42] = np.array(T["radome"], float) / 255.0
    deg = uu * 360
    for lo, hi in ((286.5, 293.5), (246.0, 253.5)):
        rgb[(s > 28.6) & (s < 32.3) & (deg > lo) & (deg < hi)] = dark
    rgb[(s > 17.9) & (s < 26.0) & (np.abs(deg - 312.0) < 1.5)] = np.array((196, 44, 34), float) / 255.0
    return packed("skin", rgb)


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
            edge = (np.abs(along - yy) < 0.012) | (np.abs(along - yy - l) < 0.012) | (np.abs(np.abs(uu - u) - 0.06) < 0.6 / w)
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


IMAGES = {"skin": reem_skin_image if KIND == "reem" else skin_image, "boom": boom_image, "telescope": telescope_image}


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
    if name == "decal":  # the markings cut out by their alpha (glTF MASK), as the Eitam's
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(os.path.join(HERE, "..", "eitam", "markings.png"))
        cut = nt.nodes.new("ShaderNodeMath")
        cut.operation = "ROUND"
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], cut.inputs[0])
        nt.links.new(cut.outputs[0], bsdf.inputs["Alpha"])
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
        p.use_smooth = me.materials[p.material_index].name not in ("decal", "rudder")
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

# The fuselage: the nose, the constant section, the tail cone rising to the fin.
nose, tail, R, H = T["nose"], T["tail"], T["r"], T["h"]
L = nose - tail
FUSE = [
        (tail, 0.06 * R, 0.09 * H, 0.6 * H),
        (tail + 0.06 * L, 0.36 * R, 0.37 * H, 0.45 * H),
        (tail + 0.16 * L, 0.76 * R, 0.78 * H, 0.22 * H),
        (tail + 0.26 * L, R, H, 0.0),
        (nose - 0.15 * L, R, H, 0.0),
        (nose - 0.08 * L, 0.92 * R, 0.93 * H, -0.06 * H),
        (nose - 0.04 * L, 0.68 * R, 0.67 * H, -0.15 * H),
        (nose - 0.012 * L, 0.36 * R, 0.37 * H, -0.26 * H),
        (nose, 0.06 * R, 0.07 * H, -0.33 * H),
]
bm = bmesh.new()
if KIND == "reem":
    FUSE = [(nose - s, w, (t - b) / 2, (t + b) / 2 + REEM_Z) for s, w, t, b in reversed(REEM_FUSE)]
    lathe(bm, FUSE)
else:
    lathe(bm, FUSE, mats=[0] * (len(FUSE) - 3) + [1, 1], caps=(2, 1))  # the last two segments: the radome
body = obj(KIND, bm, ["skin", "radome", "dark"])  # the tail cone's tip: the APU's exhaust


def section(y):
    """The fuselage's (rx, rz, zc) at `y`, between its stations."""
    for (y0, *a), (y1, *b) in zip(FUSE, FUSE[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / (y1 - y0)
            return [u + (v - u) * t for u, v in zip(a, b)]
    return FUSE[-1][1:] if y > nose else FUSE[0][1:]


def skin(y, ang, out=0.02):
    """The point on the fuselage at `y`, `ang` deg round from the right (90 the top), `out` m off the skin."""
    rx, rz, zc = section(y)
    a = math.radians(ang)
    return ((rx + out) * math.cos(a), y, zc + (rz + out) * math.sin(a))


def band(bm, y0, y1, a0, a1, k, n=6, out=0.03):
    """A painted patch `out` m off the skin from y0 to y1 and a0 to a1 deg, material index k."""
    rows = [[bm.verts.new(skin(y0 + (y1 - y0) * i / n, a0 + (a1 - a0) * j / n, out)) for j in range(n + 1)]
            for i in range(n + 1)]
    for i in range(n):
        for j in range(n):
            f = bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))
            f.material_index = k


def decal(bm, uv, pts, box, k):
    """A marking on the quad `pts` (counter-clockwise from outside, from its lower left), `box` in markings.png."""
    u0, v0, u1, v1 = box
    f = bm.faces.new([bm.verts.new(p) for p in pts])
    f.material_index = k
    for loop, (u, v) in zip(f.loops, [(u0, v1), (u1, v1), (u1, v0), (u0, v0)]):
        loop[uv].uv = (u / 1024.0, 1.0 - v / 512.0)


def kc46_airframe():
    """Everything on the KC-46A's fuselage but the boom: paint, fairing, antennas, wings, engines, tail."""
    # The paint on the fuselage: the flight deck's windows, the belly line, the roundels (IAF roundels where
    # the photographs' USAF star is, inferred).
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("uv")
    for s in (1, -1):
        a0, a1 = (22, 36) if s > 0 else (144, 158)
        band(bm, nose - 0.078 * L, nose - 0.05 * L, a0, a1, 0)  # the side windows
    y, rr = tail + 0.3 * L, 1.1
    for s in (1, -1):
        x = s * (section(y)[0] + 0.03)
        zc = section(y)[2] + 0.15 * H
        pts = [(x, y - s * rr, zc - rr), (x, y + s * rr, zc - rr), (x, y + s * rr, zc + rr), (x, y - s * rr, zc + rr)]
        decal(bm, uv, pts, ROUNDEL, 2)
    band(bm, nose - 0.057 * L, nose - 0.047 * L, 36, 144, 0)  # the windshield's front panels
    band(bm, T["wing_y"] - T["root"], T["pivot"][1] + 3.2, -91.2, -88.8, 1, 8, 0.05)  # the yellow belly line
    obj("paint", bm, ["window", "yellow", "decal"], body)
    # The boom operator's camera fairing on the belly before the hinge: a grey pod, its dark window band aft and down
    # (boom_outside_3).
    bm = bmesh.new()
    yc = T["pivot"][1] + 2.6
    rz = section(yc)
    lathe(bm, [(yc + 1.0, 0.05, 0.04, 0), (yc + 0.5, 0.5, 0.32, 0), (yc - 0.5, 0.5, 0.36, 0),
               (yc - 0.9, 0.3, 0.22, 0)], 16, caps=(0, 1), sq=3.0)
    obj("camera_fairing", bm, ["grey", "glass"], body, (0, 0, rz[2] - rz[1] + 0.05))
    bm = bmesh.new()  # the windows: a dark band round its aft lower face
    lathe(bm, [(yc - 0.52, 0.53, 0.38, 0.0), (yc - 0.86, 0.33, 0.25, 0.0)], 16, sq=3.0)
    for f in list(bm.faces):
        if f.calc_center_median().z > -0.05:  # only the lower half
            bm.faces.remove(f)
    obj("camera_windows", bm, "glass", body, (0, 0, rz[2] - rz[1] + 0.05))
    # The antennas: blades on the spine and the belly (photographs; places inferred).
    for y, up in ((nose - 0.25 * L, 1), (0.0, 1), (-6.0, 1), (nose - 0.3 * L, -1), (-9.0, -1), (-3.0, -1),
                  (nose - 0.2 * L - 2.5, -1)):
        rx, rz, zc = section(y)
        z = zc + up * (rz - 0.02)
        bm = bmesh.new()
        plate(bm, ((0.0, y + 0.25, z), 0.55), ((0.0, y - 0.05, z + up * 0.4), 0.3), 0.14, 0.12, "z")
        obj("antenna", bm, "dark", body)
    sw = math.tan(math.radians(T["sweep"]))
    for s, side in ((1, "r"), (-1, "l")):
        # The wing: low, swept at the quarter chord, with dihedral.
        bm = bmesh.new()
        root_x = 0.95 * R
        y0, z0, semi = T["wing_y"], T["wing_z"], T["semi"]
        tip_y = y0 - 0.25 * T["root"] - (semi - root_x) * sw + 0.25 * T["tip"]
        tip_z = z0 + (semi - root_x) * math.tan(math.radians(T["dihedral"]))
        plate(bm, ((s * root_x, y0, z0), T["root"]), ((s * semi, tip_y, tip_z), T["tip"]), 0.13, 0.10)
        uv = bm.loops.layers.uv.new("uv")
        rx, rr = s * (semi - 5.0), 1.0
        ry = y0 - 0.25 * T["root"] - (semi - 5.0 - root_x) * sw - 0.6
        rz = z0 + (semi - 5.0 - root_x) * math.tan(math.radians(T["dihedral"]))
        for up in (1, -1):  # the roundels on the wing, above and below
            zz = rz + up * 0.2
            pts = [(rx - rr, ry - rr, zz), (rx + rr, ry - rr, zz), (rx + rr, ry + rr, zz), (rx - rr, ry + rr, zz)]
            decal(bm, uv, pts if up > 0 else [pts[1], pts[0], pts[3], pts[2]], ROUNDEL, 1)
        obj("wing_" + side, bm, ["grey", "decal"], body)
        # The engines: nacelles under and ahead of the wing, each on a pylon.
        for i, (ex, er, el) in enumerate(T["engines"]):
            le = y0 - (ex - root_x) * sw  # the wing's leading edge there
            z = z0 + (ex - root_x) * math.tan(math.radians(T["dihedral"])) + T["eng_z"] - z0 + 0.0
            bm = bmesh.new()
            lathe(bm, [(el, 0.9 * er, 0.9 * er, 0), (el - 0.6, er, er, 0), (1.2, 0.95 * er, 0.95 * er, 0),
                       (0.0, 0.62 * er, 0.62 * er, 0), (-0.9, 0.42 * er, 0.42 * er, 0), (-1.6, 0.08 * er, 0.08 * er, 0)],
                  20, [2, 1, 1, 3, 3], (0, 3))  # the inlet's lip in bare metal, the exhaust and its cone bronze
            obj("engine_%s%d" % (side, i), bm, ["dark", "grey", "metal", "exhaust"], body, (s * ex, le - 0.55 * el, z))
            bm = bmesh.new()
            plate(bm, ((s * ex, le + 0.6, z + er * 0.7), 0.95 * el), ((s * ex, le - 0.6, z + er + 0.7), 0.85 * el),
                  0.16, 0.12, "z")  # the pylon: from the nacelle's top back under the wing (photographs)
            obj("pylon_%s%d" % (side, i), bm, "grey", body)
        # The horizontal tail.
        span, rc, tc, sweep, y = T["stab"]
        bm = bmesh.new()
        plate(bm, ((s * 0.4 * R, y, 0.35 * H), rc), ((s * span, y - (span - 0.4 * R) * math.tan(math.radians(sweep)),
              0.6 * H), tc), 0.1, 0.09)
        obj("stab_" + side, bm, "grey", body)

    # The fin.
    height, rc, tc, sweep, y = T["fin"]
    bm = bmesh.new()
    plate(bm, ((0.0, y, 0.85 * H), rc), ((0.0, y - height * math.tan(math.radians(sweep)), 0.85 * H + height), tc), 0.11,
          0.09, "z")
    obj("fin", bm, "grey", body)


def flight_surface(name, stations, mat, vertical=False):
    """A wing, a tailplane half or the fin lofted through `stations`: (x, the leading edge's s and z, the trailing
    edge's s and z, thickness to chord); vertical: x is the height and the z's the sideways place."""
    bm = bmesh.new()
    rings = []
    for x, s0, z0, s1, z1, t in stations:
        ring = []
        for f, up in ((0.0, 0.0), (0.08, 0.36), (0.38, 0.5), (1.0, 0.0), (0.38, -0.5), (0.08, -0.36)):
            y, z = nose - s0 - f * (s1 - s0), z0 + f * (z1 - z0) + up * t * (s1 - s0)
            ring.append(bm.verts.new((z, y, x + REEM_Z) if vertical else (x, y, z + REEM_Z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for j in range(6):
            bm.faces.new((a[j], a[(j + 1) % 6], b[(j + 1) % 6], b[j]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return sharp(obj(name, bm, mat, body))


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
    q = max(1.0 - ((z + REEM_Z - zc) / rz) ** 2, 0.0)
    return (side * (rx * math.sqrt(q) + out), nose - s, z + REEM_Z)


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
    """One JT3D-7 in its nacelle (REEM_NACELLE)."""
    bm = bmesh.new()
    mats = [k for *_, k in REEM_NACELLE[:-1]]
    lathe(bm, [(-d, r, r + sag, -sag) for d, r, sag, _ in REEM_NACELLE], 16, [k % 4 for k in mats], (1, 2))
    bm.faces.ensure_lookup_table()
    for j in range(16):  # the blow-in doors: every other face of their ring
        bm.faces[16 * mats.index(4) + j].material_index = 4 if j % 2 else 0
    sharp(obj(name, bm, ["cowl", "metal", "dark", "exhaust", "door"], body, (side * x, nose - s, z + REEM_Z)))


def pylon(name, x, s, z, side, fairing):
    """The pylon: a thin slab from the nacelle's top to the wing's leading edge and back under the wing. With `fairing`,
    its front carries the cabin air compressor's rounded housing out over the fan cowl, open in front."""
    le, zle = (np.interp(x, [w[0] for w in REEM_WING], [w[k] for w in REEM_WING]) for k in (1, 2))
    at = le - s  # the leading edge, m aft of the inlet
    up = zle - z
    front = [(0.75, 0.68), (1.3, 1.02)] if fairing else [(1.45, 0.66), (2.4, 0.98)]
    outline = front + [(at - 0.1, up + 0.12), (at + 0.9, up + 0.1), (at + 3.2, up - 0.35), (5.4, 0.62), (4.3, 0.45),
                       (1.9, 0.5)]
    bm = bmesh.new()
    sides = [[bm.verts.new((side * x + w, nose - s - d, z + h + REEM_Z)) for d, h in outline] for w in (-0.17, 0.17)]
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
            v.co += mathutils.Vector((side * x, nose - s, z + 0.8 + REEM_Z))
    sharp(obj(name, bm, ["cowl", "dark"], body))


def reem_airframe():
    """Everything on the Re'em's fuselage but the boom."""
    for i, (x, s, z, fairings) in enumerate(REEM_ENGINES):
        for side, end, fairing in ((1, "r", fairings[0]), (-1, "l", fairings[1])):
            nacelle("engine_%s%d" % (end, i), x, s, z, side)
            pylon("pylon_%s%d" % (end, i), x, s, z, side, fairing)
    for side, end in ((1, "r"), (-1, "l")):
        flight_surface("wing_" + end, [(side * x, *rest) for x, *rest in REEM_WING], "belly")
        flight_surface("stab_" + end, [(side * x, *rest) for x, *rest in REEM_STAB], "belly")
    flight_surface("fin", [(z, s0, 0.0, s1, 0.0, t) for z, s0, s1, t in REEM_FIN], "grey", True)
    # The probe forward of the fin's tip, the rods aft of the wing's tips; the antennas on the spine and the belly, the
    # dark dome on the spine; the rudder's outline.
    bm = bmesh.new()
    zt = REEM_Z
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
                e = [np.interp(z, [f[0] for f in REEM_FIN], [f[k] for f in REEM_FIN]) for k in (1, 2, 3)]
                f = (s + w - e[0]) / (e[1] - e[0])  # the fin's half thickness there (flight_surface's section)
                half = np.interp(f, (0.38, 1.0), (0.5, 0.0)) * e[2] * (e[1] - e[0])
                q.append(bm.verts.new((side * (half + 0.025), nose - s - w, z + zt - (w if z0 > 7 else 0))))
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
        e = [np.interp(z0, [f[0] for f in REEM_FIN], [f[k] for f in REEM_FIN]) for k in (1, 2, 3)]
        half = 0.5 * e[2] * (e[1] - e[0]) + 0.02
        lettering("tail_number", T["tail_no"], 0.78, "black",
                  lambda u, v, sd=side: (sd * half, nose - s0 + sd * u, z0 + v + REEM_Z), body)
    obj("star", bm, ["grey", "blue", "badge"], body)


if KIND == "reem":
    reem_airframe()
else:
    kc46_airframe()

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
lathe(bm, BOOM, 16,
      [0] * (len(BOOM) - 2) + [1], (0, 1),
      sq=4.0 if KIND == "kc46" else 2.0, vspan=-(BOOM_LEN + 0.9))  # the shroud's inside dark
boom = obj("boom", bm, ["boom", "dark"], pivot)
for s, side in ((1, "r"), (-1, "l")):  # the ruddevators: a V on the shroud, swept, their tips toward the tanker
    bm = bmesh.new()
    if KIND == "kc46":
        plate(bm, ((s * 0.3, -BOOM_LEN + 1.75, 0.0), 1.35), ((s * 1.95, -BOOM_LEN + 1.35, 0.0), 0.85), 0.1, 0.07)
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
pdl_z = -0.98 * H if KIND == "kc46" else REEM_Z - 2.14  # the belly there
empty("pdl_l", body, (-0.8, nose - 0.2 * L, pdl_z))
empty("pdl_r", body, (0.8, nose - 0.2 * L, pdl_z))

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=True)
print("wrote", OUT)
