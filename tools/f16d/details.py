# The small details of the F-16s' 3D cockpit in Modern IAF (modern-iaf/docs/cockpit.md §5.16; shared/cockpit/
# cockpit3d_details.gd), beside f16.glb, which it only reads. Blender 5 with Cycles, `basisu` and ImageMagick:
#   blender -b --python-exit-code 1 --python tools/f16d/details.py -- shared/extra/models/cockpit3d/f16.glb [part ...]
# Parts (all without one), each its own files:
#   parts    f16_details.glb: a head over every screw the panel sheets print (SCREWS), the fittings and cables of a
#            front seat's right wall and glareshield (fittings), the dials' glass;
#   wear     f16_wear.ktx2, on the model's second UV set (its baked light's): R the plates' greys and the thin shade
#            where a box meets its panel, G dust, B paint worn off the edges (worn_edges: most); f16_grain.png: the paint's fine scuffs;
#   seat     f16_seat_folds.ktx2: the seat's sheet with folds in its cloth and belts (SEAT_PNG=<the model's seat_sheet
#            as a PNG> in the environment: Blender does not read its BC7 blocks);
#   glass    f16_glass.png: what a glass on the panel mirrors (the pilot, the seat, the canopy's frame).
# A new f16.glb build needs a new run: the parts lie on its surfaces, the wear on its UVs.
import json
import math
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "plane"))
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from glb_ktx2 import read_glb, write_glb  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402
from mathutils.kdtree import KDTree  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1:]
GLB = os.path.abspath(ARGS[0])
BASE = GLB[:-4]
PARTS = ARGS[1:] or ["parts", "wear", "seat", "glass"]
EYE = np.array(json.load(open(BASE + ".json"))["eye"])
RNG = np.random.default_rng(16)
DTYPE = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

# The screws the sheets print, [x, y] in the sheet's px, by the sheet (a word of its materials' names): the countersunk
# cross heads and the consoles' quarter-turn fasteners with a slot. Each keeps the place the sheet gives it.
CONSOLE = {
    "cross": [[74, 157], [183, 159], [231, 330], [150, 509], [64, 716], [374, 111], [496, 111], [433, 331], [493, 493],
              [433, 635], [680, 389], [850, 389], [859, 557], [672, 689], [867, 625], [424, 886], [372, 988], [378, 1033],
              [909, 22], [951, 124], [951, 228], [619, 333], [764, 333], [909, 333], [93, 1117], [84, 1421], [304, 1194],
              [188, 1352], [632, 1217], [633, 1378], [821, 1345], [547, 1593], [766, 1763], [734, 742], [887, 886]],
    "slot": [[81, 42], [213, 42], [82, 413], [213, 413], [86, 468], [214, 468], [86, 838], [219, 838], [340, 55],
             [523, 55], [340, 160], [523, 160], [343, 252], [523, 252], [343, 724], [522, 724], [343, 850], [522, 851],
             [347, 1043], [520, 1043], [576, 47], [576, 91], [948, 47], [949, 91], [576, 257], [948, 257], [577, 301],
             [947, 301], [576, 409], [949, 409], [576, 543], [948, 542], [576, 671], [949, 644], [948, 763], [949, 870],
             [577, 762], [577, 870], [576, 959], [948, 959], [576, 1039], [948, 1039], [206, 1115], [289, 1113],
             [369, 1115], [561, 1115], [41, 1137], [141, 1139], [27, 1407], [141, 1407], [204, 1489], [289, 1489],
             [369, 1487], [558, 1487], [652, 1115], [816, 1112], [650, 1485], [817, 1485], [912, 1118], [909, 1483],
             [547, 1539], [762, 1539], [547, 1913], [760, 1913], [848, 1540], [924, 1540], [849, 1911], [929, 1909],
             [468, 1538], [468, 1911]],
}


def montage(size, scale, at, points):
    return [[(x - at[0]) * size / scale, (y - at[1]) * size / scale] for x, y in points]


def aux(at, points):
    return montage(1024, 1000 / 1.04348, [a / 1.04348 for a in at], points)


GEAR = [[348, 52], [127, 279], [426, 236], [222, 387], [426, 387]]
GEAR_SLOT = [[222, 69], [58, 373], [499, 392], [510, 17]]
CMDS = [[354, 446], [199, 543], [493, 541], [199, 659], [327, 658], [493, 658], [422, 695], [32, 553], [120, 553],
        [32, 751], [120, 751]]
CMDS_SLOT = [[171, 468], [520, 468], [171, 630], [520, 630], [171, 740], [520, 717]]
AUX = [[540, 67], [775, 67], [540, 229], [775, 230], [623, 341], [785, 341], [623, 574], [785, 574], [884, 227],
       [198, 925], [517, 857], [628, 787], [753, 787], [628, 948], [753, 948], [813, 787], [939, 948]]
SCREWS = {
    "MLU-left_console": {"cross": CONSOLE["cross"] + [[442, 1155], [572, 1192], [357, 1338], [460, 1449], [97, 1659],
                                                     [392, 1638], [201, 1759], [645, 947], [882, 947], [645, 1049],
                                                     [882, 1049]],
                         "slot": CONSOLE["slot"] + [[93, 1539], [91, 1911]]},
    "B50-left_console": {"cross": CONSOLE["cross"] + [[465, 1141], [372, 1255], [574, 1409], [220, 1586], [375, 1586],
                                                     [376, 1852], [220, 1866], [815, 1048]],
                         "slot": CONSOLE["slot"] + [[200, 1539], [196, 1911]]},
    "right_console": {
        "cross": [[926, 82], [699, 247], [52, 325], [366, 325], [298, 389], [136, 483], [594, 477], [790, 497],
                  [873, 373], [506, 578], [402, 573], [281, 563], [140, 671], [425, 563], [312, 697], [667, 665],
                  [495, 767], [744, 833], [878, 833], [622, 843], [942, 843], [942, 1175], [623, 1175], [743, 1185],
                  [877, 1186], [836, 1347], [671, 1428], [766, 1567], [977, 1300], [926, 1586], [813, 1767],
                  [992, 1841], [901, 2014]],
        "slot": [[884, 42], [917, 413], [27, 282], [400, 305], [26, 397], [399, 398], [26, 503], [397, 503], [454, 252],
                 [827, 252], [455, 577], [826, 577], [455, 677], [827, 677], [454, 759], [827, 759], [882, 456],
                 [917, 775], [393, 824], [545, 824], [648, 820], [779, 822], [929, 821], [391, 1191], [547, 1190],
                 [648, 1194], [777, 1194], [930, 1194], [396, 1249], [576, 1249], [669, 1245], [859, 1244], [943, 1245],
                 [393, 1615], [575, 1614], [667, 1619], [859, 1619], [975, 1618], [398, 1657], [453, 1657], [574, 1656],
                 [629, 1656], [574, 2028], [629, 2028], [715, 1658], [743, 2025], [834, 1658], [973, 1656], [834, 2030],
                 [973, 2030]]},
    "MLU-left_right": {"cross": aux([4, 4], GEAR + AUX), "slot": aux([4, 4], GEAR_SLOT)},
    "B50-left_right": {"cross": aux([4, 4], GEAR + CMDS), "slot": aux([4, 4], GEAR_SLOT + CMDS_SLOT)},
    "blck50-panels1": {"cross": aux([4 - 1012, 4 - 1009], []) + montage(
        1024, 958.3, [970, 970], [[1644, 985], [1732, 985], [1644, 1175], [1732, 1175], [1827, 1058], [1896, 1380],
                                  [1719, 1270], [1578, 1444], [1719, 1444]]), "slot": []},
    "mfd_mount": {"cross": montage(1024, 958.3, [4, 970], [[48, 1009], [919, 1009], [48, 1873], [914, 1873]]),
                  "slot": []},
    "ac_adi.png": {"cross": montage(512, 400, [4, 54], [[24, 75], [385, 75], [24, 432], [382, 432]]), "slot": []},
    "fuel-qty-sel": {"cross": montage(512, 500, [895, 4], [[1102, 66], [1046, 460]]), "slot": []},
    "aoa-mount": {"cross": montage(512, 500, [1303, 4], [[1428, 29], [1428, 470]]), "slot": []},
    "asi-mount": {"cross": montage(256, 400, [1636, 54], [[1656, 75], [2015, 75], [1656, 432], [2015, 432]]),
                  "slot": []},
    "chronometer-mount": {"cross": montage(256, 400, [4, 562], [[34, 590], [376, 587], [376, 934]]),
                          "slot": montage(256, 400, [4, 562], [[45, 924]])},
    "instr2": {"cross": montage(512, 500, [487, 512], [[566, 533], [713, 533], [566, 955], [713, 955]]), "slot": []},
    "stdby-adi.png": {"cross": montage(256, 400, [820, 562], [[849, 588], [1191, 587], [849, 930], [1191, 930]]),
                      "slot": []},
    "ac_rwr.png": {"cross": montage(256, 400, [1228, 562], [[1603, 585], [1255, 933], [1603, 933]]), "slot": []},
}
# A head's radius (m): the F-16's console fasteners and the instruments' screws, from the sheets (10 and 14 px of 0.36
# mm a px on the consoles).
RADIUS = {"cross": 0.0034, "slot": 0.0049}
# The parts behind a glass or lit by themselves: no dust, no wear, their own grey.
CLEAN = re.compile(r"instruments|adi|asi-mach|aoa-gauge|vsi-gauge|chronograph|alt|compass|ehsi-display|rwr|display_off|"
                   r"icp_controls|stick|faces1|plain_20|navFreq|fuelAL|lamp_|EYEBROW")


def load():
    """Every primitive of the model in its own frame (x right, y up, z aft): per triangle corner."""
    doc, blob = read_glb(GLB)

    def acc(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        dt, w = np.dtype(DTYPE[a["componentType"]]), WIDTH[a["type"]]
        at, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", dt.itemsize * w)
        raw = np.frombuffer(bytes(blob[at:at + step * (a["count"] - 1) + dt.itemsize * w]), np.uint8)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], dt.itemsize * w), (step, 1))
        return rows.copy().view(dt).reshape(a["count"], w)

    out = []
    root = next(n for n in doc["nodes"] if n["name"] == "f16_cockpit3d")
    for c in root["children"]:
        n = doc["nodes"][c]
        if "mesh" not in n:
            continue
        x, y, z, w = n.get("rotation", [0, 0, 0, 1])
        turn = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                         [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        for p in doc["meshes"][n["mesh"]]["primitives"]:
            at = p["attributes"]
            idx = acc(p["indices"]).reshape(-1, 3).astype(int)
            uv2 = acc(at["TEXCOORD_1"])[idx].astype(float) if "TEXCOORD_1" in at else None
            out.append({"node": n["name"], "mat": doc["materials"][p["material"]]["name"],
                        "P": acc(at["POSITION"])[idx] @ turn.T + np.array(n.get("translation", [0, 0, 0]), float),
                        "N": acc(at["NORMAL"])[idx] @ turn.T,
                        "uv": acc(at["TEXCOORD_0"])[idx].astype(float) if "TEXCOORD_0" in at else None, "uv2": uv2})
    return doc, blob, out


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def noise(shape, cells, seed, wrap=True):
    """Smooth value noise, 0 to 1, tiling."""
    r = np.random.default_rng(seed).random((cells[0], cells[1]))
    y, x = [np.linspace(0, c, n, endpoint=False) for c, n in zip(cells, shape)]
    yi, xi = y.astype(int), x.astype(int)
    fy, fx = [(t - t.astype(int)) for t in (y, x)]
    fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None, :]
    a, b = r[yi][:, xi], r[yi][:, (xi + 1) % cells[1]]
    c, d = r[(yi + 1) % cells[0]][:, xi], r[(yi + 1) % cells[0]][:, (xi + 1) % cells[1]]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * x ** (1 / 2.4) - 0.055)


def png(arr):
    a = np.round(np.clip(arr, 0, 1) * 255).astype(np.uint8)
    kind = {1: "gray", 3: "rgb", 4: "rgba"}[a.shape[2]]
    return subprocess.run(["magick", "-size", f"{a.shape[1]}x{a.shape[0]}", "-depth", "8", f"{kind}:-",
                           "-define", "png:compression-level=9", "png:-"], input=a.tobytes(), capture_output=True,
                          check=True).stdout


# --- the details' sheet: 1024 x 512: 8 cross heads, 8 slotted ones, 8 paints with their shade downward ---
SHEET = (512, 1024)
# Their level is the panel sheets', which the cockpit's fill lifts: the photograph's mid grey beside the black consoles.
PAINTS = {"black": (0.007, 0.007, 0.0075), "grey": (0.034, 0.035, 0.036), "steel": (0.060, 0.060, 0.058),
          "hose": (0.010, 0.019, 0.012), "cable": (0.007, 0.007, 0.0075), "rubber": (0.005, 0.005, 0.0055),
          "clamp": (0.030, 0.028, 0.020), "chrome": (0.10, 0.10, 0.097)}


def head(kind, k):
    n = 128
    y, x = (np.mgrid[0:n, 0:n] + 0.5 - n / 2) / (n / 2 / 1.12)
    r = np.hypot(x, y)
    if kind == "cross":
        arm = np.minimum(np.where(abs(x) < 0.5 - 0.0, abs(y), 9), np.where(abs(y) < 0.5, abs(x), 9))
        slot = 1 - step(0.075, 0.15, arm + 0.10 * np.maximum(r - 0.3, 0))
    else:
        slot = (1 - step(0.09, 0.13, abs(y))) * (r < 0.88)
    worn = [0.25, 0.75, 0.45, 0.95, 0.35, 0.6, 0.15, 0.85][k]
    grime = noise((n, n), (9, 9), 50 + k) * 0.6 + noise((n, n), (31, 31), 70 + k) * 0.4
    # Bare steel where a driver and a cloth rub: the slot's lips and the rim.
    lip = step(0.02, 0.25, slot) * (1 - step(0.55, 0.95, slot)) + 0.6 * np.exp(-((r - 0.84) / 0.07) ** 2)
    if kind == "slot":
        lip = np.maximum(lip, 0.7 * np.exp(-((abs(y) - 0.15) / 0.05) ** 2) * (r < 0.85))
    bare = np.clip(lip * (0.35 + worn) * step(0.55 - 0.45 * worn, 0.8, grime + 0.15) + 0.35 * worn * (grime > 0.5), 0, 1)
    col = np.array([0.045, 0.045, 0.047]) * (1 - bare[..., None]) + np.array([0.36, 0.35, 0.33]) * bare[..., None]
    col = col * (1 - 0.85 * slot[..., None]) * (1 - 0.8 * step(0.88, 0.96, r))[..., None]
    alpha = np.where(r < 1.0, 1.0, 0.75 * (1 - step(1.0, 1.11, r)))
    return np.dstack([srgb(col), alpha])


SHEET_K = 6  # the paints stand this much brighter in the sheet, and the material takes it off: dark S3TC blocks band


def paint(name, seed):
    n = 128
    c = np.array(PAINTS[name]) * SHEET_K
    shade = (0.12 + 0.88 * (1 - (np.arange(n) + 0.5) / n))[:, None]  # v: the shade, dark at its foot
    g = 0.9 + 0.4 * noise((n, n), (16, 16), seed) * noise((n, n), (50, 50), seed + 1)
    if name in ("hose", "cable"):
        u = np.arange(n)[None, :] / n
        g = g * (0.65 + 0.35 * (0.5 + 0.5 * np.sin(u * 2 * math.pi * 16)))
    if name in ("black", "grey", "clamp"):
        g = np.where(noise((n, n), (60, 60), seed + 2) > 0.93, g * 2.2, g)
    return np.dstack([srgb(c * (g * shade)[..., None]), np.ones((n, n))])


def sheet():
    col = np.zeros((*SHEET, 4))
    for i in range(8):
        for row, kind in enumerate(("cross", "slot")):
            at = np.s_[row * 128:row * 128 + 128, i * 128:i * 128 + 128]
            col[at] = head(kind, i)
    for i, name in enumerate(PAINTS):
        col[384:512, i * 128:i * 128 + 128] = paint(name, 120 + 5 * i)
    return png(col)


# --- the geometry ---
class Mesh:
    def __init__(self):
        self.rows, self.tris, self.n = [], [], 0

    def add(self, pos, nor, uv, tris, below=None):
        k = len(pos)
        below = np.zeros((k, 2)) if below is None else np.broadcast_to(below, (k, 2))
        self.rows.append(np.hstack([pos, nor, uv, below]).astype(np.float32))
        self.tris.append(np.asarray(tris) + self.n)
        self.n += k


def to_eye(p, n):
    return n if np.dot(EYE - p, n) > 0 else -n


def seen_from_seat(tree, p):
    hit = tree.ray_cast(Vector(p), Vector(EYE - p).normalized())
    return hit[0] is None


def hidden(uv2):
    """No light reaches this place (the model's baked light): under another part."""
    y, x = np.clip((np.array(uv2)[::-1] * len(LIGHT)).astype(int), 0, len(LIGHT) - 1)
    return LIGHT[y, x] < 0.15


def screws(prims, out):
    count, placed = {}, []
    for m in prims:
        spec = next((v for k, v in SCREWS.items() if k in m["mat"]), None)
        if spec is None or m["uv"] is None or m["uv2"] is None or not (m["node"] == "f16_cockpit3d_body"):
            continue
        size = SIZE_OF[m["mat"]]
        for t in range(len(m["P"])):
            uv, p = m["uv"][t] * size, m["P"][t]
            e1, e2 = uv[1] - uv[0], uv[2] - uv[0]
            det = e1[0] * e2[1] - e1[1] * e2[0]
            if abs(det) < 30:
                continue
            lo, hi = uv.min(0), uv.max(0)
            for kind in ("cross", "slot"):
                for x, y in spec[kind]:
                    # the sheet repeats: the copy of the screw nearest the triangle
                    q = np.array([x, y]) + np.floor(((lo + hi) / 2 - [x, y]) / size + 0.5) * size
                    d = q - uv[0]
                    a, b = (d[0] * e2[1] - d[1] * e2[0]) / det, (e1[0] * d[1] - e1[1] * d[0]) / det
                    if a < 0 or b < 0 or a + b > 1:
                        continue
                    du = (p[1] - p[0]) * e2[1] / det - (p[2] - p[0]) * e1[1] / det  # m a px along u
                    if not 0.00005 < np.linalg.norm(du) < 0.0008:
                        continue
                    c = p[0] + a * (p[1] - p[0]) + b * (p[2] - p[0])
                    uv2 = m["uv2"][t]
                    below = uv2[0] + a * (uv2[1] - uv2[0]) + b * (uv2[2] - uv2[0])
                    if hidden(below) or any(np.linalg.norm(c - o) < 0.005 for o in placed):
                        continue
                    n = to_eye(c, unit(np.cross(p[1] - p[0], p[2] - p[0])))
                    placed.append(c)
                    turn = RNG.random() * 2 * math.pi
                    u = unit(du)
                    w = np.cross(n, u)
                    u, w = u * math.cos(turn) + w * math.sin(turn), w * math.cos(turn) - u * math.sin(turn)
                    r = RADIUS[kind] * (0.72 if "mount" not in m["mat"] and "console" not in m["mat"] else 0.9)
                    r = RADIUS[kind] if kind == "slot" else r
                    r *= 1.12
                    k = int(RNG.integers(8))
                    s = np.array([[-1, -1], [1, -1], [1, 1], [-1, 1]])
                    tile = (np.array([k, 0 if kind == "cross" else 1]) + (s * [1, -1] + 1) / 2) * [1 / 8, 1 / 4]
                    out.add(c + n * 0.0004 + r * (s[:, :1] * u + s[:, 1:] * w), np.tile(n, (4, 1)), tile,
                            [[0, 1, 2], [0, 2, 3]], below)
                    count[m["mat"]] = count.get(m["mat"], 0) + 1
    print("screws", len(placed), count)


# The plates whose edges hands and boots rub: words of the material.
RUBBED = re.compile("panelsMinor|plain_4|sill_lip|sill$|sill_wall|seal|console|mount|ac_panels.png|instr|adi.png|fuel-qty|"
                    "ehsi-details|plain_3|plain_1$|icp_panel|panels1|display_off|rwr.png")


def edges(prims):
    """The model's convex edges that can be seen from the seat: [end, end, the seen face's normal, into the face,
    its material]."""
    P, U, mats = [], [], []
    for m in prims:
        if m["uv2"] is None or m["node"].startswith("HUD_") or CLEAN.search(m["mat"]) or m["node"].startswith("lamp_"):
            continue
        P.append(m["P"])
        U.append(m["uv2"])
        mats += [(m["node"], m["mat"])] * len(m["P"])
    P, U = np.concatenate(P), np.concatenate(U)
    _, weld = np.unique(np.round(P.reshape(-1, 3) / 0.0004).astype(int), axis=0, return_inverse=True)
    weld = weld.reshape(-1, 3)
    N = unit(np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]))
    by = {}
    for t in range(len(P)):
        for i in range(3):
            a, b = weld[t, i], weld[t, (i + 1) % 3]
            if a != b:
                by.setdefault((min(a, b), max(a, b)), []).append((t, i))
    out = []
    for users in by.values():
        for t, i in users:
            a, b, apex = P[t, i], P[t, (i + 1) % 3], P[t, (i + 2) % 3]
            n = to_eye(apex, N[t])
            if np.dot(unit(EYE - (a + b) / 2), n) < 0.08:
                continue
            others = [s for s, _ in users if s != t and abs(np.dot(N[s], N[t])) < 0.85]
            flat = any(s != t and abs(np.dot(N[s], N[t])) >= 0.85 for s, _ in users)
            if flat or (len(users) > 1 and not others):
                continue
            if others and all(np.dot(P[s].mean(0) - (a + b) / 2, n) > -1e-4 for s in others):
                continue  # an inner corner
            along = unit(b - a)
            into = apex - a - np.dot(apex - a, along) * along
            out.append((a, b, n, unit(into), np.linalg.norm(into), mats[t],
                        0.94 * (U[t, i] + U[t, (i + 1) % 3]) / 2 + 0.06 * U[t, (i + 2) % 3]))
    return out


def worn_edges(found, tree):
    """Those of the edges that hands and boots rub, in the pilot's sight."""
    out = []
    for e in found:
        a, b, n, into, room, (node, mat), below = e
        mid = (a + b) / 2
        if (node != "f16_cockpit3d_body" or not RUBBED.search(mat) or np.linalg.norm(b - a) < 0.014 or room < 0.003
                or hidden(below) or mid[1] < 0.02 or np.linalg.norm(mid - EYE) > 1.25
                or not seen_from_seat(tree, mid + n * 0.002 + into * 0.001)):
            continue
        if any(math.hypot(mid[0] - x, mid[1] - y) < r + 0.006 for x, y, r in DIALS):
            continue  # a dial's rim: light ticks there would read as its marks
        out.append(e)
    return out


def distance(found, p):
    """From each of the places `p` to the nearest of the edges (m)."""
    pts = []
    for a, b, *_ in found:
        k = max(int(np.linalg.norm(b - a) / 0.0015), 1)
        pts.append(a + (b - a) * (np.arange(k)[:, None] + 0.5) / k)
    pts = np.concatenate(pts)
    kd = KDTree(len(pts))
    for i, q in enumerate(pts):
        kd.insert(q, i)
    kd.balance()
    return np.array([kd.find(q)[2] for q in p])


# --- the fittings ---
def swatch(name, u, shade):
    i = list(PAINTS).index(name)
    return np.column_stack([(i + 0.04 + 0.92 * np.clip(u, 0, 1)) / 8, 0.75 + 0.25 * (0.02 + 0.96 * (1 - shade))])


class Fit:
    """Solids laid in a frame of their own (origin, right, up, out)."""

    def __init__(self, out, tree):
        self.out, self.tree = out, tree

    def shade(self, p, n):
        d = []
        for q, m in zip(p, n):
            t = np.cross(m, [0.3, 0.9, 0.2])
            t = unit(t)
            s = np.cross(m, t)
            open_, k = 0, 10
            for i in range(k):
                z = math.sqrt(1 - (i + 0.5) / k)
                f = i * 2.39996
                r = math.sqrt(1 - z * z)
                v = m * z + t * r * math.cos(f) + s * r * math.sin(f)
                hit = self.tree.ray_cast(Vector(q + m * 0.0015), Vector(v), 0.10)
                open_ += 1.0 if hit[0] is None else min(hit[3] / 0.10, 1.0)
            d.append(open_ / k)
        # the light comes from the canopy above
        return np.array(d) * (0.12 + 0.88 * step(-0.7, 0.9, np.array(n)[:, 1]))

    def mesh(self, pos, nor, u, name, tris, even=False):
        pos, nor = np.array(pos, float), unit(np.array(nor, float))
        # the glTF's faces turn as their normals point
        t = np.array(tris)
        flip = np.einsum("ij,ij->i", np.cross(pos[t[:, 1]] - pos[t[:, 0]], pos[t[:, 2]] - pos[t[:, 0]]), nor[t[:, 0]]) < 0
        t[flip] = t[flip][:, ::-1]
        shade = self.shade(pos, nor)
        self.out.add(pos, nor, swatch(name, u, np.full(len(pos), shade.mean()) if even else shade), t)

    def tube(self, path, r, name, sides=8, caps=True, coil=None):
        path = np.array(path, float)
        r = np.broadcast_to(r, len(path)).astype(float)
        d = unit(np.gradient(path, axis=0))
        ref = unit(np.cross(d[0], [0.21, 0.97, 0.13]))
        pos, nor, u, tris = [], [], [], []
        run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
        for i, p in enumerate(path):
            ref = unit(ref - np.dot(ref, d[i]) * d[i])
            s = np.cross(d[i], ref)
            slope = (r[min(i + 1, len(r) - 1)] - r[max(i - 1, 0)])
            for k in range(sides):
                a = 2 * math.pi * k / sides
                m = ref * math.cos(a) + s * math.sin(a)
                pos.append(p + m * r[i])
                nor.append(m - d[i] * slope * 4)
                u.append(run[i] / (run[-1] if coil is None else coil * 16) % 1.0001)
        for i in range(len(path) - 1):
            for k in range(sides):
                a, b = i * sides + k, i * sides + (k + 1) % sides
                tris += [[a, b, b + sides], [a, b + sides, a + sides]]
        self.mesh(pos, nor, u, name, tris)
        for i, sgn in ((0, -1), (len(path) - 1, 1)) if caps else ():
            ring = pos[i * sides:i * sides + sides]
            self.mesh(ring, [d[i] * sgn] * sides, [0.5] * sides, name, [[0, k, k + 1] for k in range(1, sides - 1)])

    def slab(self, outline, origin, right, up, depth, name, bevel=0.0012):
        """An outline (m, along right and up) standing `depth` off its back, its front edge cut at 45 degrees."""
        o = np.array(outline, float)
        if np.sum(o[:, 0] * np.roll(o[:, 1], -1) - o[:, 1] * np.roll(o[:, 0], -1)) < 0:
            o = o[::-1]
        out = np.cross(right, up)
        n = len(o)
        e = unit(np.roll(o, -1, 0) - o)
        side = np.column_stack([e[:, 1], -e[:, 0]])
        corner = unit(side + np.roll(side, 1, 0))
        small = o - corner * bevel
        at = lambda q, z: origin + q[:, :1] * right + q[:, 1:] * up + out * z  # noqa: E731
        front = at(small, depth)
        self.mesh(front, [out] * n, (o[:, 0] - o[:, 0].min()) / np.ptp(o[:, 0]), name, ears(small), True)
        lo, mid = at(o, 0.0), at(o, depth - bevel)
        for i in range(n):
            j = (i + 1) % n
            m = side[i][0] * right + side[i][1] * up
            self.mesh([lo[i], lo[j], mid[j], mid[i]], [m] * 4, [0.1, 0.3, 0.3, 0.1], name, [[0, 1, 2], [0, 2, 3]])
            self.mesh([mid[i], mid[j], front[j], front[i]], [m + out] * 4, [0.1, 0.3, 0.3, 0.1], name,
                      [[0, 1, 2], [0, 2, 3]])


def ears(o):
    """Triangles of a simple outline turning left."""
    left, out = list(range(len(o))), []

    def cross(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])

    while len(left) > 3:
        for k in range(len(left)):
            a, b, c = left[k - 1], left[k], left[(k + 1) % len(left)]
            if cross(o[a], o[b], o[c]) > 0 and not any(
                    cross(o[a], o[b], o[q]) >= 0 and cross(o[b], o[c], o[q]) >= 0 and cross(o[c], o[a], o[q]) >= 0
                    for q in left if q not in (a, b, c)):
                out.append([a, b, c])
                left.pop(k)
                break
        else:
            raise SystemExit("ears: a crossed outline")
    return out + [left]


def rounded(w, h, r, k=3):
    out = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (r - w / 2, h / 2 - r, 90), (r - w / 2, r - h / 2, 180),
                       (w / 2 - r, r - h / 2, 270)):
        out += [[cx + r * math.cos(math.radians(a0 + 90 * i / k)), cy + r * math.sin(math.radians(a0 + 90 * i / k))]
                for i in range(k + 1)]
    return out


def curve(points, n=24):
    """A Catmull-Rom line through the points."""
    p = np.array([points[0], *points, points[-1]], float)
    out = []
    for i in range(len(points) - 1):
        a, b, c, d = p[i:i + 4]
        for t in np.linspace(0, 1, n // (len(points) - 1) + 1)[:-1]:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out + [p[-1]]


def fittings(tree, out):
    f = Fit(out, tree)

    def wall(y, z, side=1.0):
        """The side wall's inner face at this height and station, and its normal."""
        hit = tree.ray_cast(Vector((0.30 * side, y, z)), Vector((side, 0, 0)))
        n = np.array(hit[1])
        return np.array(hit[0]), n if n[0] * side < 0 else -n

    # The right wall (the EFKA and Kauhava photographs, one F-16's front seat), from forward to aft.
    # 1 The wrist rest: a plate with two screws, a clamp with a knurled wheel, an arm turned aft with a black pad.
    p, n = wall(0.300, -3.275)
    aft = unit(np.array([0.0, 0.0, 1.0]) - n[2] * n)
    up = np.cross(aft, n) if np.cross(aft, n)[1] > 0 else np.cross(n, aft)
    right = np.cross(up, n)  # so that right x up = out
    o = lambda a, b, c=0.0: p + right * a * SGN + up * b + n * c  # noqa: E731
    SGN = 1.0 if np.dot(right, aft) > 0 else -1.0
    f.slab(rounded(0.034, 0.040, 0.006), o(0, 0.012), right, up, 0.003, "grey")
    for x in (-0.009, 0.009):
        f.tube([o(x, 0.024, 0.003), o(x, 0.024, 0.0045)], [0.0034, 0.0028], "steel")
    f.slab(rounded(0.026, 0.012, 0.002), o(0.001, -0.004), right, up, 0.050, "clamp")
    f.tube([o(0.001, 0.003, 0.040), o(0.001, 0.0085, 0.040)], 0.0125, "clamp", 14)
    f.tube([o(0.001, -0.010, 0.040), o(0.001, -0.022, 0.040)], 0.003, "steel")
    arm = [[-0.004, 0.006], [0.030, 0.006], [0.050, 0.001], [0.093, -0.010], [0.097, -0.016], [0.094, -0.021],
           [0.052, -0.013], [0.041, -0.014], [0.036, -0.022], [0.031, -0.049], [0.026, -0.052], [0.0, -0.050],
           [-0.006, -0.045]]
    base = o(0.022, -0.002, 0.040)
    f.slab([[a * SGN, b] for a, b in arm], base, right, up, 0.006, "grey")
    f.tube(curve([base + right * SGN * a + up * b + n * 0.006 for a, b in ((0.050, -0.003), (0.070, -0.009),
                                                                            (0.092, -0.0145))], 10),
           [0.002] + [0.0042] * 9 + [0.002], "rubber")
    f.slab(rounded(0.005, 0.028, 0.0024), base + right * SGN * 0.004 + up * -0.024 + n * 0.0056, right, up, 0.0008,
           "rubber", 0.0002)
    for y in (-0.006, -0.018):
        f.tube([base + right * SGN * 0.006 + up * y + n * 0.006, base + right * SGN * 0.006 + up * y + n * 0.0085],
               [0.0034, 0.0026], "steel")
    f.tube([base + right * SGN * 0.021 + up * -0.034 + n * 0.007, base + right * SGN * 0.021 + up * -0.047 + n * 0.007],
           0.0058, "clamp", 12)

    # 2 The arm rest: a strut on a two-lug flange, a box and a tube through it, its curved pad.
    p, n = wall(0.345, -3.060)
    f.slab(rounded(0.052, 0.016, 0.005), o(0, 0), right, up, 0.004, "grey")
    for x in (-0.020, 0.020):
        f.tube([o(x, 0, 0.004), o(x, 0, 0.0055)], [0.0032, 0.0026], "steel")
    f.slab([[-0.014, 0.004], [0.014, 0.004], [0.012, -0.060], [-0.010, -0.060]], o(0, -0.002, 0.003), right, up, 0.040,
           "grey")
    f.tube([o(-0.026, -0.044, 0.056), o(0.012, -0.066, 0.040), o(0.040, -0.082, 0.032)], 0.0065, "steel", 10)
    f.slab(rounded(0.026, 0.020, 0.003), o(-0.026, -0.036, 0.044), right, up, 0.020, "steel")
    pad = [o(-0.029 + a, b, 0.060 + c) for a, b, c in ((0, -0.044, 0), (-0.002, -0.058, 0.006), (-0.003, -0.076, 0.007),
                                                       (-0.002, -0.094, 0.002))]
    for dx in (-0.007, 0.0, 0.007):
        f.tube([q + right * SGN * dx for q in curve(pad, 9)], [0.004] + [0.0055] * 8 + [0.004], "rubber", 8)

    # 3 On the sill's lip: a bored lug and a turnbuckle with its nuts and lock wire.
    hit = tree.ray_cast(Vector((0.30, 0.458, -3.035)), Vector((1, 0, 0)))
    lip, ln = np.array(hit[0]), np.array(hit[1])
    ln = ln if ln[0] < 0 else -ln
    fore = np.array([hit_x(tree, 0.458, -2.965) - hit_x(tree, 0.458, -3.105), 0.0, 0.14])
    fore = unit(fore)
    lup = unit(np.cross(fore, ln)) * (1 if np.cross(fore, ln)[1] > 0 else -1)
    lr = np.cross(lup, ln)
    s = 1.0 if np.dot(lr, fore) > 0 else -1.0
    q = lambda a, b, c=0.0: lip + lr * a * s + lup * b + ln * c  # noqa: E731
    f.slab(rounded(0.044, 0.018, 0.005), q(-0.045, 0.004), lr, lup, 0.004, "grey")
    f.tube([q(-0.045, 0.012, 0.007), q(-0.045, -0.004, 0.007)], 0.0085, "grey", 12)
    for x in (-0.061, -0.029):
        f.tube([q(x, 0.004, 0.004), q(x, 0.004, 0.0058)], [0.0034, 0.0027], "steel")
    f.slab([[-0.026, 0.006], [0.026, 0.006], [0.022, -0.020], [-0.022, -0.020]], q(0.018, 0.0), lr, lup, 0.004, "grey")
    f.tube([q(-0.010, 0.001, 0.012), q(0.046, 0.001, 0.012)], 0.0062, "steel", 12)
    for x0, x1, r in ((-0.018, -0.011, 0.0055), (-0.005, 0.0, 0.0088), (0.036, 0.041, 0.0088), (0.047, 0.054, 0.0055),
                      (0.013, 0.023, 0.0074)):
        f.tube([q(x0, 0.001, 0.012), q(x1, 0.001, 0.012)], r, "chrome", 6)
    f.tube(curve([q(-0.003, -0.004, 0.018), q(0.0, -0.012, 0.016), q(0.034, -0.012, 0.016), q(0.039, -0.004, 0.018)], 12),
           0.0007, "steel", 4, False)

    # 4 The utility light on its green hose, clipped to the wall.
    p, n = wall(0.36, -2.975)
    f.slab(rounded(0.022, 0.030, 0.004), o(0, 0.0), right, up, 0.010, "black")
    f.tube([o(0, 0.020, 0.018), o(0, -0.004, 0.018)], [0.0085, 0.0085], "black", 12)
    f.tube([o(0, -0.004, 0.018), o(0, -0.020, 0.018)], [0.0068, 0.0068], "steel", 12)
    f.tube([o(0, 0.020, 0.018), o(0, 0.027, 0.018)], [0.0085, 0.006], "black", 12)
    low = p + up * -0.105 + n * 0.016
    f.tube(curve([o(0, -0.018, 0.018), o(0.001, -0.050, 0.020), low + aft * 0.004, low + aft * 0.045 - up * 0.030], 24),
           0.0056, "hose", 8, False)
    loop_under_glareshield(f, tree)


def hit_x(tree, y, z):
    return tree.ray_cast(Vector((0.30, y, z)), Vector((1, 0, 0)))[0][0]


def loop_under_glareshield(f, tree):
    """The lamp panels' looms from the instrument panel's corner to the back of each eyebrow panel, with a metal clip
    (the National Museum of the US Air Force's F-16A, front seat)."""
    for side in (-1.0, 1.0):
        pts = []
        for x, y, z in ((0.205, 0.600, -3.70), (0.226, 0.610, -3.690), (0.243, 0.600, -3.672), (0.262, 0.575, -3.65)):
            pts.append(np.array([x * side, y, z]))
        for k, (dx, dy) in enumerate(((0, 0), (0.004, 0.003), (-0.003, 0.004))):
            f.tube(curve([p + [dx * side, dy, 0.002 * k] for p in pts], 18), 0.0022, "cable", 6, False)
        c = pts[1] + [0, 0.002, 0.001]
        d = unit(pts[2] - pts[0])
        f.tube([c - d * 0.004, c + d * 0.004], 0.0062, "steel", 10)


# --- the glass over the dials: [centre's (x, y) seen from aft, radius] m, laid on the face the ray meets ---
DIALS = [(-0.043, 0.443, 0.0345), (0.040, 0.443, 0.0345), (0.272, 0.395, 0.0205), (0.257, 0.446, 0.0205),
         (0.253, 0.492, 0.0165), (0.248, 0.527, 0.0110), (0.350, 0.347, 0.0265), (0.144, 0.575, 0.0250)]


def dial_glass(tree, out):
    for x, y, r in DIALS:
        hit = tree.ray_cast(Vector(EYE), Vector((np.array([x, y, 0]) + [0, 0, DIAL_Z(tree, x, y)] - EYE)).normalized())
        c, n = np.array(hit[0]), to_eye(np.array(hit[0]), np.array(hit[1]))
        lay_glass(out, c + n * 0.006, n, r)


def DIAL_Z(tree, x, y):
    return tree.ray_cast(Vector((x, y, -3.3)), Vector((0, 0, -1)))[0][2]


def lay_glass(out, c, n, r, sides=20):
    u = unit(np.cross([0, 1, 0], n))
    w = np.cross(n, u)
    pos, nor, uv, tri = [c + n * 0.002], [n], [[0.5, 0.5]], []
    for ring, (k, bulge) in enumerate(((0.75, 0.0012), (1.0, 0.0))):
        for i in range(sides):
            a = 2 * math.pi * i / sides
            d = u * math.cos(a) + w * math.sin(a)
            pos.append(c + d * r * k + n * bulge)
            nor.append(unit(n + d * 0.10 * k))
            uv.append([0.5 + 0.5 * k * math.cos(a), 0.5 - 0.5 * k * math.sin(a)])
            j = 1 + i
            jj = 1 + (i + 1) % sides
            if ring == 0:
                tri.append([0, j, jj])
            else:
                tri += [[j, j + sides, jj + sides], [j, jj + sides, jj]]
    out.add(np.array(pos), np.array(nor), np.array(uv), tri)


def parts(prims, tree):
    decals, fit, glass = Mesh(), Mesh(), Mesh()
    screws(prims, decals)
    fittings(tree, fit)
    dial_glass(tree, glass)
    chunks, views, accs, meshes, nodes = [], [], [], [], []

    def add(arr, target, kind, bounds=False):
        chunks.append(arr.tobytes())
        views.append({"target": target} if target else {})
        accs.append({"bufferView": len(views) - 1, "count": len(arr), "type": kind,
                     "componentType": {"f": 5126, "u": 5123 if arr.dtype.itemsize == 2 else 5125}[arr.dtype.kind]})
        if bounds:
            accs[-1].update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
        return len(accs) - 1

    for i, (name, m) in enumerate((("DETAIL_marks", decals), ("DETAIL_fittings", fit), ("DETAIL_glass", glass))):
        r, t = np.vstack(m.rows), np.vstack(m.tris).ravel()
        t = t.astype(np.uint16 if len(r) < 65536 else np.uint32)
        meshes.append({"name": name, "primitives": [{"attributes": {
            "POSITION": add(r[:, :3].copy(), 34962, "VEC3", True), "NORMAL": add(r[:, 3:6].copy(), 34962, "VEC3"),
            "TEXCOORD_0": add(r[:, 6:8].copy(), 34962, "VEC2"),
            "TEXCOORD_1": add(r[:, 8:10].copy(), 34962, "VEC2")},
            "indices": add(t, 34963, "SCALAR"), "material": i}]})
        nodes.append({"name": name, "mesh": i})
        print(name, len(t) // 3, "triangles")
    chunks.append(sheet())
    views.append({})
    pbr = {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.55}
    doc = {"asset": {"version": "2.0", "generator": "tools/f16d/details.py"}, "scene": 0,
           "scenes": [{"nodes": [len(nodes)]}], "nodes": nodes + [{"name": "f16_details", "children": [0, 1, 2]}],
           "meshes": meshes, "accessors": accs, "bufferViews": views, "samplers": [{"wrapS": 10497, "wrapT": 33071}],
           "images": [{"name": "details", "mimeType": "image/png", "bufferView": len(views) - 1}],
           "textures": [{"sampler": 0, "source": 0}],
           "materials": [{"name": "detail_marks", "alphaMode": "BLEND", "pbrMetallicRoughness": pbr},
                         {"name": "detail_fittings", "doubleSided": True,
                          "pbrMetallicRoughness": {**pbr, "baseColorFactor": [1 / SHEET_K] * 3 + [1]}},
                         {"name": "detail_glass", "alphaMode": "BLEND",
                          "pbrMetallicRoughness": {"baseColorFactor": [0, 0, 0, 0]}}]}
    write_glb(BASE + "_details.glb", doc, chunks)
    print(BASE + "_details.glb", os.path.getsize(BASE + "_details.glb"))


# --- the wear, on the model's second UV set ---
PX = 2048


def spread(img, known, times):
    for _ in range(times):
        total, count = np.zeros_like(img), np.zeros(known.shape)
        for ax, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
            k = np.roll(known, by, ax)
            total += np.roll(img, by, ax) * k[..., None]
            count += k
        new = ~known & (count > 0)
        img[new] = total[new] / count[new][:, None]
        known = known | new
    return img, known


def bake_open(P, uv2, reach, more):
    """How open each texel is within `reach` (m), from the more open side (the faces do not all face out). `more`: a
    Mesh that stands before them too."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new("m")
    v = P.reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]
    me.from_pydata(v.tolist(), [], np.arange(len(v)).reshape(-1, 3).tolist())
    other = bpy.data.meshes.new("more")
    v = np.vstack(more.rows)[:, [0, 2, 1]] * [1, -1, 1]
    other.from_pydata(v.tolist(), [], np.vstack(more.tris).tolist())
    layer = me.uv_layers.new(name="light")
    uv = uv2.reshape(-1, 2) * [1, -1] + [0, 1]
    layer.data.foreach_set("uv", uv.ravel().astype(np.float32))
    o = bpy.data.objects.new("m", me)
    sc = bpy.context.scene
    sc.collection.objects.link(o)
    sc.collection.objects.link(bpy.data.objects.new("more", other))
    mat = bpy.data.materials.new("m")
    mat.use_nodes = True
    me.materials.append(mat)
    img = bpy.data.images.new("m", PX, PX, float_buffer=True)
    img.colorspace_settings.name = 'Non-Color'
    n = mat.node_tree.nodes.new('ShaderNodeTexImage')
    n.image = img
    mat.node_tree.nodes.active = n
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 48
    sc.render.bake.margin = 0
    sc.world = bpy.data.worlds.new("w")
    sc.world.light_settings.distance = reach
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    out = []
    for _ in range(2):
        bpy.ops.object.bake(type='AO')
        a = np.empty(PX * PX * 4, np.float32)
        img.pixels.foreach_get(a)
        out.append(a.reshape(PX, PX, 4)[::-1, :, 0].copy())
        me.flip_normals()
    return np.maximum(*out)


def blocks(img, path):
    """A sheet as ready BC7 blocks with their mipmaps, as f16.glb's seat sheet (glb_ktx2.py)."""
    with tempfile.TemporaryDirectory() as tmp:
        glb = os.path.join(tmp, "w.glb")
        write_glb(glb, {"asset": {"version": "2.0"}, "bufferViews": [{}],
                        "images": [{"name": "sheet", "mimeType": "image/png", "bufferView": 0}],
                        "textures": [{"source": 0}]}, [png(img)])
        subprocess.run([sys.executable if "python" in sys.executable else "python3",
                        os.path.join(HERE, "..", "plane", "glb_ktx2.py"), "--bc7", "sheet", glb], check=True)
        doc, blob = read_glb(glb)
        v = doc["bufferViews"][doc["images"][0]["bufferView"]]
        open(path, "wb").write(bytes(blob[v["byteOffset"]:v["byteOffset"] + v["byteLength"]]))
    print(path, os.path.getsize(path))


def texels(uv):
    """Each triangle's texels on a PX sheet: its number, their rows and columns, their place on it (b, c)."""
    for t in range(len(uv)):
        q = uv[t] * PX - 0.5
        lo, hi = np.floor(q.min(0) - 0.5).astype(int), np.ceil(q.max(0) + 0.5).astype(int)
        lo, hi = np.clip(lo, 0, PX - 1), np.clip(hi, 0, PX - 1)
        e1, e2 = q[1] - q[0], q[2] - q[0]
        det = e1[0] * e2[1] - e1[1] * e2[0]
        if abs(det) < 1e-9:
            continue
        y, x = np.mgrid[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1]
        dx, dy = x - q[0][0], y - q[0][1]
        b, c = (dx * e2[1] - dy * e2[0]) / det, (e1[0] * dy - e1[1] * dx) / det
        slack = 0.75 / max(math.sqrt(abs(det)), 1.0)
        inside = (b >= -slack) & (c >= -slack) & (b + c <= 1 + slack)
        if inside.any():
            yield t, y[inside], x[inside], np.clip(b[inside], 0, 1), np.clip(c[inside], 0, 1)


def wear(prims, tree):
    use = [m for m in prims if m["uv2"] is not None and not m["node"].startswith("HUD_")]
    P, uv2 = np.concatenate([m["P"] for m in use]), np.concatenate([m["uv2"] for m in use])
    fit = Mesh()
    fittings(tree, fit)
    near = np.minimum(bake_open(P, uv2, 0.014, fit), 0.35 + bake_open(P, uv2, 0.05, fit))
    pos, nor = np.zeros((PX, PX, 3), np.float32), np.zeros((PX, PX, 3), np.float32)
    grey, dusty = np.ones((PX, PX), np.float32), np.zeros((PX, PX), np.float32)
    known, fixed = np.zeros((PX, PX), bool), np.zeros((PX, PX), np.float32)
    for m in use:
        clean = bool(CLEAN.search(m["mat"]) or CLEAN.search(m["node"]))
        level = np.ones(len(m["P"]))
        body = m["node"] == "f16_cockpit3d_body"  # the plates and boxes; every other part is a control and keeps its colour
        if body and not clean:
            level = plate_grey(m)
        for t, yy, xx, b, c in texels(m["uv2"]):
            p = m["P"][t]
            pos[yy, xx] = p[0] + b[:, None] * (p[1] - p[0]) + c[:, None] * (p[2] - p[0])
            n = unit(np.cross(p[1] - p[0], p[2] - p[0]))
            nor[yy, xx] = to_eye(p.mean(0), n)
            grey[yy, xx] = level[t]
            dusty[yy, xx] = 0.0 if clean else 1.0 if body else 0.4
            fixed[yy, xx] = 0.22 if body else 0.3  # a control: worn edges only
            known[yy, xx] = True
    print("texels", int(known.sum()))
    yy, xx = np.nonzero(known)
    p, n = pos[yy, xx], nor[yy, xx]
    outer = edges(prims)
    d, rub = distance(outer, p), distance(worn_edges(outer, tree), p)
    f1, f2, f3 = lattice(p, 0.045, 1), lattice(p, 0.012, 2), lattice(p, 0.16, 3)
    clean = dusty[yy, xx]
    bare = np.exp(-(d / 0.0022) ** 2) * step(0.45, 0.85, 0.5 * f1 + 0.5 * f2 + 0.10) * clean * fixed[yy, xx]
    # Where hands and boots rub: a thin line, down to metal here and there.
    chip = step(0.45, 0.65, 0.5 * f1 + 0.5 * f2)
    bare = np.maximum(bare, (clean == 1) * np.exp(-(rub / 0.0012) ** 2) * (0.12 + 0.55 * chip))
    open_ = near[yy, xx]
    corner = step(0.98, 0.55, open_)
    up = 0.35 + 0.65 * np.clip(n[:, 1] * 1.3, 0, 1)
    dust = (clean == 1) * up * (0.03 * step(0.25, 0.8, 0.55 * f3 + 0.45 * f1) + 0.07 * corner * step(0.25, 0.8, 0.5 * f1 + 0.5 * f2)
                         + 0.02 * step(0.55, 0.9, f1))
    shade = np.where(clean > 0, 0.42 + 0.58 * step(0.35, 0.97, open_), 1.0)
    img = np.zeros((PX, PX, 3))
    img[..., 0] = 0.5
    img[yy, xx] = np.column_stack([grey[yy, xx] * shade * (1 + clean * 0.10 * (f3 - 0.5)) / 2, dust, bare])
    img, _ = spread(img, known, 8)
    if os.environ.get("WEAR_PNG"):
        open(os.environ["WEAR_PNG"], "wb").write(png(img))
    blocks(img, BASE + "_wear.ktx2")
    open(BASE + "_grain.png", "wb").write(png(grain()))
    print("wear: mean grey %.2f, dust %.3f, bare %.3f" % tuple(img[yy, xx].mean(0) * [2, 1, 1]))


def lattice(p, size, seed):
    """Smooth noise in space, 0 to 1."""
    r = np.random.default_rng(seed).random(4096)
    q = p / size + 100
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = np.zeros(len(p))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                k = ((i[:, 0] + dx) * 73856093 ^ (i[:, 1] + dy) * 19349663 ^ (i[:, 2] + dz) * 83492791) % 4096
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out += r[k] * w
    return out


# The plates' greys beside each other in the Twenthe photograph, as a share of the caution panel's plate: the airspeed
# and altimeter 1.3, the mode panel 1.25, the attitude indicator 0.85, the fuel panel 0.9, the consoles 0.85 to 1.2.
PLATES = [("asi-mount", 1.30), ("adi.png", 0.85), ("instr2", 1.25), ("fuel-qty", 0.90), ("ehsi-details", 1.05),
          ("aoa-mount", 0.92), ("mfd_mount", 1.0), ("chronometer", 0.95), ("icp_panel", 1.0), ("sill", 1.0),
          ("floor", 1.0), ("panels1", 0.92), ("rwr", 0.9), ("stick", 1.0), ("throttle", 1.0)]


def plate_grey(m):
    """Each triangle's grey: its plate's own (PLATES), or one drawn for each loose piece of 10 cm2 and more."""
    own = next((g for k, g in PLATES if k in m["mat"]), None)
    if own is not None:
        return np.full(len(m["P"]), own)
    _, weld = np.unique(np.round(m["P"].reshape(-1, 3) / 0.0004).astype(int), axis=0, return_inverse=True)
    weld = weld.reshape(-1, 3)
    root = np.arange(weld.max() + 1)

    def find(x):
        while root[x] != x:
            root[x] = root[root[x]]
            x = root[x]
        return x

    for a, b, c in weld:
        root[find(b)] = find(a)
        root[find(c)] = find(a)
    piece = np.array([find(t[0]) for t in weld])
    area = np.linalg.norm(np.cross(m["P"][:, 1] - m["P"][:, 0], m["P"][:, 2] - m["P"][:, 0]), axis=1) / 2
    out = np.ones(len(piece))
    for k in np.unique(piece):
        at = piece == k
        if area[at].sum() > 0.001:
            c = m["P"][at].reshape(-1, 3).mean(0)
            out[at] = 0.85 + 0.35 * np.random.default_rng(int(abs(c).sum() * 1e4)).random()
    return out


def grain():
    """The paint's fine scuffs and speckle, 512 px tiling: mid grey is the paint as it is."""
    n = 512
    a = 0.5 + 0.16 * (noise((n, n), (128, 128), 5) - 0.5) + 0.14 * (noise((n, n), (256, 256), 6) - 0.5) + 0.16 * (
        noise((n, n), (24, 24), 7) - 0.5)
    r = np.random.default_rng(8)
    for _ in range(150):
        x, y, t, size = r.random() * n, r.random() * n, r.random() * math.pi, 6 + 40 * r.random() ** 3
        k = np.arange(0, size, 0.5)
        fade = np.sin(np.pi * k / size) * (0.08 + 0.22 * r.random())
        i, j = (y + k * math.sin(t)).astype(int) % n, (x + k * math.cos(t)).astype(int) % n
        a[i, j] += fade * (1 if r.random() < 0.8 else -1)
    return np.clip(a, 0, 1)[..., None]


def ridged(p, size, seed):
    return 1 - abs(2 * lattice(p, size, seed) - 1)


FOLD_STEP = 3  # texels: the slope's reach


def seat(prims, sheet_png):
    """The seat's sheet again with its cloth lit from above and behind the pilot: folds across the belts and the back cushion, the fleece's tufts,
    the belts' ribs and stitched edges. `sheet_png`: the seat's sheet unpacked, which tells the cloths apart."""
    raw = subprocess.run(["magick", sheet_png, "-alpha", "off", "-depth", "8", "rgb:-"], capture_output=True,
                         check=True).stdout
    col = np.frombuffer(raw, np.uint8).reshape(PX, PX, 3) / 255.0
    linear = np.where(col <= 0.04045, col / 12.92, ((col + 0.055) / 1.055) ** 2.4)
    col = col ** 2.2
    h = np.full((PX, PX), 0.5)
    known = np.zeros((PX, PX), bool)
    rise = np.zeros((PX, PX, 2))  # how much a step along u and along v rises toward the light
    for m in prims:
        if m["node"] != "SEAT":
            continue
        for t, yy, xx, b, c in texels(m["uv"]):
            tri = m["P"][t]
            p = tri[0] + b[:, None] * (tri[1] - tri[0]) + c[:, None] * (tri[2] - tri[0])
            k = col[yy, xx] / np.maximum(col[yy, xx].sum(1, keepdims=True), 1e-6)
            belt = step(0.08, 0.11, k[:, 2] - k[:, 0]) * (col[yy, xx].sum(1) > 0.03)
            cloth = step(0.03, 0.07, k[:, 1] - k[:, 2]) * step(-0.03, 0.01, k[:, 1] - k[:, 0])
            at = m["uv"][t].mean(0)  # the pan cover's own island on the sheet
            fleece = float(at[0] < 0.193 and 0.335 < at[1] < 0.506)
            fold = 0.65 * ridged(p * [0.6, 1.0, 1.0], 0.045, 11) ** 2 + 0.35 * ridged(p, 0.020, 12) ** 2
            h[yy, xx] += (0.9 * (fold - 0.35) * np.maximum(belt, 0.8 * cloth)
                          + 0.40 * (0.6 * lattice(p, 0.009, 13) + 0.4 * lattice(p, 0.0045, 14) - 0.5) * fleece)
            known[yy, xx] = True
            along = np.linalg.pinv(np.column_stack([m["uv"][t][1] - m["uv"][t][0], m["uv"][t][2] - m["uv"][t][0]])).T
            grad = np.column_stack([tri[1] - tri[0], tri[2] - tri[0]]) @ along.T  # the place's change by u and by v
            rise[yy, xx] = unit(np.array([0.0, 1.0, 0.5])) @ (grad / max(np.linalg.norm(grad, axis=0).max(), 1e-9))
    h = np.clip(spread(h[..., None].copy(), known, 8)[0][..., 0], 0, 1)
    k = FOLD_STEP
    lit = -((np.roll(h, -k, 1) - np.roll(h, k, 1)) * rise[..., 0] + (np.roll(h, -k, 0) - np.roll(h, k, 0)) * rise[..., 1])
    lit = np.where(known, np.clip(0.8 * lit, -0.5, 0.5), 0.0)
    out, _ = spread(lit[..., None], known, 8)
    blocks(srgb(np.clip(linear * (1 + out), 0, 1)), BASE + "_seat_folds.ktx2")


BALL = 1.3  # the mirror picture's reach: 1 is all that is aft of the panel, more is some of what is before it


def glass(prims):
    """What a glass on the panel mirrors: the cockpit seen from its middle, looking aft, as on a mirror ball."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene

    def mat(name, rgb):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*rgb, 1)
        return m

    def solid(name, P, rgb):
        me = bpy.data.meshes.new(name)
        v = P.reshape(-1, 3)[:, [0, 2, 1]] * [1, -1, 1]
        me.from_pydata(v.tolist(), [], np.arange(len(v)).reshape(-1, 3).tolist())
        me.materials.append(mat(name, rgb))
        sc.collection.objects.link(bpy.data.objects.new(name, me))

    def at(x, y, z):
        return (x, -z, y)

    tub = [m["P"] for m in prims if not m["node"].startswith(("HUD_", "SEAT"))]
    P = np.concatenate(tub)
    solid("tub", P[P.mean(1)[:, 2] > -3.42], (0.04, 0.042, 0.045))
    solid("seat", np.concatenate([m["P"] for m in prims if m["node"] == "SEAT"]), (0.12, 0.13, 0.10))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=BASE + "_pilot.glb")
    suit = mat("suit", (0.10, 0.12, 0.08))
    for o in set(bpy.data.objects) - before:
        if o.type == 'MESH':
            o.data.materials.clear()
            o.data.materials.append(suit)
    # The body stops at the neck: the helmet with its visor. The canopy's rear bow stands behind the seat.
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.14, location=at(0, EYE[1] + 0.02, EYE[2] + 0.06))
    bpy.context.object.data.materials.append(mat("helmet", (0.35, 0.35, 0.34)))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.125, location=at(0, EYE[1] - 0.005, EYE[2] + 0.02))
    bpy.context.object.data.materials.append(mat("visor", (0.02, 0.02, 0.022)))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.46, minor_radius=0.035, location=at(0, 0.62, -2.35),
                                     rotation=(math.pi / 2, 0, 0))
    bpy.context.object.data.materials.append(mat("bow", (0.03, 0.03, 0.03)))
    w = sc.world = bpy.data.worlds.new("w")
    w.use_nodes = True
    nt = w.node_tree
    ramp, sep, tc = (nt.nodes.new("ShaderNode" + k) for k in ("ValToRGB", "SeparateXYZ", "TexCoord"))
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = 'MULTIPLY_ADD'
    add.inputs[1].default_value = add.inputs[2].default_value = 0.5
    nt.links.new(sep.outputs["Z"], add.inputs[0])
    nt.links.new(add.outputs[0], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], nt.nodes["Background"].inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.49, (0.30, 0.27, 0.22, 1)
    e[1].position, e[1].color = 1.0, (0.13, 0.25, 0.55, 1)
    m = e.new(0.52)
    m.color = (0.62, 0.70, 0.80, 1)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
    sun.data.energy = 3.0
    sun.rotation_euler = (0.5, 0.6, 0)
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = 'PANO'
    cam.data.panorama_type = 'EQUIRECTANGULAR'
    cam.location = at(0, 0.50, -3.52)
    cam.rotation_euler = (math.pi / 2, 0, math.pi)  # aft
    sc.collection.objects.link(cam)
    sc.camera = cam
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 128
    sc.render.resolution_x, sc.render.resolution_y = 512, 256
    sc.view_settings.view_transform = 'Standard'
    sc.render.image_settings.color_mode = 'RGB'
    with tempfile.TemporaryDirectory() as tmp:
        sc.render.filepath = os.path.join(tmp, "round.png")
        bpy.ops.render.render(write_still=True)
        raw = subprocess.run(["magick", sc.render.filepath, "-depth", "8", "rgb:-"], capture_output=True, check=True).stdout
    round_ = np.frombuffer(raw, np.uint8).reshape(256, 512, 3) / 255.0
    n = 256
    y, x = -((np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1) * BALL  # cockpit3d_glass.gdshader's d.xy / (1 + d.z)
    q = x * x + y * y
    d = np.dstack([2 * x, 2 * y, 1 - q]) / (1 + q)[..., None]
    u = (0.5 + np.arctan2(-d[..., 0], d[..., 2]) / (2 * math.pi)) * 512
    v = np.arccos(np.clip(d[..., 1], -1, 1)) / math.pi * 256
    open(BASE + "_glass.png", "wb").write(png(round_[v.astype(int) % 256, u.astype(int) % 512]))


if __name__ == "__main__":
    DOC, BLOB, PRIMS = load()
    SIZE_OF = {}
    for mat in DOC["materials"]:
        t = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if t is None:
            continue
        tex = DOC["textures"][t["index"]]
        im = DOC["images"][tex.get("source", tex.get("extensions", {}).get("KHR_texture_basisu", {}).get("source"))]
        at = DOC["bufferViews"][im["bufferView"]]["byteOffset"]
        SIZE_OF[mat["name"]] = np.frombuffer(bytes(BLOB[at + 20:at + 28]), "<u4").astype(float)  # a KTX2's width, height
    raw = subprocess.run(["magick", BASE + "_light.png", "-depth", "8", "gray:-"], capture_output=True, check=True).stdout
    LIGHT = np.frombuffer(raw, np.uint8).reshape(PX, PX) / 255.0
    shown = [m for m in PRIMS if not m["node"].startswith(("HUD_", "ADI_", "lamp_"))]
    TREE = BVHTree.FromPolygons(np.concatenate([m["P"] for m in shown]).reshape(-1, 3).tolist(),
                                np.arange(sum(len(m["P"]) for m in shown) * 3).reshape(-1, 3).tolist())
    if "parts" in PARTS:
        parts(PRIMS, TREE)
    if "wear" in PARTS:
        wear(PRIMS, TREE)
    if "seat" in PARTS:
        seat(PRIMS, os.environ["SEAT_PNG"])
    if "glass" in PARTS:
        glass(PRIMS)
