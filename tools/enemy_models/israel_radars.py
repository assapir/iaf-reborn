# Israel's air-defence radars and the weapons range's target barge as textured models (docs/ai.md §27.6,
# modern-iaf/docs/data-formats.md §5.1), built with the parts, textures and baking of targets.py:
#
# - mmr_iron_dome, mmr_davids_sling: the EL/M-2084 on its pallet, set up on four legs; Iron Dome's is the family's
#   smaller M-MMR, David's Sling's the full-size antenna.
# - green_pine: the EL/M-2080S Super Green Pine on its platform.
# - target_barge: a steel deck barge with two containers.
#
# Their sizes come from fitting a camera and the main edges to one photograph each (docs/ai.md §27.6 has the figures
# and sources); the small fittings are read off the same photographs (inferred).
#
# The radars look along -Z (glTF), on the ground at the footprint's middle; no part moves. Blender's frame here:
# x right, y forward, z up, metres. Run once by hand, then committed:
#
#   blender -b --factory-startup -P tools/enemy_models/israel_radars.py -- shared/extra/models [name ...]
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import targets as T  # noqa: E402

# sRGB paints, read off the photographs (inferred).
# The greens' antenna face (1.05 times them) lies on a colour the game's texture compression (BC1, 5:6:5 bits) keeps:
# beside one, a plain face turns blotchy.
GREEN = tuple(c / 1.05 for c in (9 / 31, 21 / 63, 8 / 31))  # Iron Dome's
GREEN_LIGHT = tuple(c / 1.05 for c in (12 / 31, 28 / 63, 9 / 31))  # the full-size radar's
SAND = (0.80, 0.66, 0.50)
HULL = (0.66, 0.60, 0.57)
RUST = (0.46, 0.27, 0.13)


def noise(h, w, cells, seed):
    """Smooth noise 0..1, h x w px, `cells` = (rows, columns) of random values, three octaves."""
    rng = np.random.default_rng(seed)
    out, amp = np.zeros((h, w), np.float32), 0.0
    for o in range(3):
        r, c = cells[0] * 2**o + 1, cells[1] * 2**o + 1
        g = rng.random((r, c))
        cols = np.array([np.interp(np.linspace(0, c - 1, w), np.arange(c), row) for row in g])
        at = np.linspace(0, r - 1, h)
        i = np.minimum(at.astype(int), r - 2)
        f = (at - i)[:, None]
        out += ((cols[i] * (1 - f) + cols[i + 1] * f) * 0.5**o).astype(np.float32)
        amp += 0.5**o
    return out / amp


def rust(cv, cells, share, seed, rgb=RUST):
    """`share` of canvas `cv` rusted, in patches of 1 / `cells` of it."""
    n = noise(cv.H, cv.W, cells, seed) + 0.5 * noise(cv.H, cv.W, (cells[0] * 3, cells[1] * 14), seed + 2)
    lim = np.quantile(n, 1.0 - share)
    k = 0.9 * np.clip((n - lim) / 0.25, 0, 1)[:, :, None]
    grain = 0.7 + 0.6 * noise(cv.H, cv.W, (cells[0] * 9, cells[1] * 9), seed + 1)[:, :, None]
    cv.c[:] = np.clip(cv.c * (1 - k) + np.array(rgb, np.float32) * grain * k, 0, 1)


def leaned(kit, build, tilt, pivot):
    """The faces `build()` adds to `kit`, built upright at the origin, leaned back by `tilt` degrees (the top towards
    -y) and moved to `pivot`."""
    before = set(kit.bm.verts)
    build()
    m = Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(tilt), 4, "X")
    bmesh.ops.transform(kit.bm, matrix=m, verts=[v for v in kit.bm.verts if v not in before])


_unwrap = T.unwrap


def square_unwrap(o, **k):
    """targets.py's unwrap with a square image active in every material: Blender stretches the islands by the active
    image's shape, and a decal's is long and narrow."""
    im = bpy.data.images.new("square", 8, 8)
    for m in o.data.materials:
        n = m.node_tree.nodes.new("ShaderNodeTexImage")
        n.name, n.image = "bake_target", im
        m.node_tree.nodes.active = n
    _unwrap(o, **k)


T.unwrap = square_unwrap


def beam(kit, a, b, w, src):
    """A square beam `w` m thick from a to b."""
    kit.rod(a, b, w * math.sqrt(2), src)


# ---------------------------------------------------------------------------------------------------------------
# The EL/M-2084 (MMR). y from the pallet's rear end (0, the power unit) forward to 6.06 (a 20 ft pallet, inferred).

MMR_W, MMR_T, MMR_TILT = 2.63, 0.71, 11.3  # the antenna: width, depth, lean
MMR_AT = (0.0, 4.3, 2.5)  # its lower rear edge
DECK = 1.56
LEGS = (1.59, 1.78, 6.0)  # their x, the rear and the front pair's y


def mmr_sources(ph, green):
    T.paint("green", green, contrast=0.18, size=1.5, rough=0.6)
    T.paint("green_dark", [c * 0.5 for c in green], contrast=0.25, size=1.0)
    T.flat("red", (0.60, 0.06, 0.05))
    T.flat("blue", (0.08, 0.16, 0.50))
    # the antenna's sides: the case's and the radome's joint with its screws, the panels' seams
    cv = T.Canvas(0.5, ph, 160, green, contrast=0.15)
    z = 0.06
    while z < ph:
        cv.circle(0.46, z, 0.008, rgb=(0.62, 0.64, 0.58), dh=1.0)
        cv.circle(0.40, z, 0.008, mul=0.6, dh=1.0)
        z += 0.1
    for k in range(4):
        cv.seam(0.06, 0.05 + k * ph / 4, 0.37, (k + 1) * ph / 4 - 0.05, 0.008)
    T.decal("mmr_side", cv)
    # the radome: plain, a little darker at its edge
    cv = T.Canvas(MMR_W, ph, 100, [c * 1.05 for c in green], contrast=0.04, nsoft=0.2)
    cv.seam(0.0, 0.0, MMR_W, ph, 0.03, mul=0.8)
    T.decal("mmr_face", cv)
    # the back: ribs and hatches
    cv = T.Canvas(MMR_W, ph, 100, [c * 0.8 for c in green], contrast=0.2)
    for k in range(1, 5):
        cv.rect(k * MMR_W / 5 - 0.03, 0.05, k * MMR_W / 5 + 0.03, ph - 0.05, mul=1.15, dh=1.0)
    for k in range(int(ph / 0.65)):
        cv.seam(0.1, 0.1 + k * 0.65, MMR_W - 0.1, 0.65 + k * 0.65, 0.01)
    T.decal("mmr_back", cv)
    # the electronics' drawer under it: two halves, four red latches
    cv = T.Canvas(2.66, 0.45, 200, green, contrast=0.15)
    cv.seam(0.01, 0.01, 1.33, 0.44)
    cv.seam(1.33, 0.01, 2.65, 0.44)
    for x in (0.22, 1.0, 1.62, 2.4):
        cv.circle(x, 0.17, 0.085, rgb=(0.04, 0.04, 0.04), dh=-1.0)
        cv.rect(x - 0.05, 0.18, x + 0.05, 0.205, rgb=(0.70, 0.08, 0.06), dh=1.0)
        cv.rect(x - 0.012, 0.11, x + 0.012, 0.19, rgb=(0.70, 0.08, 0.06), dh=1.0)
    T.decal("mmr_drawer", cv)
    # the control cabinets on the pallet's sides: lids, a row of lamps, labels, a grille
    cv = T.Canvas(2.95, 0.42, 200, green, contrast=0.15)
    for x0, x1 in ((0.01, 1.4), (1.42, 2.94)):
        cv.seam(x0, 0.01, x1, 0.41)
    for k in range(5):
        cv.circle(1.75 + k * 0.09, 0.31, 0.014, rgb=(0.6, 0.1, 0.06) if k % 2 else (0.1, 0.4, 0.12))
    cv.louvres(1.7, 0.06, 2.3, 0.22, 0.035)
    cv.rect(0.45, 0.1, 0.72, 0.2, rgb=(0.65, 0.09, 0.06))
    for x0, y0, x1, y1 in ((2.45, 0.1, 2.75, 0.26), (0.95, 0.1, 1.2, 0.2), (0.12, 0.3, 0.3, 0.34)):
        cv.rect(x0, y0, x1, y1, rgb=(0.75, 0.75, 0.70))
    T.decal("mmr_cabinet", cv)
    # the power unit: its louvred rear and front, its side with the control panel
    cv = T.Canvas(2.0, 1.0, 160, green, contrast=0.15)
    for k in range(3):
        cv.louvres(0.04 + k * 0.65, 0.05, 0.66 + k * 0.65, 0.95, 0.04)
    T.decal("mmr_louvre", cv)
    cv = T.Canvas(1.2, 1.0, 200, green, contrast=0.15)
    cv.seam(0.02, 0.02, 1.18, 0.98)
    cv.rect(0.36, 0.12, 0.96, 0.72, mul=0.7, dh=1.0)
    cv.seam(0.36, 0.12, 0.96, 0.72)
    for i in range(6):
        for j in range(3):
            c = (0.70, 0.70, 0.66) if (i + j) % 3 else (0.6, 0.1, 0.06)
            cv.circle(0.45 + i * 0.085, 0.42 + j * 0.1, 0.016, rgb=c, dh=1.0)
    cv.rect(0.52, 0.18, 0.75, 0.25, rgb=(0.65, 0.09, 0.06))
    T.decal("mmr_panel", cv)


def mmr(ph, strut, paint):
    """The radar in `paint` with an antenna `ph` m high, its two struts hinged `strut` of the way up its back."""
    T.common_sources()
    mmr_sources(ph, paint)
    kit = T.Kit()
    g, w = "green", MMR_W / 2

    def antenna():
        kit.box((-w, 0, 0), (w, 0.5, ph), g, 0.02,
                sides={"+x": "mmr_side", "-x": "mmr_side", "-y": "mmr_back"})
        kit.box((-w + 0.02, 0.5, 0.02), (w - 0.02, MMR_T, ph - 0.02), g, 0.03, sides={"+y": "mmr_face"}, skip=("-y",))
        # its back: the electronics' box with a rail round it, the spine
        kit.box((-0.95, -0.28, 0.52 * ph), (0.8, 0.0, 0.86 * ph), g, 0.03, skip=("+y",))
        for z in (0.6 * ph, 0.7 * ph, 0.8 * ph):
            kit.rod((-0.85, -0.33, z), (-0.35, -0.33, z), 0.04, "green_dark")
        kit.box((-0.14, -0.16, 0.0), (0.14, 0.0, 0.52 * ph), "green_dark", skip=("+y",))
        for s in (-1, 1):
            kit.box((s * w - 0.08, -0.12, strut * ph - 0.1), (s * w + 0.08, 0.06, strut * ph + 0.1), "green_dark")

    T_at = Vector(MMR_AT)
    leaned(kit, antenna, MMR_TILT, T_at)
    r = math.radians(MMR_TILT)
    top = T_at + Vector((0, -math.sin(r) * strut * ph - 0.06, math.cos(r) * strut * ph))
    for s in (-1, 1):  # the struts, in two sleeves each
        a, b = Vector((s * w, top.y - 0.1, 2.0)), Vector((s * w, top.y, top.z))
        m = a.lerp(b, 0.52)
        kit.cyl(a, m, 0.075, g, 10)
        kit.cyl(m, b, 0.05, "green_dark", 8)
    # under it: the drawer, its carrier, the turntable, the machinery behind
    kit.box((-1.33, 4.32, 2.05), (1.33, 5.25, 2.5), g, 0.02, sides={"+y": "mmr_drawer"})
    kit.box((-1.15, 3.6, 1.8), (1.15, 5.15, 2.05), "green_dark", 0.02)
    kit.box((-1.42, 3.55, 1.85), (1.42, 4.0, 2.2), "green_dark", 0.02)
    kit.cyl((0, 4.35, DECK), (0, 4.35, 1.8), 0.95, "green_dark", 20)
    kit.box((-0.6, 2.75, DECK), (0.7, 3.4, 2.15), g, 0.03)
    # the pallet: two beams and cross-members, the cabinets on its sides
    for s in (-1, 1):
        x0, x1 = T._xs(s, 0.62, 0.95)
        kit.box((x0, 0.0, 1.2), (x1, 6.06, DECK), g, 0.02)
        x0, x1 = T._xs(s, 0.95, 1.24)
        kit.box((x0, 1.98, 1.13), (x1, 4.93, 1.55), g, 0.01, sides={"+x": "mmr_cabinet", "-x": "mmr_cabinet"})
        for y in (0.15, 0.75, 1.35):  # the gussets that carry the power unit
            kit.box((x0, y, 1.25), (x1, y + 0.07, DECK), g)
    for y in (0.0, 1.3, 2.6, 5.85):
        kit.box((-0.62, y, 1.22), (0.62, y + 0.2, 1.54), g)
    kit.box((-1.0, -0.3, 1.38), (1.0, 1.45, 1.5), "green_dark")
    # the power unit and the two baskets behind it
    kit.box((-1.0, 0.26, DECK), (1.0, 1.42, 2.56), g, 0.03,
            sides={"+x": "mmr_panel", "-x": "mmr_panel", "-y": "mmr_louvre", "+y": "mmr_louvre"})
    for s in (-1, 1):
        x0, x1 = T._xs(s, 0.18, 0.95)
        for z in (1.45, 1.8, 2.15):
            for a, b in (((x0, -0.32), (x1, -0.32)), ((x0, -0.32), (x0, 0.2)), ((x1, -0.32), (x1, 0.2))):
                kit.rod((*a, z), (*b, z), 0.05, g)
        for p in ((x0, -0.32), (x1, -0.32), ((x0 + x1) / 2, -0.32), (x0, 0.2), (x1, 0.2)):
            kit.rod((*p, 1.45), (*p, 2.15), 0.05, g)
    # the legs on their arms, the antenna's travel rests, the lamps, the cables to the ground
    for sx in (-1, 1):
        for y, y0 in ((LEGS[1], 1.25), (LEGS[2], 5.55)):
            x = sx * LEGS[0]
            beam(kit, (sx * 0.85, y0, 1.62), (x - sx * 0.08, y, 1.12), 0.22, g)
            kit.box((sx * 0.85 - 0.2, y0 - 0.16, 1.5), (sx * 0.85 + 0.2, y0 + 0.16, 1.78), g, 0.03)
            kit.cyl((x, y, 0.72), (x, y, 2.07), 0.125, g, 12)
            kit.cyl((x, y, 0.95), (x, y, 1.05), 0.145, g, 12)
            kit.cyl((x, y, 1.9), (x, y, 2.0), 0.15, "green_dark", 12)
            kit.cyl((x, y, 0.05), (x, y, 0.75), 0.085, "dark", 10)
            kit.rings((x, y, 0.06), (0, 0, 1), [(0, 0.2), (0.1, 0.1)], 10, [g])
            kit.box((x - 0.3, y - 0.3, -0.35), (x + 0.3, y + 0.3, 0.06), "dark", skip=("-z",))  # over a slope
            hose = [(x, y - 0.12, 1.95), (x, y - 0.2, 2.2), (x - sx * 0.15, y - 0.35, 2.22), (sx * 1.0, y - 0.45, 1.6)]
            for a, b in zip(hose, hose[1:]):
                kit.rod(a, b, 0.045, "dark")
        beam(kit, (sx * 0.95, 1.75, 1.5), (sx * 1.0, 2.0, 2.45), 0.17, g)
        kit.box((sx * 1.0 - 0.13, 1.88, 2.4), (sx * 1.0 + 0.13, 2.35, 2.55), g, 0.02)
    for k, c in enumerate(("red", "red", "blue", "blue")):
        kit.cyl((1.1, 2.15 + k * 0.13, 1.55), (1.1, 2.15 + k * 0.13, 1.66), 0.045, c, 8)
    for k in range(3):
        line = [(1.22, 2.6 + 0.12 * k, 1.2), (1.3, 2.75 + 0.15 * k, 0.65), (1.55 + 0.1 * k, 3.1 + 0.2 * k, 0.02)]
        for a, b in zip(line, line[1:]):
            kit.rod(a, b, 0.045, "dark")
    kit.rod((0.95, 4.35, 2.4), (1.3, 4.15, 2.75), 0.06, "steel")  # the hose to the antenna
    return kit


def mmr_iron_dome():
    return [T.bake(mmr(2.7, 0.97, GREEN).obj("mmr_iron_dome"), "mmr_iron_dome")]


def mmr_davids_sling():
    return [T.bake(mmr(4.4, 0.62, GREEN_LIGHT).obj("mmr_davids_sling"), "mmr_davids_sling")]


# ---------------------------------------------------------------------------------------------------------------
# The EL/M-2080S Super Green Pine. Its platform lies across the line of sight: x along it, the array looks along +y.

GP_L, GP_H, GP_T, GP_TILT = 9.0, 3.13, 0.98, 17.2  # the array: length, height, depth, lean
GP_AT = (0.0, 0.06, 1.34)  # its lower rear edge
GP_X, GP_Y, GP_Z = (-5.58, 5.34), (-1.64, 1.14), 0.74  # the platform's ends, sides and top
GP_RIBS = 36  # counted on the photograph


def green_pine_sources():
    T.paint("sand", SAND, contrast=0.12, size=1.5, rough=0.65)
    T.paint("sand_dark", [c * 0.62 for c in SAND], contrast=0.2, size=1.0)
    T.paint("concrete", (0.55, 0.54, 0.51), "Concrete034", 0.4, 2.0, 0.5, 0.9)
    # the platform's top: a non-slip grid
    cv = T.Canvas(2.0, 2.0, 128, SAND, contrast=0.12)
    for k in range(40):
        cv.rect(k * 0.05, 0, k * 0.05 + 0.018, 2.0, mul=0.72, dh=-1.0)
        cv.rect(0, k * 0.05, 2.0, k * 0.05 + 0.018, mul=0.8, dh=-1.0)
    T.source("grid", cv.c, cv.normal(2.0), 2.0, 0.8)
    # the array's ends: a flange with screws, two joints
    cv = T.Canvas(GP_T, GP_H, 120, SAND, contrast=0.12)
    for z in (GP_H * 0.33, GP_H * 0.66):
        cv.rect(0, z, GP_T, z + 0.015, mul=0.45, dh=-1.0)
    cv.rect(0.78, 0, 0.79, GP_H, mul=0.6, dh=-1.0)
    for k in range(24):
        cv.circle(0.7, 0.08 + k * 0.13, 0.009, mul=0.5, dh=1.0)
        cv.circle(0.86, 0.08 + k * 0.13, 0.009, mul=0.5, dh=1.0)
    T.decal("gp_end", cv)
    # its back: four rows of hatches with black handles
    cv = T.Canvas(GP_L, GP_H, 80, [c * 0.95 for c in SAND], contrast=0.12)
    for i in range(8):
        for j in range(4):
            x, z = 0.1 + i * 1.11, 0.1 + j * 0.75
            cv.seam(x, z, x + 1.0, z + 0.68, 0.015)
            for dx in (0.25, 0.75):
                cv.circle(x + dx, z + 0.12, 0.045, rgb=(0.08, 0.07, 0.06), dh=-1.0)
    T.decal("gp_back", cv)
    # the cabinets under the platform, a fan's grille, the plate with round holes
    cv = T.Canvas(1.3, 0.42, 160, SAND, contrast=0.12)
    cv.seam(0.01, 0.01, 1.29, 0.41)
    for x in (0.3, 0.98):
        cv.rect(x - 0.05, 0.24, x + 0.05, 0.33, rgb=(0.05, 0.05, 0.05), dh=1.0)
    T.decal("gp_cabinet", cv)
    cv = T.Canvas(1.2, 0.42, 160, SAND, contrast=0.12)
    for x in (0.32, 0.88):
        cv.circle(x, 0.21, 0.19, rgb=(0.10, 0.09, 0.08), dh=-1.0)
        cv.circle(x, 0.21, 0.19, rgb=SAND, ring=0.015, dh=1.0)
        cv.circle(x, 0.21, 0.05, rgb=SAND, dh=1.0)
        cv.rect(x - 0.19, 0.2, x + 0.19, 0.22, rgb=SAND)
        cv.rect(x - 0.01, 0.02, x + 0.01, 0.4, rgb=SAND)
    T.decal("gp_fans", cv)
    cv = T.Canvas(2.4, 0.32, 160, SAND, contrast=0.12)
    for k in range(6):
        cv.circle(0.35 + k * 0.34, 0.16, 0.07, rgb=(0.05, 0.045, 0.04), dh=-1.0)
    T.decal("gp_holes", cv)
    cv = T.Canvas(0.9, 1.0, 120, SAND, contrast=0.12)
    cv.seam(0.05, 0.05, 0.85, 0.95)
    cv.louvres(0.15, 0.55, 0.75, 0.85)
    T.decal("gp_door", cv)


def prism_x(kit, prof, x0, x1, src, ends=None):
    """The profile [(y, z)], anticlockwise seen from +x, extruded from x0 to x1; `ends`: a decal over its box."""
    ys, zs = [p[0] for p in prof], [p[1] for p in prof]
    n = len(prof)
    uv = [((y - min(ys)) / (max(ys) - min(ys)), (z - min(zs)) / (max(zs) - min(zs))) for y, z in prof]
    kit.face([(x1, *p) for p in prof], ends or src, uv if ends else None)
    kit.face([(x0, *p) for p in prof[::-1]], ends or src, uv[::-1] if ends else None)
    for i in range(n):
        a, b = prof[i], prof[(i + 1) % n]
        kit.face([(x0, *a), (x0, *b), (x1, *b), (x1, *a)], src)


def green_pine():
    T.common_sources()
    green_pine_sources()
    kit = T.Kit()
    s, L = "sand", GP_L / 2

    def array():
        prof = [(0, 0.45), (0.25, 0), (GP_T, 0), (GP_T, GP_H), (0.25, GP_H), (0, GP_H - 0.35)]
        prism_x(kit, prof, -L, L, s, "gp_end")
        pitch = (GP_L - 0.3) / GP_RIBS
        for k in range(GP_RIBS):  # the radome's upright ribs
            x = -L + 0.15 + (k + 0.5) * pitch
            a, b = 0.41 * pitch, 0.33 * pitch
            y0, y1, z0, z1 = GP_T, GP_T + 0.07, 0.05, GP_H - 0.05
            kit.face([(x - b, y1, z0), (x - b, y1, z1), (x + b, y1, z1), (x + b, y1, z0)], s)
            kit.face([(x + b, y1, z0), (x + b, y1, z1), (x + a, y0, z1), (x + a, y0, z0)], s)
            kit.face([(x - a, y0, z0), (x - a, y0, z1), (x - b, y1, z1), (x - b, y1, z0)], s)
            kit.face([(x - b, y1, z1), (x - a, y0, z1), (x + a, y0, z1), (x + b, y1, z1)], s)
            kit.face([(x - a, y0, z0), (x - b, y1, z0), (x + b, y1, z0), (x + a, y0, z0)], s)
        kit.box((-L + 0.05, -0.03, 0.47), (L - 0.05, 0.02, GP_H - 0.38), s, sides={"-y": "gp_back"}, skip=("+y",))

    leaned(kit, array, GP_TILT, GP_AT)
    # the gallery along its back, with its rails
    z, y0, y1 = 2.5, -1.25, -0.3
    kit.box((-4.3, y0, z - 0.08), (4.45, y1, z), "grid", 0)
    for zr in (z + 0.45, z + 0.95):
        kit.rod((-4.3, y0, zr), (4.45, y0, zr), 0.05, s)
        for x in (-4.3, 4.45):
            kit.rod((x, y0, zr), (x, y1 - 0.25, zr), 0.05, s)
    for k in range(8):
        x = -4.3 + k * 1.25
        kit.rod((x, y0, z), (x, y0, z + 0.95), 0.05, s)
        kit.rod((x, y0 + 0.05, z - 0.05), (x, 0.0, z - 0.75), 0.06, s)
    # the turning frame under it: the beam, the plate with holes, the fans, the cabinet at the far end, the ring
    kit.box((-4.6, -0.55, 0.98), (4.65, 0.72, 1.12), s, 0.02)
    for y in (-0.55, 0.62):
        kit.box((-4.6, y, 1.12), (4.65, y + 0.1, 1.2), s)
    kit.box((-1.35, -0.9, 0.95), (1.05, 0.86, 1.27), s, 0.02, sides={"+y": "gp_holes", "-y": "gp_holes"})
    kit.box((3.1, -0.35, 1.12), (4.3, 0.62, 1.5), s, 0.01, sides={"+y": "gp_fans"})
    kit.box((-4.55, -0.35, 1.12), (-4.0, 0.62, 1.75), s, 0.02, sides={"+y": "gp_door", "-y": "gp_door"})
    for x in (-2.6, -0.9, 0.9, 2.6):  # the array's hinges
        kit.box((x - 0.12, -0.1, 1.1), (x + 0.12, 0.55, 1.5), "sand_dark")
        beam(kit, (x, -0.6, 1.15), (x, -0.42, 2.6), 0.12, "sand_dark")
    kit.cyl((0, -0.25, GP_Z), (0, -0.25, 0.98), 1.05, "sand_dark", 24)
    # the platform: the top, the sill, the beams across, the cabinets, the middle's box and its steps
    (x0, x1), (ya, yb) = GP_X, GP_Y
    kit.box((x0, ya, GP_Z - 0.07), (x1, yb, GP_Z), s, sides={"+z": None})
    kit.face([(x0, ya, GP_Z + 0.004), (x1, ya, GP_Z + 0.004), (x1, yb, GP_Z + 0.004), (x0, yb, GP_Z + 0.004)], "grid")
    for y in (ya + 0.35, yb - 0.45):
        kit.box((x0, y, 0.32), (x1, y + 0.12, GP_Z - 0.07), s)
    for k in range(9):
        x = x0 + 0.05 + k * (x1 - x0 - 0.2) / 8
        kit.box((x, ya + 0.05, 0.4), (x + 0.1, yb - 0.05, GP_Z - 0.07), s)
    for x in (2.05, 3.55, -2.95, -4.2, -5.45):
        for y, sd in ((yb - 0.42, "+y"), (ya, "-y")):
            kit.box((x, y, 0.27), (x + 1.2, y + 0.42, GP_Z - 0.075), s, 0.01, sides={sd: "gp_cabinet"})
    for sy, y in ((1, yb), (-1, ya)):
        lo, hi = T._xs(sy, abs(y), abs(y) + 0.3)
        kit.box((-1.5, lo, 0.35), (1.55, hi, 0.72), s, 0.02)
        for x in (-1.25, 1.75):  # the middle jacks
            yj = y + sy * 0.2
            kit.box((x - 0.2, yj - 0.22, 0.42), (x + 0.2, yj + 0.22, 0.95), s, 0.03)
            kit.cyl((x, yj, 0.08), (x, yj, 1.05), 0.08, "steel", 10)
            kit.box((x - 0.32, yj - 0.32, -0.3), (x + 0.32, yj + 0.32, 0.08), s, skip=("-z",))
        for x in (x0 + 0.12, x1 - 0.12):  # the corner jacks on their blocks
            yj = y + sy * 0.12
            kit.cyl((x, yj, 0.2), (x, yj, 1.02), 0.12, s, 12)
            kit.cyl((x, yj, 1.02), (x, yj, 1.1), 0.05, "steel", 8)
            kit.box((x - 0.3, yj - 0.25, -0.35), (x + 0.3, yj + 0.25, 0.2), "concrete", 0.03, skip=("-z",))
        for k in range(3):
            yk = y + sy * (0.25 + 0.22 * k)
            kit.box((-2.35, yk - 0.1, 0.52 - 0.2 * k), (-1.8, yk + 0.1, 0.55 - 0.2 * k), s)
        for x in (-2.35, -1.8):
            beam(kit, (x, y + sy * 0.1, 0.68), (x, y + sy * 0.85, 0.02), 0.05, s)
    # the cooling pipes from the middle to the ground, the black hoses up the near end
    for k in (0, 1):
        x = 0.35 + 0.4 * k
        run = [(x, 1.4, 0.55), (x - 0.05, 1.75, 0.5), (x - 0.2, 2.3, 0.18), (x - 0.25, 3.3, 0.1)]
        for a, b in zip(run, run[1:]):
            kit.cyl(a, b, 0.075, "steel", 8)
    kit.box((-0.15, 3.2, -0.1), (0.85, 3.45, 0.24), "steel", 0.04)
    for k in range(3):
        x = 4.62 + 0.04 * k
        y = -0.12 - 0.16 * k
        run = [(x - 0.2, y - 0.15, 2.3), (x + 0.05, y - 0.1, 1.9), (x + 0.08, y, 1.45), (x - 0.05, y + 0.25, 1.15),
               (x - 0.5, y + 0.4, 1.14)]
        for a, b in zip(run, run[1:]):
            kit.cyl(a, b, 0.06, "dark", 7)
    return [T.bake(kit.obj("green_pine"), "green_pine")]


# ---------------------------------------------------------------------------------------------------------------
# The target barge. y forward (the bow), the water at z 0.

BARGE_L, BARGE_W, BARGE_D, BARGE_RAKE = 30.0, 10.9, 2.7, 3.2  # length, beam, deck height, the bow's rake at the water
BARGE_KNUCKLE = 1.95  # the upright bow's lower edge
BARGE_KEEL = -1.0


def barge_sources():
    side = T.Canvas(BARGE_L, BARGE_D - BARGE_KEEL, 48, HULL, contrast=0.2, nsoft=0.8)
    w = -BARGE_KEEL  # the waterline on the canvas
    side.rect(0, 0, BARGE_L, w + 1.75, rgb=(0.30, 0.31, 0.29))
    n = noise(side.H, side.W, (6, 40), 5)
    low = (side.y < w + 1.75)
    side.c[low] *= (0.75 + 0.6 * n[low])[:, None]
    rust(side, (3, 60), 0.4, 11)
    band = np.clip(1.0 - np.abs(side.y - w - 0.35) / 0.55, 0, 1) * (0.5 + noise(side.H, side.W, (3, 60), 21))
    side.c[:] = side.c * (1 - np.clip(band, 0, 1)[:, :, None]) + np.array((0.40, 0.20, 0.10)) * np.clip(
        band, 0, 1)[:, :, None]
    run = noise(side.H, side.W, (2, 220), 31) > 0.70  # rust running down from the deck's edge
    side.c[run & (side.y > w + 0.6)] = side.c[run & (side.y > w + 0.6)] * 0.45 + np.array(RUST) * 0.5
    for k in range(1, 12):
        side.rect(k * BARGE_L / 12, 0, k * BARGE_L / 12 + 0.03, BARGE_D + w, mul=0.75, dh=-1.0)
    side.rect(0, 0, BARGE_L, w + 0.22, rgb=(0.07, 0.075, 0.06))  # wet and overgrown at the waterline
    T.decal("hull_side", side, 1.5, 0.75)
    deck = T.Canvas(BARGE_W, BARGE_L, 48, (0.50, 0.46, 0.43), contrast=0.35, nsoft=0.8)
    for k in range(1, 13):
        deck.rect(0, k * BARGE_L / 13, BARGE_W, k * BARGE_L / 13 + 0.03, mul=0.7, dh=1.0)
    for k in range(1, 4):
        deck.rect(k * BARGE_W / 4, 0, k * BARGE_W / 4 + 0.03, BARGE_L, mul=0.7, dh=1.0)
    rust(deck, (24, 9), 0.7, 41)
    T.decal("deck", deck, 1.5, 0.8)
    end = T.Canvas(BARGE_W, 4.6, 48, (0.20, 0.20, 0.19), contrast=0.3)
    rust(end, (4, 8), 0.3, 51)
    T.decal("hull_rake", end, 1.5, 0.8)
    T.paint("foam", (0.62, 0.70, 0.74), contrast=0.5, size=1.0, rough=0.5)
    T.paint("hull", HULL, contrast=0.35, size=2.0, rough=0.75)
    for name, rgb, share, seed in (("box_rust", (0.62, 0.55, 0.45), 0.85, 61), ("box_grey", (0.55, 0.58, 0.60), 0.15, 71)):
        for part, w in (("side", 6.06), ("end", 2.44), ("door", 2.44)):
            cv = T.Canvas(w, 2.59, 80, rgb, contrast=0.2)
            if part == "door":
                cv.seam(0.08, 0.12, 1.22, 2.5)
                cv.seam(1.22, 0.12, 2.36, 2.5)
                for x in (0.45, 0.95, 1.5, 2.0):
                    cv.rect(x, 0.1, x + 0.04, 2.52, mul=1.2, dh=1.5)
            else:
                x = 0.12
                while x < w - 0.2:  # the corrugated sheet
                    cv.rect(x, 0.16, x + 0.07, 2.45, mul=1.12, dh=1.0)
                    cv.rect(x + 0.07, 0.16, x + 0.11, 2.45, mul=0.72)
                    x += 0.28
            rust(cv, (2, 12), share, seed)
            cv.rect(0, 0, w, 0.13, mul=0.6)
            cv.rect(0, 2.49, w, 2.59, mul=0.7)
            T.decal("%s_%s" % (name, part), cv, 2.0, 0.8)
        T.paint(name, rgb, contrast=0.5, size=2.0, rough=0.8)


def container(kit, x, y, z, src):
    """A 20 ft container lying across the deck, its door to the right."""
    kit.box((x - 3.03, y - 1.22, z + 0.02), (x + 3.03, y + 1.22, z + 2.61), src, 0.0,
            sides={"-y": src + "_side", "+y": src + "_side", "-x": src + "_end", "+x": src + "_door"}, skip=("-z",))
    for sx in (-1, 1):  # its corner posts
        for sy in (-1, 1):
            cx, cy = x + sx * 2.98, y + sy * 1.17
            kit.box((cx - 0.08, cy - 0.08, z), (cx + 0.08, cy + 0.08, z + 2.63), "box_rust")


def target_barge():
    T.common_sources()
    barge_sources()
    kit = T.Kit()
    L, W, D = BARGE_L / 2, BARGE_W / 2, BARGE_D
    slope = L - BARGE_RAKE * (BARGE_KNUCKLE - BARGE_KEEL) / BARGE_KNUCKLE  # the rake carried on under the water
    prof = [(-slope, BARGE_KEEL), (slope, BARGE_KEEL), (L, BARGE_KNUCKLE), (L, D), (-L, D), (-L, BARGE_KNUCKLE)]
    uv = [((y + L) / BARGE_L, (z - BARGE_KEEL) / (D - BARGE_KEEL)) for y, z in prof]
    kit.face([(W, *p) for p in prof], "hull_side", uv)
    kit.face([(-W, *p) for p in prof[::-1]], "hull_side", uv[::-1])
    full = [(0, 0), (1, 0), (1, 1), (0, 1)]
    kit.face([(-W, -L, D), (W, -L, D), (W, L, D), (-W, L, D)], "deck", full)
    for s in (-1, 1):
        kit.face([(s * W, s * L, BARGE_KNUCKLE), (-s * W, s * L, BARGE_KNUCKLE), (-s * W, s * L, D), (s * W, s * L, D)],
                 "hull")
        kit.face([(s * W, s * slope, BARGE_KEEL), (-s * W, s * slope, BARGE_KEEL), (-s * W, s * L, BARGE_KNUCKLE),
                  (s * W, s * L, BARGE_KNUCKLE)], "hull_rake", full)
        # the rubbing bars: round the deck's edge and lower on the sides
        x0, x1 = T._xs(s, W - 0.02, W + 0.09)
        kit.box((x0, -L, D - 0.22), (x1, L, D - 0.02), "hull", 0.03)
        kit.box((x0, -L + 0.6, 1.62), (x1, L - 0.6, 1.76), "hull", 0.03)
        kit.box((x0, -L + 2.6, 0.42), (x1, L - 2.6, 0.55), "box_rust", 0.03)
        y0, y1 = T._xs(s, L - 0.02, L + 0.09)
        kit.box((-W - 0.09, y0, D - 0.22), (W + 0.09, y1, D - 0.02), "hull", 0.03)
        for y in (-13.6, -9.3, -4.5, 4.5, 9.3, 13.6):  # bollards in pairs along the edge
            for dy in (-0.35, 0.35):
                kit.cyl((s * (W - 0.5), y + dy, D), (s * (W - 0.5), y + dy, D + 0.42), 0.17, "hull", 10)
                kit.cyl((s * (W - 0.5), y + dy, D + 0.36), (s * (W - 0.5), y + dy, D + 0.44), 0.21, "hull", 10)
        for y in (-14.75, 14.75):  # the towing chocks
            for x in (s * 1.9, s * 4.3):
                kit.box((x - 0.55, y - 0.1, D), (x - 0.35, y + 0.1, D + 0.36), "hull", 0.03)
                kit.box((x + 0.35, y - 0.1, D), (x + 0.55, y + 0.1, D + 0.36), "hull", 0.03)
                kit.box((x - 0.55, y - 0.1, D + 0.36), (x + 0.55, y + 0.1, D + 0.52), "hull", 0.04)
        kit.cyl((s * (W - 1.0), -12.5, D + 0.22), (s * (W - 1.0), 12.5, D + 0.22), 0.07, "hull", 8)  # the fuel pipes
        for y in (-7.0, 0.0, 7.0):
            kit.box((s * (W - 1.0) - 0.12, y - 0.12, D), (s * (W - 1.0) + 0.12, y + 0.12, D + 0.38), "hull", 0.02)
            kit.cyl((s * (W - 1.0), y, D + 0.38), (s * (W - 1.0), y, D + 0.62), 0.04, "box_rust", 6)
            kit.cyl((s * (W - 1.0), y, D + 0.6), (s * (W - 1.0), y, D + 0.64), 0.16, "box_rust", 8)
    # the foam where the water laps at the hull: a ragged flat strip round the waterline
    wl, step = L - BARGE_RAKE, 0.9
    ring = [(W, -wl + k * step) for k in range(int(2 * wl / step))] + [(W - k * step, wl) for k in range(int(2 * W / step))]
    ring += [(-x, -y) for x, y in ring]
    rng = np.random.default_rng(81)
    out = [(x * (1 + rng.uniform(0.02, 0.09)), y * (1 + rng.uniform(0.01, 0.04))) for x, y in ring]
    for i, (a, b) in enumerate(ring):
        j = (i + 1) % len(ring)
        kit.face([(a, b, 0.04), (*out[i], 0.03), (*out[j], 0.03), (*ring[j], 0.04)], "foam")
    container(kit, -0.5, -11.6, D, "box_rust")
    container(kit, 0.6, 11.6, D, "box_grey")
    b = kit.obj("target_barge")
    T.bake(b, "target_barge", size=2048)
    return [b]


T.MODELS = {f.__name__: f for f in (mmr_iron_dome, mmr_davids_sling, green_pine, target_barge)}
T.ORIGIN = {"target_barge": (0.0, 0.0)}
T.LICENCE = T.LICENCE.replace("targets.py (modern-iaf/docs/campaign-plan.md section 16.10)",
                              "israel_radars.py (docs/ai.md section 27.6)")
CC0 = "Metal016, Rubber004"
T.EXTRA = {
    "mmr_iron_dome": ("EL/M-2084 radar, Iron Dome's (M-MMR)", "", CC0, ""),
    "mmr_davids_sling": ("EL/M-2084 radar, David's Sling's", "", CC0, ""),
    "green_pine": ("EL/M-2080S Super Green Pine radar", "", CC0 + ", Concrete034", ""),
    "target_barge": ("Target barge", "", CC0, ""),
}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for n in args[1:] or T.MODELS:
        T.export(n, args[0])
