"""The F-15C Baz's 3D cockpit, today's upgraded one (modern-iaf/docs/research/f15baz.md §2.2): the Ra'am's builder
(tools/f15i/cockpit3d.py: its materials, controls, throttles, canopy frame and export) with the Baz's own panel, hood,
displays, HUD, consoles and stick. The places are front.json's and consoles.json's page pixels; metres about the eye
(x right, y ahead, z up).

    blender -b --python tools/f15c/cockpit3d.py -- <plane dir> --glb <out.glb>
    PREVIEW=<png> [PREVIEW_AT, PREVIEW_ROT, PREVIEW_FOV ...] blender -b --python tools/f15c/cockpit3d.py -- <plane dir>"""
import importlib.util
import json
import math
import os

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("raam_cockpit3d", os.path.join(HERE, "..", "f15i", "cockpit3d.py"))
r = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(r)
kit, f35 = r.kit, r.f35

F = json.load(open(os.path.join(HERE, "front.json")))
S = F["scale"]
CON = json.load(open(os.path.join(HERE, "consoles.json")))
r.NAME, r.SHELL = "f15c", "cockpit_fg.glb"
r.CONSOLES, r.CZ, r.CONSOLE_FWD, r.CONSOLE_IN = CON, -0.655, 0.607, 0.245
r.PLACES["S"] = S
r.STICK_FOOT = (0.0, 0.42, r.FLOOR_Z + 0.06)  # its head 0.45 m ahead, 0.50 under the eye (the photos of 2005)
STICK_UP = 0.070
KNEE_ROW, KNEE_DEG = 1010, 26.7  # the knee panels lean aft from this page row down to the consoles' forward ends
FIRE_D, TEWS_D, VSD_D = 0.07, 0.055, F["vsd"]["d"]  # how far these faces stand toward the pilot off the main panel (m)
ATLAS = 4096.0


def pg(px, py, d=0.0, g="M"):
    """The frame at page px (px, py), `d` toward the pilot: x right, y up the face, z toward the pilot. `g`: M the
    upright main panel, WL / WR the leaning knee panels."""
    x, z = (px - F["centre"]) * S, F["z0"] - (py - F["row0"]) * S
    if g == "M":
        return Matrix.Translation((x, F["y0"] - d, z)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    a = math.radians(KNEE_DEG)
    z = F["z0"] - (KNEE_ROW - F["row0"]) * S
    face = Matrix.Translation((x, F["y0"], z)) @ Matrix.Rotation(math.pi / 2 - a, 4, "X")
    return face @ Matrix.Translation((0, -(py - KNEE_ROW) * S, d))


r.fo3 = lambda px, py, d=0.0, g="M": pg(px, py, d, g)


def ufcd(x, y, d=0.0):
    """The frame on the up-front control display's face, x and y mm from its centre."""
    (z1, y1), (z0, y0) = F["ufcd"]["top"], F["ufcd"]["bottom"]
    m = Matrix.Translation((F["ufcd"]["x"], (y0 + y1) / 2, (z0 + z1) / 2))
    return m @ Matrix.Rotation(math.pi / 2 + math.atan2(y0 - y1, z1 - z0), 4, "X") @ Matrix.Translation((x / 1000, y / 1000, d))


def plate(name, pts, d0, d1, mat, g="M", bevel=0.0012):
    """A flat block over the page polygon `pts` from depth d0 to d1."""
    ox, oy = pts[0]
    f35.prism(name, [((x - ox) * S, -(y - oy) * S) for x, y in pts], pg(ox, oy, 0.0, g), d0, d1, mat, bevel=bevel)


def rect(x0, y0, x1, y1):
    return [(x0, y1), (x1, y1), (x1, y0), (x0, y0)]


def case(name, box, d, mats, screws=True):
    """An instrument's square black case `d` proud of the panel, a screw in each corner."""
    x0, y0, x1, y1 = box
    plate("case_" + name, rect(*box), -0.002, d, mats.plate, bevel=0.0015)
    if screws:
        for k, (x, y) in enumerate(((x0 + 5, y0 + 5), (x1 - 5, y0 + 5), (x0 + 5, y1 - 5), (x1 - 5, y1 - 5))):
            f35.pscrew(pg(x, y), f"case_{name}_s{k}", 0, 0, d, mats, r=0.0016)


FG = []


def photo(name, m, rad, at, half, ring=0.0):
    """A dial face `rad` m in radius: the round piece `half` px in radius round `at` of FlightGear's F-15C instrument
    photo (the shell's image: material fg_photo); `ring`: only outside that radius (m)."""
    bm, n = bmesh.new(), 48
    uv = bm.loops.layers.uv.new("UVMap")

    def pt(k, q):
        a = 2 * math.pi * k / n
        return (q * math.cos(a), q * math.sin(a), 0.0)
    out = [bm.verts.new(pt(k, rad)) for k in range(n)]
    if ring:
        inn = [bm.verts.new(pt(k, ring)) for k in range(n)]
        for k in range(n):
            bm.faces.new((out[k], out[(k + 1) % n], inn[(k + 1) % n], inn[k]))
    else:
        bm.faces.new(out)
    for f in bm.faces:
        for lp in f.loops:
            x, y = lp.vert.co.x / rad * half, lp.vert.co.y / rad * half
            lp[uv].uv = ((at[0] + x) / ATLAS, 1 - (at[1] - y) / ATLAS)
    o = f35._mesh(name, bm, FG[0])
    o.matrix_world = m
    return o


def rim(name, m, rad, mats, d=0.0025):
    """A round instrument's black bezel ring."""
    f35.placed(m, lambda: kit.sweep(name, mats.bezel, kit.rounded_rect(0.003, d * 2, 0.001),
                                    [((rad + 0.001) * math.cos(a), (rad + 0.001) * math.sin(a), 0)
                                     for a in np.linspace(0, 2 * math.pi, 37)], ref=(0, 0, 1)))


def mask(name, m, hole, half, mat, d=0.0):
    """A square plate with a round hole."""
    bm, n = bmesh.new(), 48

    def sq(a):
        k = max(abs(math.cos(a)), abs(math.sin(a)))
        return (half * math.cos(a) / k, half * math.sin(a) / k, d)
    angles = [2 * math.pi * k / n for k in range(n)]
    inn = [bm.verts.new((hole * math.cos(a), hole * math.sin(a), d)) for a in angles]
    out = [bm.verts.new(sq(a)) for a in angles]
    for k in range(n):
        bm.faces.new((out[k], out[(k + 1) % n], inn[(k + 1) % n], inn[k]))
    f35._mesh(name, bm, mat).matrix_world = m


# --- the instruments -----------------------------------------------------------------------------------------------
# name: (depth, the photo's dial centre and radius px, property, the needle's (factor, offset) or table). The scales are
# read off each dial's marks (deg clockwise from the top); a needle's length is its dial's.
PSI = [[0, 111], [1000, 189.5], [2000, 265.6], [3000, 346.6], [4000, 428.6]]
CASE_D, DIAL_D = 0.006, 0.0066
GAUGES = {
    "ASI": (0.80, (3445, 1787), 204, "instrumentation/airspeed-indicator/indicated-speed-kt",
            [[0, 0], [50, 20], [100, 85], [150, 151], [200, 216], [300, 253], [400, 278], [500, 293], [600, 310],
             [700, 323], [800, 339]]),
    "ALT": (0.86, (1885, 1778), 211, "instrumentation/altimeter/indicated-altitude-ft", (0.36, 0.0)),
    "AOA": (0.95, (2802, 885), 89, "fdm/jsbsim/fcs/fly-by-wire/pitch/alpha-indicated",
            [[0, 263], [10, 182], [20, 100], [30, 30], [40, -31], [45, -60]]),
    "ACC": (0.95, (2928, 3550), 100, "f15c/accel-g", (17.0, 254.0)),
    "VVI": (0.95, (3315, 2677), 102, "f16/avionics/vvi-indicated-speed-fps",
            [[-100, 88], [-66.7, 122], [-33.3, 162], [-16.7, 200], [-8.33, 236], [0, 270], [8.33, 304], [16.7, 340],
             [33.3, 378], [66.7, 418], [100, 452]]),
    "CABIN_ALT": (0.92, (2532, 885), 96, "f16/cockpit/pressure-ft",
                  [[0, 180], [10000, 223], [20000, 296], [30000, 360], [40000, 424], [50000, 497]]),
    "SBY_ASI": (0.95, (2540, 2695), 110, "instrumentation/airspeed-indicator/indicated-speed-kt",
                [[0, 0], [80, 17], [100, 40], [120, 63], [150, 98], [200, 139], [300, 187.6], [400, 221], [500, 254],
                 [600, 271], [700, 293], [800, 311], [900, 326], [1000, 341]]),
    "SBY_ALT": (0.95, (131, 3623), 95, "instrumentation/altimeter/indicated-altitude-ft", (0.36, 0.0)),
}
for _s in "LR":  # (one engine record: the sim's instruments read the engines together)
    GAUGES.update({
        "RPM_" + _s: (0.95, (2467.5, 1639), 100, "engines/engine[0]/n2", (2.19, 59.0)),
        "FTIT_" + _s: (0.95, (2490, 1847.5), 101, "engines/engine[0]/ftit-degc", (0.1963, 22.7)),
        "FF_" + _s: (0.95, (2262, 1641), 100, None, (2.414, 58.6)),
        "NOZ_" + _s: (0.95, (2223.5, 1803), 55, "engines/engine[0]/nozzle-pos-norm-lag", (237.0, 61.0)),
        "OIL_" + _s: (0.95, (2330, 1911), 56, "engines/engine[0]/oil-pressure-psi", (3.18, 105.7))})
for _n, _p in (("PC1", "fdm/jsbsim/systems/hydraulics/sysa-psi"), ("PC2", "fdm/jsbsim/systems/hydraulics/sysb-psi"),
               ("UTL", "f15i/hydraulics/utl-psi")):
    GAUGES["HYD_" + _n] = (0.95, (2339.5, 1781), 56, _p, PSI)


def pointer(node, m, rad, mats, recs, wide=0.0016, long=0.92, mat=None):
    """A needle over the dial at `m`, turned by the sum of `recs`."""
    p = []
    f35.placed(m, lambda: p.append(kit.box(node + "_needle", (0, rad * (long - 0.18) / 2, 0.0016),
                                           (wide, rad * (long + 0.18), 0.0005), mat or mats.needle, bevel=0)))
    f35.placed(m, lambda: p.append(kit.cyl(node + "_hub", (0, 0, 0.0017), max(rad * 0.09, 0.0014), 0.0010, mats.dial,
                                           rot=(0, 0, 0), verts=16)))
    r.anim(node, p, m @ Vector((0, 0, 0.0016)),
           [dict(rec, centre=[0, 0, 0], axis=r.face_axis(m, (0, 0, -1))) for rec in recs])


def hsi_hands(m, rad, mats):
    """The horizontal situation indicator's hands over its card (TO 1F-15A-1): the course arrow with its deviation bar,
    the command heading marker on the rim and the bearing pointer across it; cockpit3d.gd _f15c_hsi turns them."""
    box = kit.box

    def hand(node, z, parts, prop, slide=None):
        p = []
        f35.placed(m, lambda: p.extend(box(node + "_%d" % i, (x * rad, y * rad, z), (w * rad, h * rad, 0.0004), mats.needle,
                                           rot=(0, 0, a), bevel=0) for i, (x, y, w, h, a) in enumerate(parts)))
        recs = [{"prop": "f15c/hsi/" + prop, "factor": 1.0, "offset": 0.0, "centre": [0, 0, 0],
                 "axis": r.face_axis(m, (0, 0, -1))}]
        if slide:
            recs.append({"prop": "f15c/hsi/" + slide, "type": "translate", "axis": r.face_axis(m, (1, 0, 0)),
                         "factor": 0.42 * rad / r.PRESENT_SCALE, "offset": 0.0})
        r.anim(node, p, m @ Vector((0, 0, z)), recs)

    hand("HSI_CRS", 0.0014, [(0, 0.52, 0.035, 0.36, 0), (0.05, 0.62, 0.035, 0.14, 40), (-0.05, 0.62, 0.035, 0.14, -40),
                             (0, -0.52, 0.035, 0.36, 0)], "course")
    hand("HSI_DEV", 0.0012, [(0, 0, 0.035, 0.62, 0)], "course", "deviation")
    hand("HSI_BUG", 0.0016, [(-0.06, 0.93, 0.07, 0.10, 0), (0.06, 0.93, 0.07, 0.10, 0)], "heading")
    hand("HSI_BRG", 0.0016, [(0, 0.80, 0.10, 0.10, 45), (0, -0.80, 0.05, 0.14, 0)], "bearing")


def instruments(mats):
    for name, *box in F["cases"]:
        case(name, box, CASE_D, mats)
    for name, (share, at, half, prop, scale) in GAUGES.items():
        x, y, rp = F["dials"][name]
        m, rad = pg(x, y, DIAL_D), rp * S * share
        if name not in [c[0] for c in F["cases"]]:
            f35.placed(pg(x, y), lambda: kit.cyl("round_" + name, (0, 0, CASE_D / 2), rp * S, CASE_D, mats.plate,
                                                 rot=(0, 0, 0), verts=40))
        photo("dial_" + name, m, rad, at, half)
        rim("rim_" + name, m, rad, mats)
        if prop is None:  # the fuel flow, 1,000 lb/h: the sum of its digits' records
            recs = [{"prop": f"f16/cockpit/fuel-flow-digit-{d}", "factor": scale[0] * 10.0 ** (d - 4),
                     "offset": scale[1] if d == 4 else 0.0} for d in (3, 4, 5)]
        elif isinstance(scale, tuple):
            recs = [{"prop": prop, "factor": scale[0], "offset": scale[1]}]
        else:
            recs = [{"prop": prop, "table": scale}]
        pointer(name, m, rad, mats, recs, wide=0.0011 if rp < 25 else 0.0016)
    # The pitch ratio gauge (its marks: 0 at -108.6 deg, 1 at 116.3 from the top).
    x, y, rp = F["dials"]["PRATIO"]
    m = pg(x, y, 0.0036)
    f35.placed(pg(x, y), lambda: kit.cyl("round_PRATIO", (0, 0, 0.0015), rp * S + 0.002, 0.003, mats.plate,
                                         rot=(0, 0, 0), verts=32))
    photo("dial_PRATIO", m, rp * S, (2823, 2710), 90)
    pointer("PRATIO", m, rp * S, mats, [{"prop": "f15c/pitch-ratio", "factor": 224.9, "offset": -108.6}], wide=0.0011)
    # The clock: its two hands.
    x, y, rp = F["dials"]["CLK"]
    m, rad = pg(x, y, DIAL_D), rp * S * 0.95
    photo("dial_CLK", m, rad, (2928, 3307), 110)
    rim("rim_CLK", m, rad, mats)
    for name, long, rate in (("CLOCK_H", 0.55, 360.0 / 43200.0), ("CLOCK_M", 0.88, 360.0 / 3600.0)):
        pointer(name, m @ Matrix.Translation((0, 0, 0.0006 * (name[-1] == "M"))), rad, mats,
                [{"prop": "instrumentation/clock/indicated-sec", "factor": rate, "offset": 0.0}], long=long)
    # The two attitude balls.
    for name, k in (("ADI", 1.22), ("SBY_ADI", 1.20)):
        x, y, rp = F["dials"][name]
        m, rad = pg(x, y, DIAL_D), rp * S
        r.adi(m, rad * k, mats, case=False)
        if name != "ADI":
            r.ANIMS["SBY_ADI_ball"] = r.ANIMS.pop("ADI_ball")
        else:
            main_ball = r.ANIMS["ADI_ball"]
        mask("mask_" + name, m @ Matrix.Translation((0, 0, 0.0006)), rad * k * 0.70, rad * 1.02, mats.dial)
        photo("ring_" + name, m @ Matrix.Translation((0, 0, 0.0009)), rad * k * 0.76, (128, 3150), 38, ring=rad * k * 0.70)
        rim("rim_" + name, m, rad * k * 0.77, mats, d=0.0035)
    r.ANIMS["ADI_ball"] = main_ball
    # The horizontal situation indicator: its compass card turns under a fixed lubber line and jet.
    x, y, rp = F["dials"]["HSI"]
    m, rad = pg(x, y, DIAL_D), rp * S * 0.95
    card = photo("hsi_card", m, rad, (2416, 1279), 252)
    r.anim("HSI_CARD", [card], m.translation, [{"prop": "instrumentation/magnetic-compass/indicated-heading-deg",
                                               "centre": [0, 0, 0], "axis": r.face_axis(m, (0, 0, 1)), "factor": 1.0,
                                               "offset": 0.0}])
    hsi_hands(m, rad, mats)
    rim("rim_HSI", m, rad, mats)
    f35.placed(m, lambda: (kit.box("hsi_lubber", (0, rad * 0.94, 0.0012), (0.0014, rad * 0.14, 0.0004), mats.needle, bevel=0),
                           kit.box("hsi_jet", (0, 0, 0.0012), (0.0014, 0.012, 0.0004), mats.needle, bevel=0),
                           kit.box("hsi_jet_wing", (0, 0.001, 0.0012), (0.011, 0.0014, 0.0004), mats.needle, bevel=0)))
    for node, kx, ky in (("BAZ_HSI_HDG", 934, 1122), ("BAZ_HSI_CRS", 1041, 1122), ("BAZ_ADI_L", 936, 995), ("BAZ_ADI_R", 1037, 995)):
        f35.put_rotary(node, pg(kx, ky, CASE_D), mats, "f15i/console/" + node.lower(), (), slide=True, r=0.0065, h=0.010,
                       mat=mats.hud_mount_l, ribs=10)
    fuel(mats)


FUEL_RIGHT = 3051  # and its column at the case's right edge (BINGO ends at 3047)
FUEL_TOP = 1537  # the photo's row at the top of the case (its title starts at row 1542)
FUEL_WORDS = (("TANK 1", 2755, 1885, 2820, 1901), ("INTL WING", 2698, 1907, 2806, 1923), ("FEED", 2736, 1944, 2791, 1960),
              ("BIT", 2778, 1988, 2809, 2004), ("EXT WING", 2920, 1900, 3024, 1916), ("EXT CTR", 2937, 1945, 3030, 1961),
              ("CONF TANK", 2920, 1978, 2974, 2015), ("FUEL QTY", 2787, 1542, 2945, 1567), ("BINGO", 2988, 1592, 3047, 1607))
PHOTO_WORDS = []  # the dial photo's own legends: (words, points), for hidden_labels


def small_lever(name, mats):
    """The Ra'am's fuel selector lever at the size of the F-15C's narrower case, so that it leaves the legends free."""
    parts = r.lever_knob(name, mats)
    for p in parts:
        bpy.data.objects[p].data.transform(Matrix.Diagonal((0.8, 0.8, 0.6, 1.0)))
    return parts


def fuel(mats):
    """The fuel quantity indicator: the photo's face, one needle on the internal fuel, the counters, the bingo index and
    knob and the selector, a lever."""
    x0, y0, x1, y1 = F["cases"][[c[0] for c in F["cases"]].index("FUEL_QTY")][1:]
    k, m = (x1 - x0) / 96.0, pg((x0 + x1) / 2, (y0 + y1) / 2, DIAL_D)
    w, h = (x1 - x0 - 6) * S / 2, (y1 - y0 - 6) * S / 2
    me = bpy.data.meshes.new("dial_FUEL")
    me.from_pydata([(-w, -h, 0), (w, -h, 0), (w, h, 0), (-w, h, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name="UVMap")
    for li, (u, v) in enumerate(((2687, 2038), (FUEL_RIGHT, 2038), (FUEL_RIGHT, FUEL_TOP), (2687, FUEL_TOP))):
        uv.data[li].uv = (u / ATLAS, 1 - v / ATLAS)
    me.materials.append(FG[1])
    o = bpy.data.objects.new("dial_FUEL", me)
    kit.scene().collection.objects.link(o)
    o.matrix_world = m

    def at(u, v, d=DIAL_D):  # (the Ra'am's page pixels, read with the photo's row 1547 at the top)
        f = (1547 - FUEL_TOP + (v - 956.5) / 129.0 * 491) / (2038 - FUEL_TOP)
        return pg(x0 + (u - 916) * k * 356 / (FUEL_RIGHT - 2687), y0 + f * (y1 - y0), d)

    face = lambda u, v: m @ Vector((((u - 2687) / (FUEL_RIGHT - 2687) * 2 - 1) * w, (1 - (v - FUEL_TOP) / (2038 - FUEL_TOP) * 2) * h, 0))
    for word, u0, v0, u1, v1 in FUEL_WORDS:
        PHOTO_WORDS.append((word, [face(u0 + (u1 - u0) * i / 8, v0 + (v1 - v0) * j / 4) for i in range(9) for j in range(5)]))
    fq, lb = at(964, 995), 222.0 / 14000.0  # (the Ra'am's scale: 0 to 14,000 lb from 245 to 467 deg)
    pointer("FUEL_QTY", fq, 0.020, mats, [{"prop": "f16/fuel/hand-fwd-lag", "factor": lb, "offset": 245.0},
                                          {"prop": "f16/fuel/hand-aft-lag", "factor": lb, "offset": 0.0}])
    bug = []
    f35.placed(fq, lambda: bug.append(kit.box("FUEL_BINGO_bug", (0, 0.0205, 0.0012), (0.0028, 0.0035, 0.0006), mats.red,
                                              bevel=0)))
    r.anim("FUEL_BINGO", bug, fq @ Vector((0, 0, 0.0012)),
           [{"prop": "f15i/fuel/bingo-index", "centre": [0, 0, 0], "axis": r.face_axis(fq, (0, 0, -1)), "factor": lb,
             "offset": 245.0}])
    f35.put_rotary("FUEL_QTY_SEL", at(963, 1061), mats, "f15i/fuel/qty-sel", ("",) * 7, deg=45.0, knob=small_lever)
    f35.put_rotary("FUEL_BINGO_SET", at(1003, 988), mats, "f15i/fuel/bingo-set", ("", ""), r=0.0042)
    for name, x, y, wide in (("fuel_total", 964, 1014, 25), ("fuel_left", 946, 1033, 19), ("fuel_right", 981, 1033, 19)):
        c = at(x, y, DIAL_D + 0.0004)
        f35.placed(c, lambda: kit.box("cnt_" + name, (0, 0, 0), (wide * S, 7.5 * S, 0.0008), mats.seal, bevel=0))
        r.readout(name, c)


# --- the displays --------------------------------------------------------------------------------------------------

def key(node, m, w, h, mats, t="", cap=0.0025, prop=None, mat=None, mark=None, round_=False):
    """A push key; with a `node` it moves with a click. `mark`: a white line on it, (width, height)."""
    mat, parts = mat or mats.hat, ["c_" + node]
    f35.placed(m, lambda: kit.cyl(f"c_{node}", (0, 0, 0.0016), w / 2, 0.0032, mat, rot=(0, 0, 0)) if round_ else
               kit.box(f"c_{node}", (0, 0, 0.0016), (w, h, 0.0032), mat, bevel=0.0007))
    if mark:
        f35.placed(m, lambda: kit.box(f"c_{node}_mark", (0, 0, 0.0033), (*mark, 0.0004), mats.label, bevel=0))
        parts.append(f"c_{node}_mark")
    if prop:
        f35.put_push(node, m, mats, prop, travel=0.0012, parts=parts)
    if t:
        bpy.context.view_layer.update()
        r.printed(lambda x, y: m @ Matrix.Translation((x, -y, 0.0)), 0, 0, t, cap, mats.label, node + "_print", tol=0.01)
        if prop:
            f35.REG[node]["parts"].append(node + "_print")


def displays(mats):
    # The multifunction display, lower left: its bezel, five keys above, five down each side, a row below, rockers.
    d = F["mfd"]
    x0, y0, x1, y1 = d["bezel"]
    gx0, gy0, gx1, gy1 = d["glass"]
    for k, b in enumerate(((x0, y0, x1, gy0), (x0, gy1, x1, y1), (x0, gy0, gx0, gy1), (gx1, gy0, x1, gy1))):
        plate(f"mfd_bezel{k}", rect(*b), -0.002, 0.012, mats.bezel, bevel=0.0)
    r.SCREENS["MPCD"] = r.screen("MPCD", pg((gx0 + gx1) / 2, (gy0 + gy1) / 2, 0.006), (gx1 - gx0) * S, (gy1 - gy0) * S,
                                 mats.screen)
    for k, x in enumerate(d["top"]):
        for s, y in (("T", 902), ("B", d["bottom_y"])):
            key(f"mfd_{s}{k + 1}", pg(x, y, 0.012), 0.013, 0.0085, mats)
            MFD_AT[f"MPCD_{s}{k + 1}"] = pg(x, y, 0.012).translation
    for k, y in enumerate(d["side"]):
        for s, x in (("L", 568), ("R", 746)):
            key(f"mfd_{s}{k + 1}", pg(x, y, 0.012), 0.0095, 0.013, mats)
            MFD_AT[f"MPCD_{s}{k + 1}"] = pg(x, y, 0.012).translation
    for k, (x, y) in enumerate(d["rockers"]):
        key(f"BAZ_MFD_ROCKER_{k + 1}", pg(x, y, 0.012), 0.017, 0.011, mats, prop=f"f15i/console/baz_mfd_rocker_{k + 1}")
    jk = pg(597, 1118, 0.012)
    f35.put_rotary("JETT_KNOB", jk, mats, "f15i/armt/jett-knob", ("",) * 4, deg=40.0, r=0.0125, h=0.014, mat=mats.knob)
    f35.placed(jk, lambda: kit.cyl("jett_knob_red", (0, 0, 0.0145), 0.0085, 0.002, mats.red_cap, rot=(0, 0, 0), verts=24))
    bpy.context.view_layer.update()
    r.printed(lambda u, v: pg(u, v, 0.0275), 597, 1118, "JETT", 0.0030, mats.bow_print, "jett_knob_print", tol=0.01)
    for t, x, y in (("OFF", 578, 1106), ("COMBAT", 597, 1093.5), ("A/A", 617, 1106), ("A/G", 620, 1118)):
        r.printed(lambda u, v: pg(u, v, 0.012), x, y, t, 3.8 * S, mats.label, "lbl_jett")
    # The radar scope: its sunshade's walls, the glass deep in it, the strip of its knobs.
    v = F["vsd"]
    shade(mats, v["housing"], 0.0, VSD_D)
    gx0, gy0, gx1, gy1 = v["glass"]
    r.SCREENS["MPD_L"] = r.screen("MPD_L", pg((gx0 + gx1) / 2, (gy0 + gy1) / 2, 0.047), (gx1 - gx0) * S, (gy1 - gy0) * S,
                                  mats.screen)
    plate("vsd_back", v["housing"], 0.0, 0.045, mats.dial, bevel=0.0)
    plate("vsd_strip", v["strip"], 0.0, FIRE_D, mats.plate)
    f35.put_toggle("BAZ_VSD_CONT", pg(688, 752, FIRE_D), mats, "f15i/console/baz_vsd_cont", length=0.010)
    for node, y in (("BAZ_VSD_SYM", 788), ("BAZ_VSD_BRT", 836)):
        f35.put_rotary(node, pg(684, y, FIRE_D), mats, "f15i/console/" + node.lower(), (), slide=True, r=0.0085, h=0.012,
                       mat=mats.gear_knob, ribs=12)
    # The radar warning scope: round, in its case.
    x, y, rp = F["dials"]["TEWS"]
    plate("tews_case", F["tews"], 0.0, TEWS_D, mats.plate, bevel=0.002)
    m = pg(x, y, TEWS_D)
    r.SCREENS["MPD_R"] = r.screen("MPD_R", m @ Matrix.Translation((0, 0, 0.0008)), 2 * rp * S, 2 * rp * S, mats.screen)
    mask("tews_mask", m @ Matrix.Translation((0, 0, 0.0016)), rp * S * 0.99, rp * S * 1.03, mats.dial)
    rim("tews_rim", m @ Matrix.Translation((0, 0, 0.002)), rp * S, mats, d=0.004)
    f35.put_rotary("BAZ_TEWS_INT", pg(1311, 832, TEWS_D), mats, "f15i/console/baz_tews_int", (), slide=True, r=0.0055,
                   h=0.009)
    up_front(mats)


def shade(mats, pts, d0, d1, t=0.0025):
    """The scope's sunshade: thin walls standing on the closed page outline `pts`."""
    bm = bmesh.new()
    cx, cy = sum(p[0] for p in pts) / len(pts), sum(p[1] for p in pts) / len(pts)
    ox, oy = F["centre"], F["row0"]

    def ring(k, d):
        out = []
        for x, y in pts:
            q = 1 - k / math.hypot(x - cx, y - cy)
            out.append(bm.verts.new(((cx + (x - cx) * q - ox) * S, -(cy + (y - cy) * q - oy) * S, d)))
        return out
    a, b, c, e = ring(0, d0), ring(0, d1), ring(t / S, d1), ring(t / S, d0)
    n = len(pts)
    for p, q in ((a, b), (b, c), (c, e)):
        for i in range(n):
            bm.faces.new((p[i], p[(i + 1) % n], q[(i + 1) % n], q[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    f35._mesh("vsd_shade", bm, mats.hood).matrix_world = pg(ox, oy)


# The up-front control display's keys that the sim's up-front control has (its key numbers, iaf-avionics F15Key).
UFC_KEYS = {"ENT": None, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5, "6": 6, "7": 7, "8": 8, "9": 9, "0": 0, "CLR": 11,
            "MENU": 12, "DAT": 18, "MRK": 50, "\u00b7": 41}
# The keypad's second legends as the picture shows them: the Hebrew letters down the right edge, a Latin one below.
UFC_LETTERS = {"2": ("דהו", "N"), "3": ("אבג", ""), "4": ("מנ", "W"), "5": ("יכל", "A"), "6": ("זחט", "E"),
               "7": ("רשת", "R"), "8": ("צק", "S"), "9": ("סעפ", "B")}
UFC_AT = {}
MFD_AT = {}  # the lower left display's keys (<out>.json "buttons": cockpit3d.gd _attach)


def up_front(mats):
    """The up-front control display (Astronautics' UFCD) as its product picture shows it."""
    u = F["ufcd"]
    w, h = u["w"], u["h"]
    cx, cy, dw, dh = u["display"]
    f35.placed(ufcd(0, 0), lambda: kit.box("ufcd_body", (0, 0, -0.045), (w / 1000 - 0.012, h / 1000 - 0.012, 0.080),
                                           mats.housing, bevel=0.002))
    pieces = ((-w / 2, -h / 2, w / 2, cy - dh / 2), (-w / 2, cy + dh / 2, w / 2, h / 2),
              (-w / 2, cy - dh / 2, cx - dw / 2, cy + dh / 2), (cx + dw / 2, cy - dh / 2, w / 2, cy + dh / 2))
    for k, (x0, y0, x1, y1) in enumerate(pieces):
        f35.placed(ufcd((x0 + x1) / 2, (y0 + y1) / 2), lambda: kit.box(f"ufcd_face{k}", (0, 0, -0.003),
                                                                   ((x1 - x0) / 1000, (y1 - y0) / 1000, 0.006), mats.bezel, bevel=0))
    r.SCREENS["UFC_LCD"] = r.screen("UFC_LCD", ufcd(cx, cy, -0.002), dw / 1000, dh / 1000, mats.screen)

    def put(name, x, y, kw, kh, t="", number=None, cap=0.0032, **k):
        if number is None:  # a key the F-15's up-front control has none for: a node of its own
            node = "BAZ_UFCD_" + name.upper()
            key(node, ufcd(x, y), kw, kh, mats, t, cap, prop="f15i/console/" + node.lower(), **k)
        else:
            key("ufcd_" + name, ufcd(x, y), kw, kh, mats, t, cap, **k)
            UFC_AT[number] = [round((x - cx) / dw + 0.5, 4), round(0.5 - (y - cy) / dh, 4)]

    def on_key(x, y, t, cap):
        r.printed(lambda a, b: ufcd(a, -b), x, -y, t, cap, mats.label, "ufcd_letters", tol=0.01)
    kx, ky, px, py = u["keypad"]
    for k in range(9):
        t = str(k + 1)
        x, y = kx + px * (k % 3), ky - py * (k // 3)
        put(t, x, y, 0.0115, 0.0115, number=UFC_KEYS[t], mat=mats.key_blue)
        on_key(x - 2.6, y + 2.2, t, 0.0044)
        hebrew, latin = UFC_LETTERS.get(t, ("", ""))
        for n, c in enumerate(hebrew):
            on_key(x + 3.6, y + 3.2 - 3.2 * n, c, 0.0017)
        if latin:
            on_key(x, y - 3.4, latin, 0.0020)
    for k, (name, t, number) in enumerate((("0", "0", 0), ("DOT", "\u00b7", 41), ("MINUS", "-", None))):
        put(name, kx + px * k, ky - py * 3, 0.0115, 0.0115, t, number, 0.0044, mat=mats.key_blue)
    for t, word, x, y, kw in (("ENT", "ENTER", kx + px / 2, 20, 0.0245), ("CLR", "CLR", kx + px * 2, 20, 0.0115),
                              ("LNG", "LNG", kx + px * 2, 6, 0.0115)):
        put(t, x, y, kw, 0.0115, word, UFC_KEYS.get(t), 0.0045 if t == "ENT" else 0.0030, mat=mats.key_blue)
    put("MRK", -43, 88, 0.0125, 0.0125, "MRK", UFC_KEYS["MRK"], 0.0026, round_=True)
    for t, y in (("MENU", -31), ("MSN", -46), ("COM", -73), ("DAT", -88)):
        put(t, -89, y, 0.0165, 0.0110, t, UFC_KEYS.get(t), 0.0032)
    cursor = ufcd(-77, 3)
    f35.placed(cursor, lambda: kit.cyl("ufcd_cursor_base", (0, 0, 0.0004), 0.0105, 0.0008, mats.knob, rot=(0, 0, 0)))
    f35.placed(cursor, lambda: (kit.box("ufcd_cursor_v", (0, 0, 0.0016), (0.007, 0.019, 0.0032), mats.hat, bevel=0.001),
                                kit.box("ufcd_cursor_h", (0, 0, 0.0016), (0.019, 0.007, 0.0032), mats.hat, bevel=0.001)))
    f35.put_push("BAZ_UFCD_CURSOR", cursor, mats, "f15i/console/baz_ufcd_cursor", travel=0.0012,
                 parts=["ufcd_cursor_v", "ufcd_cursor_h"])
    for k, x in enumerate(u["soft_x"]):
        put(f"top{k}", x, u["soft_top"], 0.0110, 0.0085, mark=(0.0007, 0.0045))
        put(f"bottom{k}", x, u["soft_bottom"], 0.0110, 0.0085, mark=(0.0007, 0.0045))
    for k, y in enumerate(u["soft_side"]):
        put(f"left{k}", cx - 51, y, 0.0075, 0.0100, number=31 + k, mark=(0.0045, 0.0007))
        put(f"right{k}", cx + 51, y, 0.0075, 0.0100, number=40 - k, mark=(0.0045, 0.0007))
    for node, x, y in (("BAZ_UFCD_K1", -58, -31), ("BAZ_UFCD_K2", -58, -58), ("BAZ_UFCD_K3", 88, -31), ("BAZ_UFCD_K4", 88, -58)):
        f35.put_rotary(node, ufcd(x, y), mats, "f15i/console/" + node.lower(), (), slide=True, r=0.0085, h=0.013, ribs=14)
    # PWR, DSPLY, HUD, DAY / NIGHT / OFF along the bottom, each word over its switch; the INS rotary; MASTER CAUTION; AI, SAM.
    t = f35.put_toggle
    t("PWR_UFCD", ufcd(-62, -84), mats, "f15i/power/ufcd", modelled=1.0, length=0.011)
    t("BAZ_UFCD_DSPLY", ufcd(-25, -84), mats, "f15i/console/baz_ufcd_dsply", length=0.011)
    t("HUD_BRT", ufcd(11, -84), mats, "f15i/hud/brt", modelled=1.0, length=0.011)
    t("HUD_DAY", ufcd(46, -84), mats, "f15i/hud/day", lo=0.0, hi=2.0, length=0.011)
    f35.REG["HUD_DAY"]["control"] = None  # (the Ra'am's DAY / AUTO / NIGHT: the sim's one switch)
    f35.REG["HUD_DAY"]["anim"][0].update(prop="f16/avionics/hud-brt-switch", factor=f35.TOGGLE_DEG / 2, offset=0.0)
    # The picture's knob: OFF at the top, STORE and GC clockwise from it, a fourth word half hidden (NAV); two more blank.
    f35.put_rotary("INS", ufcd(86, -4), mats, "f15i/sensor/ins", ("",) * 6, deg=36.0, r=0.0065, ribs=8)
    for t_, x, y in (("OFF", 83.0, 8.6), ("STORE", 91.5, 8.6), ("GC", 97.5, 4.2), ("NAV", 98.6, -3.5)):
        r.printed(lambda a, b: ufcd(a, -b), x, -y, t_, 0.0015, mats.label, "lbl_ufcd")
    f35.REG["INS"]["anim"][0]["offset"] = 10.0
    f35.put_rotary("BAZ_UFCD_BRT", ufcd(84, -85), mats, "f15i/console/baz_ufcd_brt", (), slide=True, r=0.0055, h=0.010)
    for t_, x, y, cap in (("PWR", -73, -84, 3), ("DSPLY", -25, -75, 3), ("HUD", 11, -75, 3), ("DAY", 58, -78, 3),
                          ("NIGHT", 60, -84, 3), ("OFF", 58, -90, 3), ("INS", 71, -4, 3), ("BRT", 70, -88, 3), ("CRSR", -63, -9, 2.4)):
        r.printed(lambda a, b: ufcd(a, -b), x, -y, t_, cap / 1000, mats.label, "lbl_ufcd")
    lamp = ufcd(85, 25, 0.0)
    r.lamp("lamp_master_caution_0", lamp, 0.022, 0.014, mats, "master_caution", "caution")
    r.lens_print("lamp_master_caution_0", "MASTER|CAUTION", 0.0029, mats, lamp)
    for key_, t_, x in (("rwr_ai", "AI", 79), ("rwr_sam", "SAM", 92)):
        m = ufcd(x, 41)
        r.lamp("lamp_" + key_, m, 0.0115, 0.0095, mats, key_, "fire")
        r.lens_print("lamp_" + key_, t_, 0.0032, mats, m)
    for k, (y, t) in enumerate(((74, "\u25e2 \u263c"), (63, "\u25e2 \u25d0"), (52, "\u25e2 ~"))):  # brightness, contrast, video
        key(f"BAZ_UFCD_ROCKER_{k + 1}", ufcd(87, y), 0.018, 0.008, mats, t, 0.0032,
            prop=f"f15i/console/baz_ufcd_rocker_{k + 1}")
    f35.REG["BAZ_UFCD_ROCKER_1"]["control"] = {"prop": "f15i/console/baz_ufcd_rocker_1", "mode": "slide", "min": 0.0,
                                               "max": 1.0, "step": 0.05, "wrap": False, "modelled": 1.0}


# --- the panel's switches, handles and lamps -------------------------------------------------------------------------

def stripes(name, x, y, w, h, d, mats, g="M"):
    """A yellow plate with black slanted bars, page px."""
    plate(name, rect(x - w / 2, y - h / 2, x + w / 2, y + h / 2), d - 0.002, d, mats.yellow, g, bevel=0)
    n = max(2, round(w / 14))
    for k in range(n):
        x0 = x - w / 2 + w * (k + 0.1) / n
        b = w / n * 0.5
        s = min(h * 0.6, w / n * 0.5)
        plate(f"{name}_b{k}", [(x0, y + h / 2), (x0 + b, y + h / 2), (x0 + b + s, y - h / 2), (x0 + s, y - h / 2)], d, d + 0.0003,
              mats.dial, g, bevel=0)


def panel(mats):
    """The main panel's plate, the knee panels, the pedestal and everything on them that is not a dial or a display."""
    plate("main_panel", F["face"], -0.004, 0.0, mats.panel, bevel=0)
    for g, k in (("WL", "knee_l"), ("WR", "knee_r")):
        plate("panel_" + g, F[k], -0.004, 0.0, mats.panel, g, bevel=0)
    # The four engine instruments' and the hydraulic gauges' plate lines: the panel's screws.
    for k, (x, y) in enumerate(((765, 873), (862, 873), (1112, 873), (1330, 873), (1430, 873), (765, 1145), (1112, 1145),
                                (1322, 1145), (1218, 1145), (1430, 1145), (875, 1160), (1108, 1160), (875, 1440), (1108, 1440))):
        f35.pscrew(pg(x, y), f"mp_screw{k}", 0, 0, 0.0, mats, r=0.0026)
    for part in F["legends"]:
        g = part["part"] if part["part"] in ("WL", "WR") else "M"
        for t, x, y, cap in part["legends"]:
            r.printed(lambda u, v: pg(u, v, 0.0, g), x, y, t, cap * S, mats.label, "lbl_front")
    # The fire warning and extinguishing panel.
    plate("fire_panel", F["fire"], 0.0, FIRE_D, mats.plate)
    for node, x, y, w, key_, words in (("lamp_eng_fire_0", 567, 843, 30, "eng_fire_l", "ENG|FIRE|PUSH"),
                                       ("lamp_eng_fire_1", 629, 843, 30, "eng_fire_r", "ENG|FIRE|PUSH"),
                                       ("lamp_amad_fire", 598, 812, 25, "amad_fire", "AMAD|FIRE|PUSH")):
        m = pg(x, y, FIRE_D)
        r.lamp(node, m, w * S, w * S, mats, key_, "fire_dark")
        r.lens_print(node, words, 4.2 * S, mats, m)
    stripes("fire_stripes", 633, 797, 32, 44, FIRE_D + 0.0015, mats)
    f35.put_toggle("FIRE_EXT", pg(633, 799, FIRE_D + 0.002), mats, "f15i/fire/ext", lo=-1.0, hi=1.0, modelled=0.0, rest=0.0,
                   length=0.012)
    # MASTER ARM; the switch under it (its use open).
    f35.put_toggle("MASTER_ARM", pg(771, 1055, 0.0), mats, "f15i/armt/master-arm", modelled=0.0, length=0.010)
    f35.put_toggle("BAZ_PANEL_SW", pg(771, 1100, 0.0), mats, "f15i/console/baz_panel_sw", length=0.010)
    # The centre column left of the ADI: EMERG JETT in its striped ring, the steer mode knob, the emergency brake.
    m = pg(895, 926)
    f35.placed(m, lambda: kit.cyl("emer_jett_ring", (0, 0, 0.004), 0.0178, 0.008, mats.yellow, rot=(0, 0, 0), verts=40))
    f35.placed(m, lambda: [kit.box(f"emer_jett_bar{k}", (0.0150 * math.cos(a), 0.0150 * math.sin(a), 0.0081), (0.0048, 0.0035, 0.0006),
                                   mats.dial, rot=(0, 0, math.degrees(a) + 35), bevel=0)
                           for k, a in enumerate(np.linspace(0, 2 * math.pi, 8, endpoint=False))])
    f35.put_push("EMER_JETT", m @ Matrix.Translation((0, 0, 0.004)), mats, "f15i/armt/emer-jett", w=0.023, mat=mats.hatg,
                 round_=True, bezel=False)
    r.on_button("EMER_JETT", lambda u, v: pg(u, v, 0.012), 895, 926, "PUSH|TO JETT", 0.0032, mats.bow_print)
    f35.put_rotary("BAZ_STEER_MODE", pg(895, 1012), mats, "f15i/console/baz_steer_mode", ("",) * 4, deg=40.0, r=0.0085, h=0.012)
    for t, x, y in (("NAV", 875, 996), ("TCN", 895, 987), ("ILS", 915, 996)):
        r.printed(lambda u, v: pg(u, v), x, y, t, 3.6 * S, mats.label, "lbl_steer")
    stripes("brake_stripes", 893, 1060, 34, 18, 0.0008, mats)
    brake = []
    f35.placed(pg(893, 1102), lambda: brake.extend((
        kit.box("emer_brake_stem", (0, 0, 0.008), (0.006, 0.010, 0.016), mats.alu, bevel=0.001).name,
        kit.box("emer_brake_grip", (0, 0, 0.020), (0.014, 0.046, 0.012), mats.yellow, bevel=0.0045).name)))
    f35.put_push("EMER_BRAKE", pg(893, 1102), mats, "f15i/emer-brake", pull=True, travel=f35.PULL_M, parts=brake)
    r.on_button("EMER_BRAKE", lambda u, v: pg(u, v, 0.02), 893, 1102, "PULL", 0.0042, mats.bow_black, 0.0095)
    # Right of the ADI: the A/G, ADI and VI buttons, the beacon light, the pedal adjust knob.
    plate("mode_strip", rect(1062, 884, 1101, 1026), -0.001, 0.003, mats.plate)
    for node, y, t in (("HUD_AG", 903, "A/G"), ("BAZ_MODE_ADI", 940, "ADI"), ("BAZ_MODE_VI", 977, "VI")):
        prop = "f15i/hud/mode-ag" if node == "HUD_AG" else "f15i/console/" + node.lower()
        f35.put_push(node, pg(1081, y, 0.003), mats, prop, w=0.0145, h=0.004, travel=0.002)
        r.on_button(node, lambda u, v: pg(u, v, 0.003), 1081, y, t, 0.0040, mats.label)
    f35.placed(pg(1081, 1040), lambda: (kit.cyl("beacon_rim", (0, 0, 0.002), 0.0085, 0.004, mats.bezel, rot=(0, 0, 0), verts=24),
                                        kit.cyl("beacon_lens", (0, 0, 0.0045), 0.0066, 0.002, mats.hud_mount, rot=(0, 0, 0), verts=24)))
    f35.put_push("PEDAL_ADJ", pg(1083, 1098), mats, "f15i/pedal-adj", w=0.022, round_=True, pull=True, travel=0.01)
    r.on_button("PEDAL_ADJ", lambda u, v: pg(u, v), 1083, 1098, "PULL", 0.0040, mats.bow_print)
    # The canopy unlocked light over the hydraulic gauges.
    m = pg(1388, 782, 0.0)
    plate("unlk_block", rect(1367, 768, 1409, 796), -0.001, 0.004, mats.plate)
    r.lamp("lamp_canopy", pg(1388, 782, 0.003), 34 * S, 20 * S, mats, "canopy", "fire")
    r.lens_print("lamp_canopy", "CANOPY|UNLOCKED", 4 * S, mats, pg(1388, 782, 0.003))
    low_left(mats)
    low_right(mats)
    pedestal(mats)


def low_left(mats):
    """The gear panel and the left knee panel."""
    for key_, x, y, t in (("gear_nose", 564, 1158, "NOSE"), ("gear_left", 550, 1174, "LEFT"), ("gear_right", 580, 1174, "RIGHT")):
        m = pg(x, y, 0.001)
        r.lamp(f"lamp_{key_}_0", m, 27 * S, 13 * S, mats, key_, "green")
        r.lens_print(f"lamp_{key_}_0", t, 5 * S, mats, m)
    gm, gear = pg(536, 1216), []
    f35.placed(gm, lambda: (kit.box("gear_slot", (0, 0, 0.0005), (0.008, 0.046, 0.001), mats.seal, bevel=0),
                            gear.extend((kit.box("gearm_lever", (0, 0, 0.022), (0.008, 0.009, 0.044), mats.alu, bevel=0.002),
                                         kit.cyl("gearm_wheel", (0, 0, 0.050), 0.020, 0.018, mats.wheel_red, rot=(0, 90, 0), verts=36),
                                         kit.cyl("gearm_lamp", (0, 0, 0.0695), 0.006, 0.002, mats.lens["gear"], rot=(0, 0, 0),
                                                 verts=20)))))
    r.LAMPS["lamp_gear_transit_0"] = (gear[-1], "gear_transit", "gear")
    r.anim("gear_handle", gear, gm @ Vector((0, 0, 0)), [{"prop": "controls/gear/gear-down", "centre": [0, 0, 0],
                                                          "axis": r.face_axis(gm, (1, 0, 0)), "factor": -30.0, "offset": 15.0}])
    f35.put_push("BAZ_TONE_SIL", pg(573, 1213), mats, "f15i/console/baz_tone_sil", w=0.009, round_=True)
    f35.put_toggle("PITCH_RATIO", pg(631, 1222), mats, "f15i/pitch-ratio", modelled=1.0, length=0.011)
    f35.put_toggle("HOOK", pg(488, 1105, 0.0, "WL"), mats, "f15i/hook", modelled=0.0)
    stripes("emerg_lg", 434, 1112, 62, 22, 0.0008, mats, "WL")
    plate("emerg_lg_tag", rect(406, 1127, 462, 1139), -0.001, 0.0008, mats.dial, "WL", bevel=0)
    r.printed(lambda u, v: pg(u, v, 0.0008, "WL"), 434, 1133, "EMERG LG", 5 * S, mats.label, "lbl_front")
    gm, dh = pg(430, 1190, 0.0, "WL"), []

    def handle():
        kit.box("alt_gear_stem", (0, 0, 0.010), (0.007, 0.010, 0.020), mats.alu, bevel=0.001)
        dh.append("alt_gear_stem")
        for k in range(6):
            dh.append(kit.box(f"alt_gear_b{k}", (0, 0.0215 - 0.0086 * k, 0.026), (0.015, 0.0087, 0.014),
                              mats.yellow if k % 2 == 0 else mats.hatg, bevel=0.0012).name)
    f35.placed(gm, handle)
    f35.put_push("ALT_GEAR", gm, mats, "f15i/gear/emer-handle", pull=True, travel=f35.PULL_M, parts=dh)
    for key_, colour, y in (("flap_transit", "caution", 1161), ("flap_down", "green", 1177)):
        m = pg(486, y, 0.0, "WL")
        r.lamp(f"lamp_{key_}", m, 32 * S, 14 * S, mats, key_, colour)
        r.lens_print(f"lamp_{key_}", "FLAP", 6 * S, mats, m)
    plate("radio_call", rect(466, 1206, 508, 1232), -0.001, 0.001, mats.dial, "WL", bevel=0)
    r.printed(lambda u, v: pg(u, v, 0.001, "WL"), 487, 1219, "802", 9 * S, mats.label, "lbl_front")


# The caution panel's words, three columns (TO 1F-15A-1 PDF p. 397): the sim's lamp of a light, None where it has none.
CAUTIONS = (
    ((1058, "SPD BK OUT", None), (1070.1, "RUD LMTR", None), (1082.2, "BST SYS MAL", "jet_bst_sys_mal"), (1094.3, "TOT TEMP HI", None),
     (1106.4, "L BST PMP", None), (1118.5, "L INLET", None), (1130.6, "IFF MODE 4", "jet_mode4"), (1142.7, "L GEN OUT", "jet_l_gen"),
     (1154.8, "HYDRAULIC", "jet_hyd"), (1166.9, "PITCH RATIO", "jet_pitch_ratio"), (1179, "L ENG CONTR", "jet_l_eng_contr"),
     (1191.1, "CAS YAW", "jet_cas_yaw"), (1203.2, "L BLEED AIR", None), (1215.3, "FUEL LOW", "jet_fuel_low"), (1227.4, "ECS", None)),
    ((1082.2, "ATTITUDE", None), (1094.3, "JFS LOW", None), (1106.4, "R BST PMP", None), (1118.5, "R INLET", None),
     (1130.6, "AV BIT", "av_bit"), (1142.7, "R GEN OUT", "jet_r_gen"), (1154.8, "OIL PRESS", "jet_oil_press"), (1166.9, "ROLL RATIO", "jet_roll_ratio"),
     (1179, "R ENG CONTR", "jet_r_eng_contr"), (1191.1, "CAS ROLL", "jet_cas_roll"), (1203.2, "R BLEED AIR", None),
     (1215.3, "BINGO FUEL", "jet_bingo"), (1227.4, "HOOK", "jet_hook")),
    ((1130.6, "EMER BST ON", "jet_emer_bst_on"), (1142.7, "INLET ICE", None), (1154.8, "ANTI-SKID", "jet_anti_skid"),
     (1166.9, "XFER PUMP", "jet_xfer_pump"), (1179, "AUTO PLT", "jet_auto_plt"), (1191.1, "CAS PITCH", "jet_cas_pitch"), (1203.2, "WNDSHLD HOT", None),
     (1215.3, "FUEL HOT", None), (1227.4, "OXYGEN", "jet_oxygen")))


def low_right(mats):
    """The starter handle, the cabin altimeter's plate and the right knee panel with the caution lights."""
    jm, jfs = pg(1364, 1184), []
    f35.placed(jm, lambda: jfs.extend((kit.box("jfsm_stem", (0, 0, 0.007), (0.006, 0.006, 0.014), mats.alu, bevel=0.001).name,
                                       kit.box("jfsm_t", (0, 0, 0.017), (0.012, 0.052, 0.010), mats.hud_mount, bevel=0.004).name)))
    f35.put_push("JFS_HANDLE", jm, mats, "f15i/engine/jfs-handle", pull=True, travel=f35.PULL_M, parts=jfs)
    plate("caution_box", rect(1473, 1048, 1565, 1236), 0.0, 0.004, mats.plate, "WR")
    for col, (x, rows) in enumerate(zip((1488.5, 1519, 1549.5), CAUTIONS)):
        for row, (y, words, key_) in enumerate(rows):
            m, node = pg(x, y, 0.0, "WR"), f"caution_{col}_{row}"
            w, h = 28.5 * S, 10.6 * S
            if key_:
                r.lamp(node, m, w, h, mats, key_, "caution_dark")
            else:
                f35.pbox(m, "cw_" + node, 0, 0, w, h, 0.0, 0.006, mats.screen, bevel=0.0006)
            a, _, b = words.rpartition(" ")
            words = (a + "|" + b) if a else b
            cap = min(3.6, 26.0 / (0.95 * max(map(len, words.split("|"))))) * S
            if key_:
                r.lens_print(node, words, cap, mats, m)
            else:
                bpy.context.view_layer.update()
                r.printed(lambda u, v: m @ Matrix.Translation((u, -v, 0.006)), 0, 0, words, cap, mats.bow_print, "lbl_caution")
    stripes("vent_stripes", 1586, 1158, 30, 60, 0.0008, mats, "WR")
    vm, vent = pg(1588, 1225, 0.0, "WR"), []
    f35.placed(vm, lambda: vent.extend((kit.box("emer_vent_stem", (0, 0, 0.008), (0.008, 0.008, 0.016), mats.alu, bevel=0.001).name,
                                        kit.box("emer_vent_grip", (0, 0, 0.020), (0.014, 0.046, 0.012), mats.yellow, bevel=0.0045).name)))
    f35.put_push("EMER_VENT", vm, mats, "f15i/ecs/emer-vent", pull=True, travel=f35.PULL_M, parts=vent)
    r._latching("EMER_VENT")


def pedestal(mats):
    """The pedestal under the standby instruments: the air outlet between its circuit breakers."""
    plate("vent_frame", rect(930, 1262, 1045, 1402), -0.001, 0.003, mats.plate)
    for k in range(7):
        f35.placed(pg(987, 1280 + 17.5 * k, 0.004) @ Matrix.Rotation(math.radians(30), 4, "X"),
                   lambda: kit.box(f"vent_slat{k}", (0, 0, 0), (0.088, 0.011, 0.0025), mats.hatg, bevel=0.0008))
    for s, x in (("l", 893), ("r", 1080)):
        for k in range(5):
            f35.placed(pg(x, 1277 + 17.5 * k), lambda: (
                kit.cyl(f"cb_{s}{k}_nut", (0, 0, 0.0015), 0.0052, 0.003, mats.alu, rot=(0, 0, 0), verts=12),
                kit.cyl(f"cb_{s}{k}", (0, 0, 0.004), 0.0036, 0.006, mats.hat, rot=(0, 0, 0), verts=16)))


# --- the hood and the HUD ----------------------------------------------------------------------------------------------

def rim_y(py):
    """The hood rim's distance ahead of the eye at page row `py`: nearest at the top, over the up-front display."""
    return F["y0"] - 0.19 + 0.07 * min(max((py - 620) / 330.0, 0.0), 1.0)


def hood(mats):
    """The glareshield: a rim round the panel's top (the TO's outline), its underside back to the panel, its top forward."""
    pts = f35.spline([(x, y, 0.0) for x, y in F["hood"]], 73)
    cx, z = F["centre"], lambda y: F["z0"] - (y - F["row0"]) * S
    t = 0.012
    rows = [[], [], [], [], [], []]
    for x, y, _ in pts:
        X, Z, Y = (x - cx) * S, z(y), rim_y(y)
        k = 1 - t / math.hypot(X, Z + 0.55)
        inner = lambda q: (X * q, -0.55 + (Z + 0.55) * q)
        (xi, zi), low = inner(k), max(0.0, (Z + 0.30) / 0.17)
        rows[0].append((xi, F["y0"] + 0.002, zi))
        rows[1].append((xi, Y + 0.003, zi))
        rows[2].append((X * (1 + k) / 2, Y, (Z + zi) / 2))
        rows[3].append((X, Y + 0.003, Z))
        rows[4].append((X * 1.02, Y + 0.16, Z - 0.012 * low))
        rows[5].append((X * 0.93, Y + 0.46, Z - 0.075 * low))
    verts = [v for row in rows for v in row]
    n = len(pts)
    faces = [(j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i) for j in range(5) for i in range(n - 1)]
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in verts]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = f35._mesh("hood", bm, mats.hood)
    o.data.shade_smooth()
    s = o.modifiers.new("solid", "SOLIDIFY")
    s.thickness, s.offset = 0.002, 0.0
    # The stack's cheeks: a dark plate each side of the up-front display back to the panel.
    for s_ in (-1, 1):
        x = s_ * (F["ufcd"]["w"] / 2000 + 0.0015)
        f35.sheet(f"stack_cheek{s_}", [(x, 0.698, -0.13), (x, 0.698, -0.345), (x, 0.585, -0.322), (x, 0.540, -0.13)][::s_], mats.plate,
                  0.002)
    f35.sheet("stack_floor", [(-0.103, 0.585, -0.323), (0.103, 0.585, -0.323), (0.103, 0.699, -0.345), (-0.103, 0.699, -0.345)], mats.plate, 0.002)
    # The sight's box on the hood, left of the HUD (the photos: a black box on a foot; its use open).
    kit.box("sight_foot", (-0.170, 0.60, -0.145), (0.052, 0.050, 0.030), mats.housing, bevel=0.003)
    kit.box("sight_box", (-0.170, 0.60, -0.122), (0.066, 0.060, 0.034), mats.hood, rot=(-8, 0, 0), bevel=0.003)


HUD_AT = 0.575  # the HUD's posts ahead of the eye (m)


def hud(mats):
    """The F-15A's head-up display: its base across the hood, two braced posts, the tall main glass and the lower glass
    leaning aft in front of it, the camera between them, its cable down to the left."""
    y = HUD_AT
    kit.box("hud_base", (0.0, y - 0.010, -0.102), (0.196, 0.060, 0.022), mats.bezel, bevel=0.003)
    kit.box("hud_base_lip", (0.0, y - 0.043, -0.099), (0.180, 0.006, 0.012), mats.plate, bevel=0.002)
    bar = kit.rounded_rect(0.007, 0.012, 0.002)
    for s in (-1, 1):
        foot, top = (s * 0.092, y, -0.092), (s * 0.086, y + 0.045, 0.058)
        kit.sweep(f"hud_post{s}", mats.bezel, bar, [foot, top], ref=(0, 1, 0))
        kit.sweep(f"hud_brace{s}", mats.bezel, bar, [(s * 0.092, y + 0.085, -0.092), (s * 0.087, y + 0.040, 0.030)], ref=(1, 0, 0))
        kit.box(f"hud_clip{s}", (s * 0.086, y + 0.045, 0.060), (0.010, 0.010, 0.012), mats.hud_mount, bevel=0.002)
        kit.sweep(f"hud_low_arm{s}", mats.bezel, kit.rounded_rect(0.005, 0.007, 0.0015),
                  [(s * 0.090, y + 0.004, -0.075), (s * 0.088, y - 0.030, -0.004)], ref=(0, 1, 0))

    lean = lambda z: y + 0.045 * (z + 0.092) / 0.150
    main_ = [(x, lean(z), z) for x, z in ((-0.084, -0.090), (0.084, -0.090), (0.082, 0.056), (0.045, 0.078), (-0.045, 0.078), (-0.082, 0.056))]
    low = [(x, y - 0.030 * (z + 0.075) / 0.071, z) for x, z in ((-0.085, -0.075), (0.085, -0.075), (0.085, -0.004), (-0.085, -0.004))]
    me = bpy.data.meshes.new("HUD_glass")  # both panes: the game draws this node's glass clear (cockpit3d.gd _glass)
    me.from_pydata(main_ + low, [], [tuple(range(6)), tuple(range(6, 10))])
    me.materials.append(mats.hud_glass)
    kit.scene().collection.objects.link(bpy.data.objects.new("HUD_glass", me))
    f35.placed(Matrix.Translation((0.030, y + 0.010, -0.074)), lambda: (
        kit.box("hud_camera", (0, 0, 0), (0.030, 0.040, 0.030), mats.bezel, bevel=0.003),
        kit.cyl("hud_camera_lens", (0, 0.024, 0.002), 0.010, 0.012, mats.dial, verts=20)))
    cable = f35.spline([(-0.085, y + 0.02, -0.095), (-0.112, y + 0.03, -0.098), (-0.135, y + 0.07, -0.122), (-0.150, y + 0.14, -0.160)], 26)
    kit.sweep("hud_cable", mats.hatg, [((0.0085 if k % 2 else 0.0075) * math.cos(a), (0.0085 if k % 2 else 0.0075) * math.sin(a))
                                       for k, a in enumerate(np.linspace(0, 2 * math.pi, 12, endpoint=False))], cable)


# --- the consoles -------------------------------------------------------------------------------------------------------

def poly(p):
    return [tuple(q) for q in p[1]] if len(p) == 2 else rect(*p[1:])


def small_part(kind, name, m, mats, args):
    """The Baz's own console items: a window, a dial, a grey key, a lamp cap, a ring fitting."""
    if kind == "W":
        w, h = args[0] * S, args[1] * S
        f35.placed(m, lambda: (kit.box(name + "_rim", (0, 0, 0.0012), (w + 0.004, h + 0.004, 0.0024), mats.bezel, bevel=0.001),
                               kit.box(name, (0, 0, 0.0020), (w, h, 0.0018), mats.screen, bevel=0)))
    elif kind == "n":
        f35.put_push(name, m, mats, "f15i/console/" + name.lower(), w=0.0135, mat=mats.key_grey, h=0.004, bezel=False)
    elif kind == "c":
        f35.placed(m, lambda: kit.box(name, (0, 0, 0.003), (0.0135, 0.0125, 0.006), mats.lamp_cap, bevel=0.0012))
    elif kind == "O":
        f35.placed(m, lambda: (kit.cyl(name, (0, 0, 0.003), 0.014, 0.006, mats.bezel, rot=(0, 0, 0), verts=28),
                               kit.cyl(name + "_in", (0, 0, 0.0065), 0.009, 0.002, mats.dial, rot=(0, 0, 0), verts=24)))
    elif kind == "D":
        rad = args[0] * S
        f35.placed(m, lambda: kit.cyl(name + "_case", (0, 0, 0.002), rad + 0.003, 0.004, mats.bezel, rot=(0, 0, 0), verts=36))
        top = m @ Matrix.Translation((0, 0, 0.0042))
        f35.placed(top, lambda: kit.cyl(name + "_face", (0, 0, 0), rad, 0.0004, mats.dial, rot=(0, 0, 0), verts=36))
        full, prop, words = ((5.0, "f16/cockpit/oxygen-liters-output", "LITERS") if name == "LOX" else
                             (500.0, "f16/avionics/oxy-psi", "PSI"))
        for k in range(11):
            a = math.radians(-90 + 18 * k)
            f35.placed(top, lambda: kit.box("tick", (math.sin(a) * rad * 0.84, math.cos(a) * rad * 0.84, 0.0004),
                                            (0.0006, rad * (0.2 if k % 5 == 0 else 0.12), 0.0003), mats.label,
                                            rot=(0, 0, -math.degrees(a)), bevel=0))
        bpy.context.view_layer.update()
        for t, x, y in (("0", -0.52, 0.10), (f"{full / 2:g}", 0, 0.52), (f"{full:g}", 0.50, 0.10), (words, 0, -0.45)):
            r.printed(lambda u, v: top @ Matrix.Translation((u, -v, 0.0002)), x * rad, -y * rad, t, 0.0030, mats.label, "lbl_dial")
        pointer(name, top, rad, mats, [{"prop": prop, "factor": 180.0 / full, "offset": -90.0}], wide=0.0012, long=0.72)


def console_controls(mats):
    n = 0
    for side in ("left", "right"):
        c = CON[side]
        r._slab(f"console_{side}", side, c["outline"], r.FLOOR_Z, r.CZ, mats.panel, mats.panel, uv=False)
        for p in c["panels"]:
            pts = poly(p)
            cx, cy = sum(q[0] for q in pts) / len(pts), sum(q[1] for q in pts) / len(pts)
            pts = [(x - math.copysign(1.2, x - cx), y - math.copysign(1.2, y - cy)) for x, y in pts]
            r._slab(f"cpanel_{side}_{p[0]}", side, pts, r.CZ, r.CZ + r.CONSOLE_D, mats.plate, mats.housing, uv=False)
            for k, (x, y) in enumerate(pts):
                f35.pscrew(r.cpage(side, x - math.copysign(5, x - cx), y - math.copysign(5, y - cy)), f"cs_{side}_{p[0]}{k}", 0, 0, 0.0, mats,
                           r=0.0016)
        bpy.context.view_layer.update()
        for lg in c["legends"]:
            t, x, y, cap = lg[:4]
            r.printed(lambda u, v: r.cpage(side, u, v), x, y, t, cap * S, mats.label, "lbl_console_" + side,
                      lg[4] if len(lg) > 4 else 0, reach=0.02)
        for item in c["controls"]:
            kind, x, y, node = item[:4]
            m = r.cpage(side, x, y)
            n += 1
            if kind in "WncOD":
                small_part(kind, node or f"sp{n}", m, mats, item[4:])
            elif node == "SLIPWAY":  # a lever, as the drawing and the photos show it: CLOSE, OPEN, ORIDE
                f35.put_toggle(node, m, mats, "f15i/fuel/slipway", hi=2.0, modelled=0.0, length=0.017, tip=0.0034)
            elif node and node in r.WIRED:
                r._wired(node, m, mats)
            elif node:
                r._control(node, kind, m, mats)
            else:
                r._part(kind, f"sp{n}", m, mats)
    for node in ("LT_FORMATION", "LT_TAIL_FLOOD"):
        f35.REG[node]["control"]["modelled"] = 0.0
    # The tank transfer switch: the system's 0 NORM, 1 L, 2 R, NORM at the centre (which of L and R is up: inferred).
    sw = f35.REG["CFT_EMERG_TRANS"]
    sw["control"]["modelled"] = 0.0
    sw["anim"] = [{"centre": [0, 0, 0], "axis": sw["anim"][0]["axis"],
                   "table": [[0, f35.TOGGLE_DEG / 2], [1, 0], [2, f35.TOGGLE_DEG]]}]


def throttle_quadrant(mats):
    """The throttles: the Ra'am's grips (the F-15's), shifted to the F-15C drawing's slots."""
    for k, x in enumerate((1284, 1350)):
        f35.placed(r.cpage("left", x, 694), lambda: kit.box(f"slot{k}", (0, 0, 0.0004), (0.030, 0.172, 0.0008), mats.seal, bevel=0))
    c = r.CONSOLES["left"]
    keep = dict(c)
    c.update(inner_px=c["inner_px"] - 203, fwd_py=c["fwd_py"] + 7)
    r.THROTTLE_X = (-0.352, -0.296)
    r.THROTTLE_Y = r.CONSOLE_FWD - (687 - keep["fwd_py"]) * S
    r.throttles(mats)
    c.update(keep)


def walls(mats):
    """The items on the side walls under the sills: the canopy jettison handle, the countermeasures unit, the three
    checklist cards, the canopy handle."""
    wall = Matrix.Translation((-0.375, 0.590, -0.462)) @ Matrix.Rotation(math.radians(72), 4, "X")
    parts = []

    def grip():  # a rounded grip with slanted black bands on a black arm, its white unlock lever at the side
        bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=20, radius=1.0)
        g = bpy.context.active_object
        g.name, g.scale = "canopy_jett", (0.0185, 0.0265, 0.0200)
        bpy.ops.object.transform_apply(scale=True)
        bpy.ops.object.shade_smooth()
        g.data.materials.append(mats.jett_yellow)
        for y in (-0.013, 0.002, 0.016):
            r.band(g, mats.hatg, Vector((0.35, 1.0, 0.25)).normalized(), (y,), 0.0060)
        parts.append(g.name)
        parts.append(kit.box("canopy_jett_unlock", (0.021, 0.004, 0.004), (0.007, 0.024, 0.007), mats.needle, bevel=0.002).name)
        parts.append(kit.box("canopy_jett_stem", (-0.004, -0.032, -0.004), (0.012, 0.022, 0.014), mats.knob, bevel=0.003).name)
    f35.placed(wall, grip)
    kit.sweep("canopy_jett_arm", mats.knob, kit.rounded_rect(0.020, 0.030, 0.004),
              [(-0.379, 0.602, -0.496), (-0.387, 0.612, -0.535), (-0.392, 0.622, -0.568)], ref=(0, 1, 0))
    kit.sweep("canopy_jett_bracket", mats.knob, kit.rounded_rect(0.012, 0.016, 0.003),
              [(-0.392, 0.622, -0.560), (-0.450, 0.640, -0.566)], ref=(0, 0, 1))
    f35.put_push("CANOPY_JETT", wall, mats, "f15i/canopy/jettison", pull=True, travel=f35.PULL_M, parts=parts)
    f35.REG["CANOPY_JETT"]["anim"][0]["axis"] = f35.gltf(Vector((0.0, -1.0, 0.0)))
    r._latching("CANOPY_JETT")
    # The countermeasures unit at the panel's right edge under the hood's end: three windows, a yellow guarded switch.
    cm = Matrix.Translation((0.392, 0.585, -0.342)) @ Matrix.Rotation(math.radians(-14), 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    f35.pbox(cm, "cm_unit", 0, 0, 0.066, 0.110, -0.030, 0.0, mats.plate, bevel=0.002)
    for k, y in enumerate((0.036, 0.016, -0.004)):
        f35.pbox(cm, f"cm_window{k}", 0.006, y, 0.030, 0.012, 0.0, 0.002, mats.screen, bevel=0.0006)
        f35.put_toggle(f"BAZ_CM_SW_{k + 1}", cm @ Matrix.Translation((-0.022, y, 0)), mats, f"f15i/console/baz_cm_sw_{k + 1}", length=0.009)
    f35.put_toggle("BAZ_CM_GUARD", cm @ Matrix.Translation((0.004, -0.034, 0)), mats, "f15i/console/baz_cm_guard", guard=mats.yellow, length=0.009)
    f35.put_push("BAZ_CM_PUSH", cm @ Matrix.Translation((-0.022, -0.036, 0)), mats, "f15i/console/baz_cm_push", w=0.008, round_=True)
    # Three white checklist cards along the right sill.
    x = Vector((0.08, -0.96, -0.26)).normalized()
    nrm = Vector((-0.80, -0.35, 0.48))
    nrm = (nrm - x * nrm.dot(x)).normalized()
    cards = Matrix((x, nrm.cross(x), nrm)).transposed().to_4x4()
    cards.translation = Vector((0.468, 0.535, -0.436))
    f35.pbox(cards, "cards_frame", 0, 0, 0.150, 0.074, -0.010, 0.0, mats.plate, bevel=0.002)
    for k, u in enumerate((-0.047, 0.0, 0.047)):
        f35.pbox(cards, f"card{k}", u, 0, 0.039, 0.062, 0.0, 0.0008, mats.card, bevel=0)
        for j in range(9):
            f35.pbox(cards, f"card{k}_l{j}", u - 0.003 * (j % 3), 0.024 - 0.006 * j, 0.029 - 0.006 * (j % 3), 0.0013, 0.0008, 0.0011, mats.hatg, bevel=0)
    # The canopy handle, a black lever with a ball, on the right wall.
    m, bits = Matrix.Translation((r.SILL_X - 0.070, 0.13, r.CZ + 0.10)), []
    f35.placed(m, lambda: bits.extend((kit.box("canopym_arm", (0, 0, 0.035), (0.010, 0.014, 0.085), mats.knob, bevel=0.003).name,
                                       kit.cyl("canopym_ball", (-0.006, 0, 0.082), 0.013, 0.026, mats.knob, rot=(0, 90, 0), verts=24).name)))
    bpy.data.objects["canopym_ball"].modifiers.new("b", "BEVEL").width = 0.008
    kit.box("canopy_quadrant", (r.SILL_X - 0.058, 0.13, r.CZ + 0.10), (0.010, 0.11, 0.045), mats.plate, bevel=0.002)
    f35.reg("CANOPY", bits, m.translation, [{"centre": [0, 0, 0], "axis": f35.gltf(Vector((1, 0, 0))), "factor": -40.0, "offset": 20.0}],
            {"prop": "f15i/canopy", "mode": "cycle", "min": 0.0, "max": 1.0, "step": 1.0, "wrap": True, "modelled": 0.0})


# --- the stick ----------------------------------------------------------------------------------------------------------

def stick(mats):
    """The stick with the Israeli grip the photos show: a square column out of its floor box, a smooth black neck, a wide
    flat head turned to the pilot with two hats, the red release button at its left, the trigger ahead, the paddle low."""
    sx, sy, sz = r.STICK_FOOT
    kit.box("stick_box", (sx, sy, sz + 0.02), (0.085, 0.10, 0.10), mats.gear_knob, bevel=0.004)
    kit.box("stickm_column", (sx, sy, sz + 0.150 + STICK_UP / 2), (0.050, 0.048, 0.180 + STICK_UP), mats.gear_knob, bevel=0.004)
    sz += STICK_UP
    kit.cyl("stickm_collar", (sx, sy, sz + 0.250), 0.026, 0.030, mats.alu, rot=(0, 0, 0), verts=32)
    sec = [(0.000, 4, 0.022, 0.024, 0.024, 0), (0.035, 4, 0.021, 0.024, 0.025, 0), (0.080, 8, 0.019, 0.023, 0.025, 0),
           (0.120, 14, 0.019, 0.024, 0.024, 0), (0.150, 24, 0.021, 0.025, 0.022, 0)]
    f35.grip("stickm_grip", (sx, sy, sz + 0.262), sec, mats.grip, n=24)
    # The head: a kidney plate 98 mm wide, 58 mm deep, leaning back to the pilot.
    c = Vector((sx + 0.002, sy + 0.010, sz + 0.425))
    head = Matrix.Translation(c) @ Matrix.Rotation(math.radians(34), 4, "X")
    rnd = [(0.050 * math.copysign(abs(math.cos(a)) ** 0.75, math.cos(a)), 0.029 * math.copysign(abs(math.sin(a)) ** 0.85, math.sin(a))
            - 0.006 * math.cos(a) ** 2) for a in np.linspace(0, 2 * math.pi, 36, endpoint=False)]
    f35.placed(head, lambda: kit.sweep("stickm_head", mats.grip, [(-x, y) for x, y in rnd], [(0, 0, -0.034), (0, 0, 0.0)], bevel=0.007, ref=(0, 1, 0)))
    nrm = (head.to_3x3() @ Vector((0, 0, 1))).normalized()
    for name, x, y, rad, four in (("trim", 0.004, 0.006, 0.0075, True), ("castle", 0.029, -0.004, 0.0070, True),
                                  ("auto_acq", -0.016, 0.014, 0.0045, False)):
        r.hotas_hat("stick", name, head @ Vector((x, y, 0.0)), nrm, rad, mats, four_way=four)
    f35.placed(head, lambda: (kit.cyl("stickm_pickle_seat", (-0.034, -0.010, 0.001), 0.0095, 0.004, mats.bezel, rot=(0, 0, 0), verts=24),
                              kit.cyl("stickh_pickle", (-0.034, -0.010, 0.004), 0.0072, 0.006, mats.pickle, rot=(0, 0, 0), verts=24)))
    r.hotas_reg("stick", "pickle", -nrm)
    kit.box("stickh_trigger", (sx, sy + 0.050, sz + 0.375), (0.010, 0.012, 0.030), mats.hatg, rot=(-18, 0, 0), bevel=0.004)
    r.hotas_reg("stick", "trigger", Vector((0, -1, 0)))
    kit.box("stickh_paddle", (sx, sy + 0.040, sz + 0.290), (0.022, 0.008, 0.030), mats.hatg, rot=(-20, 0, 0), bevel=0.002)
    r.hotas_reg("stick", "paddle", Vector((0, -1, 0)))
    f35.placed(Matrix.Translation((sx - 0.024, sy - 0.006, sz + 0.330)), lambda: kit.cyl("stickh_nws", (0, 0, 0), 0.0065, 0.008, mats.pickle, rot=(0, 90, 0), verts=20))
    r.hotas_reg("stick", "nws", Vector((1, 0, 0)))


def tub(mats):
    """The seat's ejection handles: yellow arches with dark webs at the cushion's front corners, as the photos show them,
    over the plainer ones of the shell's seat."""
    for s in (-1, 1):
        arch = [(math.cos(a), math.sin(a)) for a in np.linspace(0, math.pi, 17)]
        kit.sweep(f"ejectm_handle{s}", mats.yellow, kit.rounded_rect(0.026, 0.013, 0.004),
                  [(s * 0.2375, 0.4765 + 0.080 * u, -0.752 + 0.102 * v) for u, v in arch], ref=(1, 0, 0))
        kit.sweep(f"ejectm_web{s}", mats.knob, [(0.076 * u, 0.098 * v) for u, v in arch],
                  [(s * 0.2375 - 0.0095, 0.4765, -0.752), (s * 0.2375 + 0.0095, 0.4765, -0.752)], ref=(0, 1, 0))


def hidden_labels():
    """The printed legends a pilot cannot read from the seat: more than a tenth of their points behind a part standing
    within 8 cm of them (a knob, a handle, a case; the stick and the throttles pass)."""
    dg = bpy.context.evaluated_depsgraph_get()
    out = []
    printed_ = [(o["words"], [o.matrix_world @ v.co for v in o.data.vertices][::7])
                for o in kit.scene().objects if o.get("words")]
    for words, pts in printed_ + PHOTO_WORDS:
        by = {}
        for p in pts:
            ok, at, _, _, hit, _ = kit.scene().ray_cast(dg, Vector((0, 0, 0)), p.normalized(), distance=p.length - 0.0015)
            if ok and not hit.get("words") and (p - at).length < 0.08 and not hit.name.startswith(("stick", "throttle")) and not hit.name.endswith("_needle"):
                by[hit.name] = by.get(hit.name, 0) + 1
        n = sum(by.values())
        if n > 0.1 * len(pts):
            out.append(f"{words!r} {100 * n // len(pts)} % behind {', '.join(sorted(by, key=by.get, reverse=True)[:3])}")
    return out


_printed = r.printed


def printed(at, x, y, t, *a, **k):
    o = _printed(at, x, y, t, *a, **k)
    if o.name.startswith("lbl_"):
        o["words"] = t
    return o


r.printed = printed


def extra_materials(m, flat):
    mk = kit.material
    m.wheel_red = mk("gear_wheel_red", (0.11, 0.025, 0.018), roughness=0.6)
    m.key_grey = mk("key_grey", (0.22, 0.235, 0.26), roughness=0.6)
    m.key_blue = mk("key_blue", (0.095, 0.135, 0.165), roughness=0.5)  # the up-front display's keypad (its picture)
    m.lamp_cap = mk("lamp_cap", (0.030, 0.016, 0.010), roughness=0.5)
    m.card = mk("card_white", (0.42, 0.43, 0.42), roughness=0.8)
    m.pickle = mk("pickle_red", (0.42, 0.012, 0.010), roughness=0.45)
    m.hud_glass = mk("hud_combiner", (0.02, 0.05, 0.03), roughness=0.05)


_init = r.Mats.__init__


def _mats(self, flat=False):
    _init(self, flat)
    extra_materials(self, flat)


r.Mats.__init__ = _mats


def build_all(mats):
    atlas = os.environ.get("FG_ATLAS")  # (a preview's: the photo atlas itself; the game takes the shell's)
    for name, k in (("fg_photo", 0.5), ("fg_photo_dim", 0.40)):
        FG.append(kit.material(name, (k, k, k), roughness=0.5, **({"image": bpy.data.images.load(atlas)} if atlas and r.PREVIEW else {})))
    panel(mats)
    instruments(mats)
    displays(mats)
    hood(mats)
    hud(mats)
    r.arch.build(mats, f35.placed, r.anim, f35.gltf,
                 lambda node, o, k, colour: (r.LAMPS.__setitem__(node, (o, k, colour)), r.RIDES.__setitem__(node, "bow_items")))
    console_controls(mats)
    throttle_quadrant(mats)
    walls(mats)
    stick(mats)
    tub(mats)
    bpy.context.view_layer.update()
    if hidden := hidden_labels():
        raise SystemExit("hidden legend " + "; hidden legend ".join(hidden))
    for o in kit.scene().objects:  # the legends' letters with fewer triangles, as the Ra'am's
        if o.type == "MESH" and o.name.startswith("lbl_"):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts, edges=bm.edges)
            bm.to_mesh(o.data)
            bm.free()


r.build_all = build_all


def finish(out):
    """The Baz's own entries of <out>.json."""
    path = os.path.splitext(out)[0] + ".json"
    meta = json.load(open(path))
    meta["blank"] = {"MPD_L": [0.04, 0.09, 0.05], "MPD_R": [0.03, 0.08, 0.05], "MPCD": [0.06, 0.06, 0.07],
                     "UFC_LCD": [0.02, 0.03, 0.04]}
    meta["blank_power"] = {"UFC_LCD": "f15i/power/ufcd"}
    meta["emer_gen_lit"] = ["UFC_LCD"]
    # (at NIGHT_ATLAS the baked frames glowed grey round the plain black panel)
    meta["night_fills"] |= {"cockpit_baked": 1.2, "insert_grey": 1.5}
    meta["ufc_keys"] = UFC_AT
    ex, ey, ez = meta["eye"]
    meta["buttons"] = {n: [round(v, 5) for v in (ex + p.x * meta["scale"], ey + p.z * meta["scale"], ez - p.y * meta["scale"])]
                       for n, p in MFD_AT.items()}
    json.dump(meta, open(path, "w"), indent=1)


def main():
    r.main()
    if not r.PREVIEW:
        import sys
        finish(sys.argv[sys.argv.index("--glb") + 1])


if __name__ == "__main__":
    main()
