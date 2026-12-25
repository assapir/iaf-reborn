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
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("raam_cockpit3d", os.path.join(HERE, "..", "f15i", "cockpit3d.py"))
r = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(r)
kit, f35 = r.kit, r.f35

F = json.load(open(os.path.join(HERE, "front.json")))
S = F["scale"]
CON = json.load(open(os.path.join(HERE, "consoles.json")))
r.KEEP_PNG += ("cockpit_baked",)  # (BC1 shows its blocks in the dark paint)
r.SHELL_TINT = [0.26, 0.235, 0.22]
r.BAKE_ALSO = ("plate", "strip_grey", "heel")
r.NAME, r.SHELL = "f15c", "cockpit_fg.glb"
r.CONSOLES, r.CZ, r.CONSOLE_FWD, r.CONSOLE_IN = CON, -0.655, 0.607, 0.245
r.PLACES["S"] = S
r.STICK_FOOT = (0.0, 0.42, r.FLOOR_Z + 0.06)  # its head 0.45 m ahead, 0.50 under the eye (the photos of 2005)
STICK_UP = 0.070
# The canopy frame's parts as the photo of January 2024 shows them (arch.py): the mirrors long and hanging clear of the
# frame, the hand grips low, the lock / shoot lights on the windscreen's arch (windscreen()); its paint black, worn to
# the metal at the edges, its outer edge a rust-brown sealant line and the jet's grey.
r.arch.LOCK_SHOOT = ()
r.arch.MIRRORS = (("c", 0.0, 0.190, (0.0, -1.0, 0.05)), ("l", -54.0, 0.205, (-0.22, -1.0, 0.0)), ("r", 54.0, 0.205, (0.22, -1.0, 0.0)))
r.arch.MIRROR_AT = (-0.040, 0.066)
r.arch.GRIP = (88.0, 102.0)
r.arch.A_END = 122.0  # down to the sills (the rail of iaf-tools baz_rail.rs)
_B, _E = (0.017, 0.017, 0.018), (0.030, 0.030, 0.032)
r.arch.BOW_PAINT = [(0, _B), (3, _B), (4, _B), (5, _E), (6, _E), (7.6, _B), (9, _E), (10.6, _B), (12, _E), (13.2, _B), (13.5, (0.16, 0.065, 0.028)),
                    (14, (0.16, 0.065, 0.028)), (14.1, (0.10, 0.11, 0.12)), (15, (0.10, 0.11, 0.12))]
r.arch.BOW_WEAR = 0.11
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


GLASSES = []  # the round instruments' glasses: (name, frame, radius, height over the face), built last (glasses)


def screw_head(name, centre, r, rot, m):
    """The F-35I builder's domed screw head without its hidden lower half: a quarter of its triangles, 300 times."""
    bm, n = bmesh.new(), 8
    rows = [[bm.verts.new((q * r * math.cos(2 * math.pi * k / n), q * r * math.sin(2 * math.pi * k / n), 0.45 * r * math.sqrt(1 - q * q)))
             for k in range(n)] for q in (1.0, 0.72)]
    top = bm.verts.new((0, 0, 0.45 * r))
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((rows[0][k], rows[0][j], rows[1][j], rows[1][k]))
        bm.faces.new((rows[1][k], rows[1][j], top))
    for f in bm.faces:
        f.smooth = True
    o = f35._mesh(name, bm, m)
    o.data.transform(Matrix.Translation(centre) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4())
    return o


f35.screw_head = screw_head


def glasses(mats):
    """A slightly domed glass on each round instrument: the game draws only what it reflects (cockpit3d.gd _setup_light)."""
    n, rings = 24, (1.0, 0.72, 0.38)
    for name, m, rad, d in GLASSES:
        bm = bmesh.new()
        top = bm.verts.new((0, 0, d + 0.10 * rad))
        rows = [[bm.verts.new((q * rad * math.cos(2 * math.pi * k / n), q * rad * math.sin(2 * math.pi * k / n), d + 0.10 * rad * (1 - q * q)))
                 for k in range(n)] for q in rings]
        for a, b in zip(rows, rows[1:]):
            for k in range(n):
                bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k])).smooth = True
        for k in range(n):
            bm.faces.new((rows[-1][k], rows[-1][(k + 1) % n], top)).smooth = True
        f35._mesh("gglass_" + name, bm, mats.gauge_glass).matrix_world = m


def rim(name, m, rad, mats, d=0.0025):
    """A round instrument's black bezel ring."""
    if name != "tews_rim":  # (a display's, not a dial's)
        GLASSES.append((name, m, rad, d))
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


def attitude(name, m, r_, mats):
    """An attitude indicator's markings, over the Ra'am's ball of radius 1.4 `r_`: the pitch lines each 10 deg on the ball,
    the bank scale round the window's lower half, the fixed pointer, the slip tube under it and the red OFF flag, which
    comes in without the jet's power."""
    main = name == "ADI"
    ball, (R, c) = r.ANIMS["ADI_ball"][0] if main else r.ANIMS["SBY_ADI_ball"][0], (r_ * 1.4, m @ Vector((0, 0, -r_ * 1.19)))
    base = Matrix.Translation(c) @ m.to_3x3().to_4x4()
    for p in range(-60, 61, 10 if main else 20):
        if p:
            t = math.radians(p)
            w = r_ * (0.42 if p % 30 == 0 else 0.26)
            at = base @ Matrix.Rotation(-t, 4, "X")
            f35.placed(at, lambda: ball.append(kit.box(f"{name}m_line{p}", (0, 0, math.sqrt(R * R - (w / 2) ** 2)), (w, r_ * 0.022, 0.0009),
                                                       mats.dial if p > 0 else mats.needle, bevel=0)))
    win = r_ * 0.73
    for a in (0, 10, 20, 30, 60, 90):
        for q in {a, -a}:
            t, long = math.radians(180 - q), r_ * (0.10 if a % 30 == 0 else 0.065)
            f35.placed(m, lambda: kit.box(f"{name}_bank{q}", (math.sin(t) * (win + long / 2 - r_ * 0.03), math.cos(t) * (win + long / 2 - r_ * 0.03), 0.0014),
                                          (r_ * 0.024, long, 0.0004), mats.needle, rot=(0, 0, q), bevel=0))
    tri = [(0, 0.70), (0.055, 0.80), (-0.055, 0.80)]
    f35.prism(f"{name}_pointer", [(x * r_, -y * r_) for x, y in tri], m, 0.0016, 0.0020, mats.needle)
    if main:  # the slip indicator: a black ball in its white tube
        f35.placed(m, lambda: (kit.box("adi_slip", (0, -r_ * 0.93, 0.0012), (r_ * 0.62, r_ * 0.095, 0.0016), mats.needle, bevel=0.0005),
                               kit.cyl("adi_slip_ball", (0, -r_ * 0.93, 0.0022), r_ * 0.046, 0.0012, mats.dial, rot=(0, 0, 0), verts=16),
                               [kit.box(f"adi_slip_mark{e}", (e * r_ * 0.065, -r_ * 0.93, 0.0022), (r_ * 0.018, r_ * 0.095, 0.0006), mats.dial, bevel=0)
                                for e in (-1, 1)]))
    flag(name, m, (-r_ * 0.60, r_ * 0.52), (r_ * 0.40, r_ * 0.15), 38, mats)


def flag(name, m, at, size, turn, mats):
    """A red flag on the face at `at` (m), behind it while the jet has power."""
    p = []
    f35.placed(m, lambda: p.append(kit.box(name + "_flag", (*at, 0.0024), (*size, 0.0004), mats.flag, rot=(0, 0, turn), bevel=0)))
    r.anim(name + "_FLAG", p, m @ Vector((*at, 0.0024)), [{"prop": "f15c/hsi/flag", "type": "translate", "axis": r.face_axis(m, (0, 0, 1)),
                                                            "table": [[0, -0.006 / r.PRESENT_SCALE], [1, 0]]}])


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
        attitude(name, m, rad * k, mats)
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
    f35.placed(m, lambda: kit.cyl("hsi_centre", (0, 0, 0.0007), rad * 0.60, 0.0004, mats.dial, rot=(0, 0, 0), verts=40))
    hsi_hands(m, rad, mats)
    rim("rim_HSI", m, rad, mats)
    f35.placed(m, lambda: (kit.box("hsi_lubber", (0, rad * 0.94, 0.0012), (0.0014, rad * 0.14, 0.0004), mats.needle, bevel=0),
                           kit.box("hsi_jet", (0, 0, 0.0012), (0.0014, 0.012, 0.0004), mats.needle, bevel=0),
                           kit.box("hsi_jet_wing", (0, 0.001, 0.0012), (0.011, 0.0014, 0.0004), mats.needle, bevel=0)))
    flag("HSI", m, (-rad * 0.30, rad * 0.32), (rad * 0.34, rad * 0.13), 0, mats)
    # Its range window (shuttered red and white: no TACAN range on this HSI, inferred) and course window's frames.
    for k, wx in enumerate((-0.98, 0.98)):
        f35.placed(pg(x, y, CASE_D), lambda: (
            kit.box(f"hsi_win{k}", (wx * rad, rad * 0.98, 0.0004), (rad * 0.42, rad * 0.16, 0.0012), mats.dial, bevel=0.0003),
            [kit.box(f"hsi_shut{j}", (wx * rad + (j - 1) * rad * 0.13, rad * 0.98, 0.0011), (rad * 0.10, rad * 0.09, 0.0004), mats.flag if j % 2 == 0 else mats.needle,
                     rot=(0, 0, -20), bevel=0) for j in range(3)] if k == 0 else None))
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
    r.SCREENS["MPCD"] = r.screen("MPCD", pg((gx0 + gx1) / 2, (gy0 + gy1) / 2, 0.0098), (gx1 - gx0) * S, (gy1 - gy0) * S,
                                 mats.screen)
    # Small dark keys in recesses, a guard rib between each two, a white tick from each to the glass; at the corners the
    # picture's rockers with their two white marks (the 2005 photos; what each corner's does: open).
    f35.placed(pg((gx0 + gx1) / 2, (gy0 + gy1) / 2, 0.0121), lambda: [
        kit.box(f"mfd_lip{k}", at, size, mats.knob, bevel=0) for k, (at, size) in enumerate((
            ((0, (gy1 - gy0) * S / 2, 0), ((gx1 - gx0) * S, 0.0012, 0.0008)), ((0, -(gy1 - gy0) * S / 2, 0), ((gx1 - gx0) * S, 0.0012, 0.0008)),
            (((gx1 - gx0) * S / 2, 0, 0), (0.0012, (gy1 - gy0) * S, 0.0008)), ((-(gx1 - gx0) * S / 2, 0, 0), (0.0012, (gy1 - gy0) * S, 0.0008))))])

    def soft(name, x, y, along, tick):
        m = pg(x, y, 0.012)
        w, h = (0.0100, 0.0078) if along else (0.0078, 0.0100)
        f35.placed(m, lambda: (kit.box(f"{name}_well", (0, 0, 0.0002), (w + 0.0022, h + 0.0022, 0.0005), mats.dial, bevel=0),
                               kit.box(f"{name}_tick", tick, (0.0007, 0.0030, 0.0004) if along else (0.0030, 0.0007, 0.0004), mats.label, bevel=0)))
        key(name, m, w, h, mats, mat=mats.key_dark)
        MFD_AT["MPCD_" + name[4:]] = m.translation
    for k, x in enumerate(d["top"]):
        for s, y, t in (("T", 902, -0.0062), ("B", d["bottom_y"], 0.0068)):
            soft(f"mfd_{s}{k + 1}", x, y, True, (0, t, 0.0003))
            if k:
                f35.placed(pg(x - 15, y, 0.012), lambda: kit.box(f"mfd_rib{s}{k}", (0, 0, 0.0013), (0.0024, 0.0085, 0.0028), mats.bezel, bevel=0.0005))
    for k, y in enumerate(d["side"]):
        for s, x, t in (("L", 568, 0.0076), ("R", 746, -0.0072)):
            soft(f"mfd_{s}{k + 1}", x, y, False, (t, 0, 0.0003))
            if k:
                f35.placed(pg(x, y - 13, 0.012), lambda: kit.box(f"mfd_rib{s}{k}", (0, 0, 0.0013), (0.0085, 0.0024, 0.0028), mats.bezel, bevel=0.0005))
    for k, (x, y) in enumerate(((568, 906), (746, 906), (568, 1058), (746, 1058))):
        f35.placed(pg(x, y, 0.012), lambda: (kit.box(f"mfd_corner{k}", (0, 0, 0.0012), (0.0088, 0.0135, 0.0024), mats.key_dark, bevel=0.0008),
                                             [kit.box(f"mfd_corner{k}_{j}", (0, 0.0032 * j, 0.0025), (0.0040, 0.0011, 0.0003), mats.label, bevel=0) for j in (-1, 1)]))
    for k, (x, y) in enumerate(d["rockers"]):
        key(f"BAZ_MFD_ROCKER_{k + 1}", pg(x, y, 0.012), 0.0165, 0.0130, mats, prop=f"f15i/console/baz_mfd_rocker_{k + 1}", mat=mats.key_dark)
    jk = pg(597, 1118, 0.012)
    f35.put_rotary("JETT_KNOB", jk, mats, "f15i/armt/jett-knob", ("",) * 4, deg=40.0, r=0.0125, h=0.014, mat=mats.knob)
    f35.placed(jk, lambda: kit.cyl("jett_knob_red", (0, 0, 0.0145), 0.0085, 0.002, mats.red_cap, rot=(0, 0, 0), verts=24))
    bpy.context.view_layer.update()
    r.printed(lambda u, v: pg(u, v, 0.0275), 597, 1118, "JETT", 0.0030, mats.bow_print, "jett_knob_print", tol=0.01)
    for t, x, y in (("OFF", 578, 1106), ("COMBAT", 597, 1093.5), ("A/A", 617, 1106), ("A/G", 620, 1118)):
        r.printed(lambda u, v: pg(u, v, 0.012), x, y, t, 3.8 * S, mats.label, "lbl_jett")
    # The radar scope: its sunshade's walls, the glass deep in it, the strip of its knobs.
    v = F["vsd"]
    pts = rounded(v["housing"], 13)
    shade(mats, pts, 0.0, VSD_D)
    m, loop = pg(F["centre"], F["row0"], VSD_D), pts + pts[:2]
    f35.placed(m, lambda: kit.sweep("vsd_wire", mats.hud_mount_l, [(0.0010 * math.cos(a), 0.0010 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)],
                                    [((x - F["centre"]) * S, -(y - F["row0"]) * S, 0) for x, y in loop], ref=(0, 0, 1)))
    gx0, gy0, gx1, gy1 = v["glass"]
    r.SCREENS["MPD_L"] = r.screen("MPD_L", pg((gx0 + gx1) / 2, (gy0 + gy1) / 2, 0.047), (gx1 - gx0) * S, (gy1 - gy0) * S,
                                  mats.screen)
    plate("vsd_back", v["housing"], 0.0, 0.045, mats.dial, bevel=0.0)
    plate("vsd_strip", v["strip"], 0.0, FIRE_D, mats.strip_grey)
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


def rounded(pts, rad, n=5):
    """The closed page outline `pts` with its corners rounded `rad` px (less where a side is short)."""
    out = []
    for a, b, c in zip(pts[-1:] + pts[:-1], pts, pts[1:] + pts[:1]):
        a, b, c = (np.array(q, float) for q in (a, b, c))
        k = [min(rad, np.linalg.norm(q - b) * 0.45) for q in (a, c)]
        p, q = b + (a - b) / np.linalg.norm(a - b) * k[0], b + (c - b) / np.linalg.norm(c - b) * k[1]
        out += [tuple((1 - t) ** 2 * p + 2 * t * (1 - t) * b + t * t * q) for t in np.linspace(0, 1, n)]
    return out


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


HEEL = [(0.28, -0.956), (0.48, -0.956), (0.690, -0.932), (0.730, -0.928), (0.965, -0.928), (0.975, -0.905), (1.055, -0.848)]  # (y, z) along the floor


def footwells(mats):
    """What closes the panel to the tub and stands in the footwells (the photo down between the consoles, 2005): dark
    side plates, grey heel plates along the floor, the rudder pedals on their hangers and the right side's damper."""
    for s in (-1, 1):
        f35.sheet(f"panel_wing{s}", [(s * 0.385, 0.712, -0.300), (s * 0.385, 0.712, -0.720), (s * 0.600, 0.712, -0.720),
                                      (s * 0.588, 0.712, -0.668), (s * 0.546, 0.712, -0.565), (s * 0.490, 0.712, -0.464)][::-s],
                  mats.housing, 0.003)
        x = s * 0.215  # over the shell's floor and its slope ahead, and their painted brown patches
        for k, (a, b) in enumerate(zip(HEEL, HEEL[1:])):
            f35.sheet(f"heel_plate{s}{k}", [(x - 0.140, *a), (x + 0.140, *a), (x + 0.140, *b), (x - 0.140, *b)], mats.heel, 0.003)
        f35.prism(f"rib_cover{s}", [(0.845, -0.960), (1.040, -0.960), (1.040, -0.834), (0.845, -0.764)], side_view(0.0), s * 0.304 - 0.022,
                  s * 0.304 + 0.022, mats.strip_grey, bevel=0.002)  # over the shell's rib
        for k, (dx, y) in enumerate(((-0.12, 0.74), (0.12, 0.74), (-0.12, 0.95), (0.12, 0.95))):
            f35.pscrew(Matrix.Translation((x + dx, y, -0.9265)), f"heel_s{s}{k}", 0, 0, 0, mats, r=0.004)
        pedal = Matrix.Translation((x, 0.905, -0.800)) @ Matrix.Rotation(math.radians(66), 4, "X")
        f35.placed(pedal, lambda: (kit.box(f"pedal{s}", (0, 0, 0), (0.096, 0.150, 0.010), mats.housing, bevel=0.003),
                                   [kit.box(f"pedal_rib{s}{k}", (0, -0.055 + 0.0275 * k, 0.0062), (0.080, 0.006, 0.004), mats.alu, bevel=0.001) for k in range(5)],
                                   kit.box(f"pedal_heel{s}", (0, -0.079, 0.010), (0.096, 0.008, 0.022), mats.housing, bevel=0.002)))
        for e in (-1, 1):
            kit.sweep(f"pedal_arm{s}{e}", mats.strip_grey, kit.rounded_rect(0.012, 0.018, 0.003), [(x + e * 0.055, 0.915, -0.800), (x + e * 0.055, 0.95, -0.60)], ref=(0, 1, 0))
        kit.cyl(f"pedal_shaft{s}", (x, 0.95, -0.60), 0.012, 0.15, mats.strip_grey, rot=(0, 90, 0), verts=16)
    kit.sweep("damper_body", mats.strip_grey, [(0.021 * math.cos(a), 0.021 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)],
              [(0.232, 0.80, -0.640), (0.236, 0.77, -0.760)], ref=(0, 1, 0))
    kit.sweep("damper_rod", mats.alu, [(0.0065 * math.cos(a), 0.0065 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)],
              [(0.236, 0.77, -0.755), (0.240, 0.735, -0.900)], ref=(0, 1, 0))
    kit.sweep("damper_nut", mats.alu, [(0.011 * math.cos(a), 0.011 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)],
              [(0.2385, 0.747, -0.850), (0.2392, 0.743, -0.868)], ref=(0, 1, 0))


def panel(mats):
    """The main panel's plate, the knee panels, the pedestal and everything on them that is not a dial or a display."""
    plate("main_panel", F["face"], -0.004, 0.0, mats.panel, bevel=0)
    for g, k in (("WL", "knee_l"), ("WR", "knee_r")):
        plate("panel_" + g, F[k], -0.004, 0.0, mats.panel, g, bevel=0)
    # The four engine instruments' and the hydraulic gauges' plate lines: the panel's screws.
    for k, (x, y) in enumerate(((765, 873), (862, 873), (1112, 873), (1330, 873), (1430, 873), (765, 1145), (1112, 1145),
                                (1322, 1145), (1218, 1145), (1430, 1145), (875, 1160), (1108, 1160), (875, 1440), (1108, 1440))):
        f35.pscrew(pg(x, y), f"mp_screw{k}", 0, 0, 0.0, mats, r=0.0026)
    # The grey strip left of the ADI, under the words printed on it.
    plate("steer_strip", rect(872, 902, 918, 1128), -0.002, 0.0010, mats.strip_grey, bevel=0.0005)
    bpy.context.view_layer.update()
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
        if node == "lamp_amad_fire":
            f35.pbox(m, node + "_rim", 0, 0, w * S + 0.004, w * S + 0.004, 0.0, 0.004, mats.bezel, bevel=0.001)
            r.lamp(node, m, w * S, w * S, mats, key_, "fire_dark")
        else:  # round, in a pale ring with its lug
            f35.placed(m, lambda: (kit.cyl(node + "_ring", (0, 0, 0.0022), w * S / 2 + 0.0030, 0.0044, mats.hud_mount_l, rot=(0, 0, 0), verts=32),
                                   kit.cyl(node + "_lens", (0, 0, 0.003), w * S / 2, 0.006, mats.lens["fire_dark"], rot=(0, 0, 0), verts=32)))
            r.LAMPS[node] = (bpy.data.objects[node + "_lens"], key_, "fire_dark")
        r.lens_print(node, words, 4.0 * S, mats, m)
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
    f35.put_rotary("BAZ_STEER_MODE", pg(895, 1012), mats, "f15i/console/baz_steer_mode", ("",) * 4, deg=40.0, r=0.0085, h=0.012, mat=mats.knob_grey)
    for t, x, y in (("NAV", 875, 996), ("TCN", 895, 987), ("ILS", 915, 996)):
        r.printed(lambda u, v: pg(u, v), x, y, t, 3.6 * S, mats.label, "lbl_steer")
    stripes("brake_stripes", 893, 1060, 34, 18, 0.0018, mats)
    brake = []
    f35.placed(pg(893, 1102), lambda: brake.extend((
        kit.box("emer_brake_stem", (0, 0, 0.008), (0.006, 0.010, 0.016), mats.alu, bevel=0.001).name,
        kit.box("emer_brake_grip", (0, 0, 0.020), (0.014, 0.046, 0.012), mats.yellow, bevel=0.0045).name)))
    f35.put_push("EMER_BRAKE", pg(893, 1102), mats, "f15i/emer-brake", pull=True, travel=f35.PULL_M, parts=brake)
    r.on_button("EMER_BRAKE", lambda u, v: pg(u, v, 0.02), 893, 1102, "PULL", 0.0042, mats.bow_black, 0.0095)
    # Right of the ADI: the A/G, ADI and VI buttons, the beacon light, the pedal adjust knob.
    plate("mode_strip", rect(1062, 884, 1101, 1026), -0.001, 0.003, mats.strip_grey)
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
    stripes("vent_stripes", 1586, 1149, 30, 54, 0.0008, mats, "WR")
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

# The hood's aft edge (x, y, z m), three sheets of black rubber (the 2005 photos show their steps, the photo of 692 in
# January 2024 the edge's line, cast through its camera: modern-iaf/docs/research/f15baz.md §3.3): the middle one over
# the up-front display, the left one down to the fire warning panel, the right one over the warning scope.
LIPS = {
    "c": [(-0.205, 0.500, -0.159), (-0.135, 0.488, -0.138), (-0.086, 0.485, -0.122), (-0.023, 0.485, -0.105), (0.064, 0.485, -0.101),
          (0.112, 0.485, -0.105), (0.126, 0.500, -0.108)],
    "l": [(-0.392, 0.565, -0.320), (-0.389, 0.540, -0.285), (-0.366, 0.525, -0.262), (-0.325, 0.515, -0.226), (-0.270, 0.510, -0.196),
          (-0.180, 0.510, -0.162)],
    "r": [(0.112, 0.560, -0.122), (0.181, 0.562, -0.155), (0.258, 0.566, -0.198), (0.334, 0.572, -0.246), (0.392, 0.580, -0.298)]}


def side_view(x):
    """The upright plane at `x` seen from the right: its x ahead, its y up."""
    return Matrix.Translation((x, 0, 0)) @ Matrix(((0, 0, 1), (1, 0, 0), (0, 1, 0))).to_4x4()


def hood(mats):
    """The glareshield: thin sheets with a sharp edge reaching aft over the panel, their undersides back to the panel's
    top (the TO's outline), their tops forward to the windscreen."""
    outline = [((x - F["centre"]) * S, F["z0"] - (y - F["row0"]) * S) for x, y in F["hood"]]
    xs = [p[0] for p in outline[1:-1]]
    face_z = lambda x: float(np.interp(x, xs, [p[1] for p in outline[1:-1]]))
    for name, lip in LIPS.items():
        pts = f35.spline(lip, 8 * len(lip) - 7) if name != "c" else [tuple(np.array(a) + (np.array(b) - a) * k / 4)
                                                                for a, b in zip(lip, lip[1:]) for k in range(4)] + [lip[-1]]
        rows = [[] for _ in range(6)]
        for i, (x, y, z) in enumerate(pts):
            thick = 0.0022 * min(1.0, i / 4, (len(pts) - 1 - i) / 4)  # the pale edge thins out at the sheet's ends
            low = max(0.0, (z + 0.30) / 0.17)
            rows[0].append((x, F["y0"] + 0.002, min(face_z(x), z - 0.006)))
            rows[1].append((x, y + 0.012, z - 0.0052))
            rows[2].append((x, y, z - thick))
            rows[3].append((x, y + 0.0004, z))
            rows[4].append((x * 1.02, y + 0.19, z - 0.004 - 0.010 * low))
            rows[5].append((x * 0.93, y + 0.50, z - 0.012 - 0.070 * low))
        n = len(pts)
        for part, r0, r1 in (("under", 0, 2), ("edge", 2, 3), ("top", 3, 5)):
            bm = bmesh.new()
            vs = [bm.verts.new(v) for row in rows[r0:r1 + 1] for v in row]
            for j in range(r1 - r0):
                for i in range(n - 1):
                    bm.faces.new((vs[j * n + i], vs[(j + 1) * n + i], vs[(j + 1) * n + i + 1], vs[j * n + i + 1]))
            if part == "under":  # the sheet's two ends closed
                for i in (0, n - 1):
                    bm.faces.new([bm.verts.new(v) for v in (rows[0][i], rows[1][i], rows[2][i], rows[3][i], rows[4][i])])
            f35._mesh(f"hood_{name}_{part}", bm, mats.hood_edge if part == "edge" else mats.hood)
        # What stands behind the gap between the panel's edge and the hood, up to the eye's line of the lip.
        y0 = F["y0"] + 0.006
        up = [(x * y0 / y, y0, (z - 0.004) * y0 / y) for x, y, z in pts]
        bm = bmesh.new()
        vs = [bm.verts.new(v) for v in up + [(x, y, z - 0.12) for x, y, z in up]]
        for i in range(n - 1):
            bm.faces.new((vs[i], vs[n + i], vs[n + i + 1], vs[i + 1]))
        f35._mesh(f"hood_{name}_back", bm, mats.hood)
    # The stack's cheeks: a dark plate each side of the up-front display back to the panel.
    for s_ in (-1, 1):
        x = s_ * (F["ufcd"]["w"] / 2000 + 0.0015)
        f35.sheet(f"stack_cheek{s_}", [(x, 0.698, -0.13), (x, 0.698, -0.345), (x, 0.585, -0.322), (x, 0.540, -0.13)][::s_], mats.plate,
                  0.002)
    f35.sheet("stack_floor", [(-0.103, 0.585, -0.323), (0.103, 0.585, -0.323), (0.103, 0.699, -0.345), (-0.103, 0.699, -0.345)], mats.plate, 0.002)


def hud(mats):
    """The head-up display as the 2005 photo and the one of January 2024 show it: a flat tray on the hood, two flat braced
    side plates leaning aft, the main glass with its cut corners along their forward legs, the lower glass flat across
    their knees, the camera's box at the right plate's foot, a ribbed hose out of the tray's left end."""
    tray = kit.rounded_rect(0.064, 0.026, 0.002)
    kit.sweep("hud_tray", mats.housing, tray, [(-0.104, 0.566, -0.099), (0.092, 0.566, -0.099)], ref=(0, 0, 1))
    kit.box("hud_tray_well", (-0.004, 0.570, -0.0858), (0.150, 0.040, 0.001), mats.dial, bevel=0)
    kit.box("hud_tray_end", (-0.098, 0.560, -0.083), (0.030, 0.044, 0.010), mats.hatg, bevel=0.002)
    for k, x in enumerate((-0.075, 0.0, 0.066)):
        f35.pscrew(Matrix.Translation((x, 0.534, -0.099)) @ Matrix.Rotation(math.pi / 2, 4, "X"), f"hud_tray_s{k}", 0, 0, 0.0002, mats, r=0.0028)
    legs = {"fwd": [(0.621, 0.037), (0.588, 0.031), (0.600, 0.006), (0.704, -0.084), (0.710, -0.099), (0.736, -0.096), (0.680, -0.030), (0.664, -0.018)],
            "aft": [(0.588, 0.031), (0.610, 0.020), (0.628, -0.002), (0.648, -0.058), (0.614, -0.090), (0.597, -0.090), (0.621, -0.052)],
            "brace": [(0.648, -0.066), (0.632, -0.062), (0.640, -0.050), (0.656, -0.056), (0.712, -0.092), (0.694, -0.099)],
            "base": [(0.590, -0.086), (0.590, -0.100), (0.742, -0.106), (0.738, -0.094)]}
    for s in (-1, 1):
        m = side_view(s * 0.078)
        for k, (leg, pts) in enumerate(legs.items()):
            f35.prism(f"hud_plate{s}_{leg}", pts, m, -0.0026 + 0.0003 * k, 0.0026 - 0.0003 * k, mats.housing, bevel=0.0008)
        f35.placed(m @ Matrix.Translation((0.716, -0.090, 0)), lambda: kit.cyl(f"hud_foot{s}", (0, 0, 0), 0.017, 0.012, mats.housing, rot=(0, 0, 0), verts=24))
        for k, (y, z) in enumerate(((0.600, 0.028), (0.625, -0.050), (0.604, -0.083), (0.668, -0.078), (0.716, -0.090))):
            f35.placed(m @ Matrix.Translation((y, z, 0)), lambda: kit.cyl(f"hud_bolt{s}_{k}", (0, 0, 0), 0.0032, 0.0145 if k == 4 else 0.0085, mats.alu,
                                                                          rot=(0, 0, 0), verts=8))
        kit.box(f"hud_low_clip{s}", (s * 0.0765, 0.616, -0.0445), (0.006, 0.012, 0.008), mats.hatg, bevel=0.001)
    back = lambda z: 0.602 - (z - 0.032) * 0.98  # the main glass leans 45 deg aft, along the plates' forward legs
    main_ = [(x, back(z), z) for x, z in ((-0.074, -0.082), (0.074, -0.082), (0.0755, 0.032), (0.024, 0.056), (-0.024, 0.056), (-0.0755, 0.032))]
    low = [(-0.079, 0.619, -0.046), (0.079, 0.619, -0.046), (0.072, 0.575, -0.018), (-0.072, 0.575, -0.018)]
    me = bpy.data.meshes.new("HUD_glass")  # both panes: the game draws this node's glass clear (cockpit3d.gd _glass)
    me.from_pydata(main_ + low, [], [tuple(range(6)), tuple(range(6, 10))])
    me.materials.append(mats.hud_glass)
    kit.scene().collection.objects.link(bpy.data.objects.new("HUD_glass", me))
    for name, loop in (("main", main_[2:]), ("low", low + low[:1])):  # the panes' ground edges catch the light
        for k, (a, b) in enumerate(zip(loop, loop[1:])):
            kit.sweep(f"hud_edge_{name}{k}", mats.glass_edge, [(0.0008, 0.0008), (-0.0008, 0.0008), (-0.0008, -0.0008), (0.0008, -0.0008)], [a, b], smooth=False,
                      ref=(0, 1, 0.3))
    f35.placed(Matrix.Translation((0.052, 0.596, -0.071)), lambda: (
        kit.box("hud_camera", (0, 0, 0), (0.034, 0.088, 0.028), mats.housing, bevel=0.002),
        kit.box("hud_camera_plug", (0, -0.045, -0.001), (0.026, 0.004, 0.022), mats.dial, bevel=0.001),
        [kit.cyl(f"hud_camera_pin{k}", (-0.009 + 0.0045 * k, -0.0475, -0.008), 0.0012, 0.002, mats.hud_mount, verts=8) for k in range(5)],
        kit.cyl("hud_camera_lens", (-0.004, 0.050, 0.003), 0.011, 0.030, mats.dial, verts=20)))
    path = f35.spline([(-0.106, 0.556, -0.101), (-0.135, 0.556, -0.118), (-0.165, 0.566, -0.136), (-0.190, 0.600, -0.150), (-0.200, 0.660, -0.168)], 45)
    for k, (a, b) in enumerate(zip(path, path[1:])):  # ribs; its first part taped pale
        rad = 0.0125 if k % 2 else 0.0108
        kit.sweep(f"hud_hose{k}", mats.tape if 3 < k < 15 else mats.rubber, [(rad * math.cos(t), rad * math.sin(t))
                  for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)], [a, b], ref=(0, 0, 1))


FLANGE = (0.060, 0.044)  # the windscreen frame's inner flange, inside the arch's lip at its top and at its sides (m)


def windscreen(mats):
    """The windscreen frame's black flange inside the arch with its bolts, and the two LOCK / SHOOT lights on the arch
    where the 2005 photo shows them (the TO's bow items 1; the flange cast through both photos' cameras)."""
    at = r.arch.at
    lip = lambda a: -(FLANGE[1] + (FLANGE[0] - FLANGE[1]) * max(0.0, 1 - abs(a) / 60.0))
    angles, rows = np.linspace(-104, 104, 71), []
    for a in angles:
        w = lip(a)
        rows.append([at(a, 0.004, -0.030), at(a, -0.002, -0.036), at(a, w + 0.002, -0.046), at(a, w, -0.049), at(a, w, -0.056)])
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rows]
    for p, q in zip(vs, vs[1:]):
        for k in range(4):
            f = bm.faces.new((p[k], q[k], q[k + 1], p[k + 1]))
            f.smooth = True
    f35._mesh("arch_flange", bm, mats.frame)
    for k, a in enumerate(np.linspace(-98, 98, 45)):
        w = lip(a) * 0.62
        o = at(a, w, -0.0415)
        x = (at(a + 1, w, -0.0415) - o).normalized()
        n = x.cross(at(a, w + 0.01, -0.040) - at(a, w, -0.0423)).normalized()
        n = n if n.y < 0 else -n
        m = Matrix.Translation(o) @ Matrix((x, n.cross(x), n)).transposed().to_4x4()
        f35.placed(m, lambda: kit.cyl(f"arch_bolt{k}", (0, 0, 0.0016), 0.0042, 0.0042, mats.alu, rot=(0, 0, 0), verts=8))
    for s, a in (("l", -74), ("r", 74)):
        m = r.arch.frame(a, -0.006, 0.004)
        f35.placed(m, lambda: (kit.box(f"arch_light_{s}", (0, 0, 0.004), (0.034, 0.024, 0.024), mats.bow_black, bevel=0.002),
                               kit.box(f"arch_light_{s}_foot", (0, 0.018, 0), (0.020, 0.018, 0.006), mats.bow_black, bevel=0.001),
                               kit.box(f"lamp_lock_shoot_{s}_lens", (0, 0, 0.0165), (0.026, 0.017, 0.002), mats.lens["caution_dark"], bevel=0.0006)))
        r.LAMPS["lamp_lock_shoot_" + s] = (bpy.data.objects[f"lamp_lock_shoot_{s}_lens"], "lock_shoot", "caution_dark")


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
    dark, mats.knob = mats.knob, mats.knob_grey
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
    mats.knob = dark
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


# The sill's ledge in the shell, its rail lowered (iaf-tools baz_rail.rs): (y, its inner edge's x, z).
SILL = [(-0.60, 0.424, -0.390), (-0.40, 0.436, -0.414), (-0.20, 0.444, -0.432), (0.02, 0.454, -0.449), (0.20, 0.461, -0.463), (0.30, 0.465, -0.467),
        (0.40, 0.468, -0.470), (0.52, 0.470, -0.472)]


def wall_lining(mats):
    """The walls between the sills and the consoles, bare in the shell: a riveted lining with its stringers and frames
    and a clamped bundle of cables (the photos of 2005 show riveted sheet, cables and their clamps there; their run is
    inferred)."""
    ledge = lambda y, k: float(np.interp(y, [q[0] for q in SILL], [q[k] for q in SILL]))
    foot = (0.572, -0.662)  # (x, z) at the console, 1 cm inside the shell; the top under the ledge

    def to(y, t, off=0.0):
        x, z = ledge(y, 1) + 0.034, ledge(y, 2) - 0.012
        return x + (foot[0] - x) * t - off * 0.93, z + (foot[1] - z) * t - off * 0.36
    circle = lambda q, n: [(q * math.cos(a), q * math.sin(a)) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
    y0, y1 = -0.34, 0.52
    for s in (-1, 1):
        at = lambda y, t, off=0.0: (s * to(y, t, off)[0], y, to(y, t, off)[1])
        f35.sheet(f"lining{s}", [at(y0, 0), at(y1, 0), at(y1, 1), at(y0, 1)][::s], mats.housing, 0.002)
        x, z = foot  # and the ledge from its foot in under the console's edge
        f35.sheet(f"lining_ledge{s}", [(s * x, y0, z), (s * x, y1, z), (s * 0.47, y1, z), (s * 0.47, y0, z)][::s], mats.housing, 0.002)
        # The rail's inner edge: a moulding along it, its paint worn to the metal (2005).
        rail = [q[0] for q in SILL if q[0] < 0.42]
        kit.sweep(f"sill_edge{s}", mats.housing, kit.rounded_rect(0.012, 0.022, 0.003), [(s * (ledge(y, 1) - 0.003), y, ledge(y, 2) - 0.009) for y in rail], ref=(0, 0, 1))
        for k, (a, b) in enumerate(zip(rail, rail[1:])):  # and the ledge's top, over the canopy frame's flange
            f35.sheet(f"sill_cap{s}{k}", [(s * (ledge(y, 1) + d), y, ledge(y, 2) + h) for y, d, h in
                                          ((a, 0.0, 0.0035), (b, 0.0, 0.0035), (b, 0.048, 0.0150), (a, 0.048, 0.0150))][::-s], mats.housing, 0.001)
        for k, t in enumerate((0.05, 0.62)):
            kit.sweep(f"lining_stringer{s}{k}", mats.housing, kit.rounded_rect(0.006, 0.012, 0.0015), [at(y0, t, 0.003), at(y1, t, 0.003)], ref=(0, 0, 1))
        for k, y in enumerate((-0.277, -0.082, 0.100, 0.262, 0.449)):  # over the shell's own frames, their inner edges
            x, z = ledge(y, 1) + 0.008, ledge(y, 2)
            path = [(s * x, y, z - 0.004), (s * x, y, z - 0.028)]
            path += [(s * q, y, h) for q, h in (((0.5305, -0.569), (0.566, -0.662)) if s > 0 else  # the left ones stand further in
                                                ((0.486, -0.530), (0.5085, -0.569), (0.544, -0.662)))]
            kit.sweep(f"lining_frame{s}{k}", mats.plate, kit.rounded_rect(0.006, 0.050, 0.0015), path, ref=(0, 1, 0))
            for j, (q, w) in enumerate(((0.4, -3), (0.2, -2), (0.7, -2))):
                x, z = (path[w][i] + (path[w + 1][i] - path[w][i]) * q for i in (0, 2))
                for e in (-1, 1):
                    kit.cyl(f"lining_rivet{s}{k}{j}{e}", (x - s * 0.0034, y + e * 0.017, z + 0.0022), 0.0020, 0.0016, mats.strip_grey, rot=(0, s * -58, 0), verts=8)
        for k, (t, q, mat) in enumerate(((0.26, 0.0048, mats.rubber), (0.335, 0.0036, mats.strip_grey), (0.395, 0.0042, mats.rubber))):
            path = f35.spline([at(y, t + 0.012 * math.sin(9 * i + k), 0.012 + q) for i, y in enumerate(np.linspace(y0, y1, 9))], 33)
            kit.sweep(f"lining_cable{s}{k}", mat, circle(q, 8), path, ref=(0, 0, 1))
        for k, y in enumerate((-0.26, -0.06, 0.14, 0.34)):
            kit.sweep(f"lining_clamp{s}{k}", mats.alu, kit.rounded_rect(0.0016, 0.012, 0.0005), [at(y, 0.20, 0.004), at(y, 0.22, 0.023), at(y, 0.43, 0.022), at(y, 0.46, 0.004)],
                      ref=(0, 1, 0))


def sill_plates(mats):
    """The plates on the inner faces between the hood's ends and the bow's feet, under the windscreen's sill (the photos
    of 2005): at the right the three white checklist cards in a row along the sill, at the left printed lines between
    large fasteners. Each leans out to its top and meets the sill's moulding below."""
    for s in (-1, 1):
        x = Vector((s * 0.10, -0.98, -0.05)).normalized()  # aft along the sill
        up = Vector((s * 0.36, 0.0, 0.93))
        up = (up - x * up.dot(x)).normalized()
        nrm = x.cross(up)
        if nrm.x * s > 0:  # faces inboard
            nrm = -nrm
        u = up.cross(nrm)  # the row's direction as the pilot reads it
        m = Matrix((u, up, nrm)).transposed().to_4x4()
        m.translation = Vector((s * 0.464, 0.490, -0.440))
        name = "cards" if s > 0 else "sill_note"
        f35.pbox(m, name + "_frame", -s * 0.013, 0, 0.180, 0.074, -0.006, 0.0, mats.plate, bevel=0.0015)
        f35.pbox(m, name + "_lip", -s * 0.013, 0.038, 0.180, 0.005, -0.007, 0.003, mats.housing, bevel=0.001)
        f35.pbox(m, name + "_foot", -s * 0.013, -0.042, 0.186, 0.014, -0.020, 0.004, mats.housing, bevel=0.002)
        for k, a in enumerate((-0.074, -0.025, 0.025, 0.074)):
            for j, b in enumerate((0.031, -0.031)):
                f35.pscrew(m, f"{name}_s{k}{j}", a, b, 0.0, mats, r=0.0026)
        if s > 0:
            for k, a in enumerate((-0.043, 0.0, 0.043)):
                f35.pbox(m, f"card{k}", a, 0, 0.037, 0.056, 0.0, 0.0008, mats.card, bevel=0)
                for j in range(9):
                    f35.pbox(m, f"card{k}_l{j}", a + 0.0015 * (j % 3), 0.022 - 0.0055 * j, 0.029 - 0.003 * (j % 3), 0.0008, 0.0008, 0.0011, mats.hatg, bevel=0)
        else:
            for j in range(7):
                f35.pbox(m, f"sill_note_l{j}", -0.012 + 0.002 * (j % 3), 0.022 - 0.0070 * j, 0.050 - 0.006 * (j % 3), 0.0004, 0.0, 0.0003, mats.card, bevel=0)


def oxygen_hose(mats):
    """The ribbed green oxygen hose and its black cable, stowed as in the photos of 2005: up from the OXY COMM fittings,
    over to the right rail, their couplings on it."""
    a, b = (r.cpage("right", px, 1020).translation for px in (368, 318))
    path = f35.spline([a + Vector((0, 0, 0.004)), a + Vector((0.005, -0.010, 0.09)), (0.398, a.y - 0.050, -0.475), (0.424, a.y - 0.110, -0.415),
                       (0.424, a.y - 0.170, -0.412)], 150)
    pts = [Vector(p) for p in path]
    kit.sweep("hose_core", mats.hose_green, [(0.0125 * math.cos(t), 0.0125 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)], pts, ref=(0, 1, 0.2))
    for k in range(4, 132, 2):
        kit.sweep(f"hose_rib{k}", mats.hose_green, [(0.0148 * math.cos(t), 0.0148 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)],
                  [pts[k], pts[k + 1]], ref=(0, 1, 0.2))
    ring = lambda q: [(q * math.cos(t), q * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
    kit.sweep("hose_cuff", mats.hose_green, ring(0.0162), pts[132:], ref=(0, 1, 0.2))
    kit.sweep("hose_base", mats.bezel, ring(0.0175), [a, a + Vector((0, 0, 0.022))], ref=(0, 1, 0))
    end = pts[-1]
    cable = f35.spline([end, end + Vector((0.0, -0.045, -0.004)), (0.425, a.y - 0.235, -0.470), (0.375, a.y - 0.170, -0.560), b + Vector((0.004, -0.030, 0.05)), b], 60)
    kit.sweep("hose_cable_foot", mats.bezel, ring(0.0115), [b, cable[-5]], ref=(0, 1, 0))
    kit.sweep("hose_cable", mats.rubber, ring(0.0062), cable, ref=(0, 1, 0.2))
    kit.sweep("hose_coupling", mats.key_grey, ring(0.0115), [cable[2], cable[8]], ref=(0, 1, 0.2))


def walls(mats):
    """The items on the side walls under the sills: the canopy jettison handle, the countermeasures unit, the
    checklist cards, the oxygen hose, the canopy handle."""
    wall_lining(mats)
    sill_plates(mats)
    oxygen_hose(mats)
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
    f35.pbox(cm, "cm_unit", 0, 0, 0.066, 0.110, -0.110, 0.0, mats.plate, bevel=0.002)  # back to the panel's edge
    f35.pbox(cm, "cm_flange", 0, 0, 0.074, 0.118, -0.012, -0.006, mats.housing, bevel=0.001)
    for k, y in enumerate((0.036, 0.016, -0.004)):
        f35.pbox(cm, f"cm_window{k}", 0.006, y, 0.030, 0.012, 0.0, 0.002, mats.screen, bevel=0.0006)
        f35.put_toggle(f"BAZ_CM_SW_{k + 1}", cm @ Matrix.Translation((-0.022, y, 0)), mats, f"f15i/console/baz_cm_sw_{k + 1}", length=0.009)
    f35.put_toggle("BAZ_CM_GUARD", cm @ Matrix.Translation((0.004, -0.034, 0)), mats, "f15i/console/baz_cm_guard", guard=mats.yellow, length=0.009)
    f35.put_push("BAZ_CM_PUSH", cm @ Matrix.Translation((-0.022, -0.036, 0)), mats, "f15i/console/baz_cm_push", w=0.008, round_=True)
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
    ring = lambda w, d, z: [(sx + i * w, sy + j * d, sz + z) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f35.hull("stick_box", ring(0.062, 0.070, -0.030) + ring(0.060, 0.068, 0.000) + ring(0.036, 0.038, 0.060), mats.heel, bevel=0.004)
    kit.box("stick_box_flange", (sx, sy, sz - 0.028), (0.144, 0.160, 0.006), mats.heel, bevel=0.002)
    for k, (i, j) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        f35.pscrew(Matrix.Translation((sx + i * 0.066, sy + j * 0.074, sz - 0.025)), f"stick_box_s{k}", 0, 0, 0, mats, r=0.0032)
    kit.box("stickm_column", (sx, sy, sz + 0.150 + STICK_UP / 2), (0.046, 0.044, 0.180 + STICK_UP), mats.heel, bevel=0.005)
    sz += STICK_UP
    kit.box("stickm_joint", (sx, sy, sz + 0.232), (0.052, 0.050, 0.014), mats.strip_grey, bevel=0.003)
    kit.cyl("stickm_collar", (sx, sy, sz + 0.248), 0.0275, 0.018, mats.alu, rot=(0, 0, 0), verts=32)
    kit.cyl("stickm_collar2", (sx, sy, sz + 0.260), 0.0245, 0.010, mats.dial, rot=(0, 0, 0), verts=32)
    # the smooth waisted neck, a raised pad at its left for the thumb's switch
    sec = [(0.000, 4, 0.024, 0.026, 0.026, 0), (0.025, 4, 0.0215, 0.024, 0.025, 0), (0.065, 8, 0.0185, 0.023, 0.025, 0), (0.105, 12, 0.0190, 0.024, 0.024, 0),
           (0.135, 18, 0.0225, 0.026, 0.022, 0), (0.155, 26, 0.030, 0.026, 0.020, 0)]
    f35.grip("stickm_grip", (sx, sy, sz + 0.262), sec, mats.grip, n=28)
    # The head: a tilted kidney plate 100 mm wide, its left lobe hanging with the red button, leaning back to the pilot;
    # its top face a separate inlay inside a raised rim.
    c = Vector((sx + 0.002, sy + 0.010, sz + 0.425))
    head = Matrix.Translation(c) @ Matrix.Rotation(math.radians(34), 4, "X") @ Matrix.Rotation(math.radians(8), 4, "Z")
    rnd = [(0.050 * math.copysign(abs(math.cos(a)) ** 0.80, math.cos(a)), 0.030 * math.copysign(abs(math.sin(a)) ** 0.85, math.sin(a))
            - 0.008 * math.cos(a) ** 2 - (0.005 if math.cos(a) < -0.5 else 0.0) * (-math.cos(a) - 0.5) * 2) for a in np.linspace(0, 2 * math.pi, 44, endpoint=False)]
    f35.placed(head, lambda: (kit.sweep("stickm_head", mats.grip, [(-x, y) for x, y in rnd], [(0, 0, -0.036), (0, 0, -0.001)], bevel=0.007, ref=(0, 1, 0)),
                              kit.sweep("stickm_head_rim", mats.grip, [(0.0012 * math.cos(t), 0.0012 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 6, endpoint=False)],
                                        [(x * 0.90, y * 0.88, -0.0006) for x, y in rnd + rnd[:2]], ref=(0, 0, 1)),
                              kit.cyl("stickm_castle_pod", (0.029, -0.004, -0.001), 0.0165, 0.005, mats.grip, rot=(0, 0, 0), verts=28),
                              kit.cyl("stickm_trim_pod", (0.004, 0.006, -0.001), 0.0115, 0.004, mats.grip, rot=(0, 0, 0), verts=24),
                              kit.box("stickm_head_seam", (-0.016, -0.003, -0.0006), (0.0010, 0.044, 0.0008), mats.dial, rot=(0, 0, -22), bevel=0)))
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
    """The seat's cushion; its ejection handles: yellow arches with dark webs at the cushion's front corners, as the photos show them,
    over the plainer ones of the shell's seat."""
    cushion(mats)
    for s in (-1, 1):
        arch = [(math.cos(a), math.sin(a)) for a in np.linspace(0, math.pi, 17)]
        kit.sweep(f"ejectm_handle{s}", mats.yellow, kit.rounded_rect(0.026, 0.013, 0.004),
                  [(s * 0.2375, 0.4765 + 0.080 * u, -0.752 + 0.102 * v) for u, v in arch], ref=(1, 0, 0))
        kit.sweep(f"ejectm_web{s}", mats.knob, [(0.076 * u, 0.098 * v) for u, v in arch],
                  [(s * 0.2375 - 0.0095, 0.4765, -0.752), (s * 0.2375 + 0.0095, 0.4765, -0.752)], ref=(0, 1, 0))


def cushion(mats):
    """The seat's green padded cushion with its cut-out for the stick, on the shell's seat pan, its piping and seam, and
    the lap belts lying on it (the photos of 2005)."""
    # The cut-out (half width cw, back edge cy) clears the stick by 1 cm over its whole travel, 9 degrees each way.
    w, y0, y1, cw, cy, z = 0.206, 0.045, 0.492, 0.090, 0.320, -0.752
    corner = lambda x, y, q, a0, a1: [(x + q * math.cos(a), y + q * math.sin(a)) for a in np.linspace(math.radians(a0), math.radians(a1), 7)]
    line = (corner(w - 0.03, y0 + 0.03, 0.03, -90, 0) + corner(w - 0.03, y1 - 0.03, 0.03, 0, 90) + corner(cw + 0.028, y1 - 0.028, 0.028, 90, 180)
            + corner(cw - 0.045, cy + 0.045, 0.045, 0, -90) + corner(-cw + 0.045, cy + 0.045, 0.045, -90, -180) + corner(-cw - 0.028, y1 - 0.028, 0.028, 0, 90)
            + corner(-w + 0.03, y1 - 0.03, 0.03, 90, 180) + corner(-w + 0.03, y0 + 0.03, 0.03, 180, 270))
    bm = bmesh.new()
    low = bm.faces.new([bm.verts.new((x, y, z)) for x, y in line])
    top = bmesh.ops.extrude_face_region(bm, geom=[low])["geom"]
    bmesh.ops.translate(bm, vec=(0, 0, 0.050), verts=[v for v in top if isinstance(v, bmesh.types.BMVert)])
    rim_ = [e for e in bm.edges if all(v.co.z > z + 0.04 for v in e.verts)]
    bmesh.ops.bevel(bm, geom=rim_, offset=0.019, segments=3, profile=0.5, affect='EDGES')
    for axis in (0, 1):
        for c in np.arange(-0.20, 0.50, 0.025):
            at, no = Vector((0, 0, 0)), Vector((0, 0, 0))
            at[axis], no[axis] = c, 1.0
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=no)
    for v in bm.verts:
        x, y, h = v.co
        k = min(max((h - z - 0.028) / 0.022, 0.0), 1.0)  # the top only
        crown = 0.012 * (1 - (x / w) ** 2) * math.sin(math.pi * (y - y0) / (y1 - y0))
        pull = sum(0.0035 * math.exp(-((x - s * cw) * math.cos(a) * s + (y - cy) * math.sin(a)) ** 2 / 0.00012) * math.exp(-math.hypot(x - s * cw, y - cy) / 0.07)
                   for s in (-1, 1) for a in (0.5, 1.0, 1.5))  # the folds out of the cut-out's corners
        v.co.z += k * (crown - pull + 0.0012 * math.sin(61 * x + 23 * y) * math.sin(47 * y - 19 * x))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    f35._mesh("seat_cushion", bm, mats.cushion)
    bead = [(0.0026 * math.cos(t), 0.0026 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 6, endpoint=False)]
    kit.sweep("seat_piping", mats.cushion, bead, [(x, y, z + 0.030) for x, y in line + line[:1]], ref=(0, 0, 1))
    for s in (-1, 1):  # the belts: up beside the pan, over the cushion's edge, their fittings to the front
        belt = f35.spline([(s * 0.212, 0.010, -0.700), (s * 0.196, 0.060, -0.690), (s * 0.168, 0.150, -0.6865), (s * 0.158, 0.250, -0.6855), (s * 0.166, 0.330, -0.6875)], 14)
        kit.sweep(f"seat_belt{s}", mats.webbing, kit.rounded_rect(0.032, 0.0022, 0.0009), belt, ref=(0, 0, 1))
        kit.box(f"seat_buckle{s}", (s * 0.167, 0.338, -0.685), (0.040, 0.030, 0.006), mats.strip_grey, bevel=0.0022)
        kit.box(f"seat_buckle_slot{s}", (s * 0.167, 0.342, -0.6817), (0.026, 0.008, 0.001), mats.dial, bevel=0)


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
            ok, at, _, _, hit, _ = kit.scene().ray_cast(dg, Vector((0, 0, 0)), p.normalized(), distance=p.length - 0.0003)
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


def painted_metal(name, colour, rough, wear, k, blotch=0.6):
    """The Baz's paint for the baked atlas: black-grey paint in patches of more and less wear, fine scratches, the edges
    rubbed to the metal, dust on what faces up; `blotch` how
    far the patches differ. `k` the model's scale to its real size under the baking."""
    m = kit.material(name, colour, roughness=rough)
    nt = m.node_tree
    new, link, bsdf = nt.nodes.new, nt.links.new, nt.nodes["Principled BSDF"]

    def noise(scale, detail=6.0, stretch=None):
        t = new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = scale, detail
        src = geo.outputs["Position"]
        if stretch:
            v = new("ShaderNodeVectorMath")
            v.operation = 'MULTIPLY'
            v.inputs[1].default_value = stretch
            link(src, v.inputs[0])
            src = v.outputs["Vector"]
        link(src, t.inputs["Vector"])
        return t.outputs["Fac"]

    def ramp(x, a, b, lo=0.0, hi=1.0):
        t = new("ShaderNodeMapRange")
        for i, val in zip(("From Min", "From Max", "To Min", "To Max"), (a, b, lo, hi)):
            t.inputs[i].default_value = val
        link(x, t.inputs["Value"])
        return t.outputs["Result"]

    def op(kind, x, y):
        t = new("ShaderNodeMath")
        t.operation = kind
        for i, val in enumerate((x, y)):
            if isinstance(val, (int, float)):
                t.inputs[i].default_value = val
            else:
                link(val, t.inputs[i])
        return t.outputs["Value"]

    def mix(f, a, b):
        t = new("ShaderNodeMix")
        t.data_type = 'RGBA'
        link(f, t.inputs["Factor"])
        for i, val in (("A", a), ("B", b)):
            if isinstance(val, tuple):
                t.inputs[i].default_value = (*val, 1.0)
            else:
                link(val, t.inputs[i])
        return t.outputs["Result"]

    geo, bev = new("ShaderNodeNewGeometry"), new("ShaderNodeBevel")
    bev.samples, bev.inputs["Radius"].default_value = 8, 0.0016 / k
    dot = new("ShaderNodeVectorMath")
    dot.operation = 'DOT_PRODUCT'
    link(bev.outputs["Normal"], dot.inputs[0])
    link(geo.outputs["Normal"], dot.inputs[1])
    edge = op('MULTIPLY', ramp(dot.outputs["Value"], 0.985, 0.86), ramp(noise(70 * k), 0.46, 0.64))
    patch = noise(11 * k, 8.0)
    scratch = op('MULTIPLY', op('MULTIPLY', ramp(noise(1.0, 2.0, (900 * k, 60 * k, 130 * k)), 0.70, 0.78), ramp(patch, 0.50, 0.66)), 0.45)
    chips = ramp(noise(160 * k, 3.0), 0.735, 0.76)
    bare = op('MULTIPLY', op('MAXIMUM', op('MAXIMUM', edge, scratch), op('MULTIPLY', chips, 0.5)), wear)
    paint = mix(ramp(patch, 0.32, 0.68), tuple(c * (1 - 0.35 * blotch) for c in colour), tuple(c * (1 + 0.45 * blotch) for c in colour))
    sep = new("ShaderNodeSeparateXYZ")
    link(geo.outputs["Normal"], sep.inputs["Vector"])
    dust = op('MULTIPLY', op('MULTIPLY', ramp(sep.outputs["Z"], 0.2, 1.0, 0.25, 1.0), ramp(noise(26 * k), 0.45, 0.72)), 0.28 * wear * blotch)
    link(mix(bare, mix(dust, paint, (0.085, 0.080, 0.070)), (0.170, 0.172, 0.178)), bsdf.inputs["Base Color"])
    link(op('SUBTRACT', ramp(patch, 0.3, 0.7, rough + 0.08, rough - 0.08), op('MULTIPLY', bare, 0.22)), bsdf.inputs["Roughness"])
    return m


# The lamps' lenses while dark: the photos of 2005 show them near black and the fire lights a dull dark red. (A tenth of
# the lit colour, the Ra'am's, reads as lit in the day's light.)
DARK_LENS = {"fire": (0.016, 0.0045, 0.004), "fire_dark": (0.026, 0.0085, 0.0085), "caution": (0.014, 0.010, 0.004),
             "green": (0.005, 0.013, 0.006), "ready": (0.005, 0.013, 0.006), "gear": (0.034, 0.008, 0.007)}


def extra_materials(m, flat):
    mk = kit.material
    for key, rgb in DARK_LENS.items():
        next(n for n in m.lens[key].node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = (*rgb, 1.0)
    m.wheel_red = mk("gear_wheel_red", (0.11, 0.025, 0.018), roughness=0.6)
    m.key_grey = mk("key_grey", (0.22, 0.235, 0.26), roughness=0.6)
    m.key_blue = mk("key_blue", (0.095, 0.135, 0.165), roughness=0.5)  # the up-front display's keypad (its picture)
    m.lamp_cap = mk("lamp_cap", (0.018, 0.014, 0.012), roughness=0.5)
    m.card = mk("card_white", (0.42, 0.43, 0.42), roughness=0.8)
    m.pickle = mk("pickle_red", (0.42, 0.012, 0.010), roughness=0.45)
    # The consoles' and the steer mode's knobs light blue-grey plastic, the others a dark satin one a shade over the
    # panel; the fasteners and the switches' levers dull bare metal (the photos of 2005; as a mirror of metal they took
    # the sky's blue).
    m.knob_grey = mk("knob_grey", (0.072, 0.086, 0.102), roughness=0.45)
    m.knob = mk("knob", (0.030, 0.031, 0.034), roughness=0.38)
    m.alu = mk("fastener", (0.072, 0.074, 0.078), roughness=0.34)
    if not flat:
        k = 1.0 if r.PREVIEW else r.PRESENT_SCALE  # the export bakes the model at half size
        # crinkle paint on the panel, smoother on the cases and the bezels, dull rubber on the hood, worn grey on the floor
        for name, colour, rough, wear, blotch in (
                ("panel", (0.0177, 0.0184, 0.0192), 0.58, 0.8, 0.6), ("housing", (0.0197, 0.0205, 0.0214), 0.46, 1.0, 0.6),
                ("plate", (0.0151, 0.0157, 0.0165), 0.50, 0.9, 0.6), ("bezel", (0.0131, 0.0136, 0.0143), 0.38, 1.0, 0.5),
                ("frame", (0.0125, 0.0129, 0.0135), 0.48, 1.0, 0.8), ("hood", (0.0131, 0.0138, 0.0147), 0.93, 0.25, 0.8),
                ("floor", (0.0223, 0.0230, 0.0241), 0.80, 0.9, 0.25), ("grip", (0.0138, 0.0143, 0.0150), 0.36, 0.45, 0.4),
                ("strip_grey", (0.0276, 0.0313, 0.0368), 0.50, 0.8, 0.5), ("heel", (0.062, 0.071, 0.085), 0.62, 1.0, 0.25)):
            setattr(m, name, painted_metal("baz_" + name, colour, rough, wear, k, blotch))
    else:
        m.strip_grey, m.heel = mk("strip_grey", (0.0276, 0.0313, 0.0368), roughness=0.6), mk("heel_grey", (0.062, 0.071, 0.085), roughness=0.7)
    m.key_dark = mk("key_dark", (0.026, 0.028, 0.031), roughness=0.5)  # the lower left display's keys (the 2005 photos)
    m.flag = mk("flag_red", (0.60, 0.075, 0.035), roughness=0.6)
    m.sky = mk("baz_adi_sky", (0.15, 0.17, 0.18), roughness=0.5)  # the attitude ball's pale sky (the 2005 photos)
    m.hood_edge = mk("hood_edge", (0.036, 0.036, 0.037), roughness=0.8)  # the rubber's rubbed edge
    m.glass_edge = mk("glass_edge", (0.045, 0.055, 0.050), roughness=0.3)
    m.cushion = mk("seat_cushion", (0.012, 0.050, 0.036), roughness=0.42)  # coated cloth, a soft shine
    m.webbing = mk("seat_webbing", (0.17, 0.16, 0.13), roughness=0.9)
    m.hose_green = mk("hose_green", (0.019, 0.025, 0.017), roughness=0.85)  # the oxygen hose
    m.tape = mk("hose_tape", (0.075, 0.072, 0.066), roughness=0.9)
    m.gauge_glass = mk("gauge_glass", (0.0, 0.0, 0.0), roughness=0.06, alpha=0.02)
    m.hud_glass = mk("hud_combiner", (0.02, 0.05, 0.03), roughness=0.05)


_init = r.Mats.__init__


def _mats(self, flat=False):
    _init(self, flat)
    extra_materials(self, flat)


r.Mats.__init__ = _mats


def bow(mats):
    r.arch.build(mats, f35.placed, r.anim, f35.gltf,
                 lambda node, o, k, colour: (r.LAMPS.__setitem__(node, (o, k, colour)), r.RIDES.__setitem__(node, "bow_items")))


def build_all(mats):
    atlas = os.environ.get("FG_ATLAS")  # (a preview's: the photo atlas itself; the game takes the shell's)
    for name, k in (("fg_photo", 0.30), ("fg_photo_dim", 0.26)):
        FG.append(kit.material(name, (k, k, k), roughness=0.5, **({"image": bpy.data.images.load(atlas)} if atlas and r.PREVIEW else {})))
    # Each part done waits out of the view layer: an operator's time grows with the objects in it.
    done = bpy.data.collections.new("done")
    root = kit.scene().collection
    root.children.link(done)

    def park():
        layer = bpy.context.view_layer
        layer.update()
        for o in list(root.objects):
            root.objects.unlink(o)
            done.objects.link(o)
        layer.layer_collection.children["done"].exclude = True

    for part in (panel, footwells, instruments, displays, hood, hud, windscreen, bow, console_controls,
                 throttle_quadrant, walls, stick, tub):
        part(mats)
        park()
        print(part.__name__, flush=True)
    bpy.context.view_layer.layer_collection.children["done"].exclude = False
    for o in list(done.objects):
        done.objects.unlink(o)
        root.objects.link(o)
    root.children.unlink(done)
    bpy.context.view_layer.update()
    if hidden := hidden_labels():
        raise SystemExit("hidden legend " + "; hidden legend ".join(hidden))
    glasses(mats)
    for o in kit.scene().objects:  # the legends' letters with fewer triangles, as the Ra'am's
        if o.type == "MESH" and o.name.startswith("lbl_"):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts, edges=bm.edges)
            bm.to_mesh(o.data)
            bm.free()


r.build_all = build_all


_bake_atlas = f35.bake_atlas


def bake_atlas(objs, baked):
    """The atlas baked on few objects (Cycles loads the scene anew for each): the parts that end in the body joined."""
    own = {p for rec in r.REG.values() for p in rec["parts"]} | {p.name for a in r.ANIMS.values() for p in a[0]}
    own |= {o.name for o in [*r.SCREENS.values(), *r.PRINTS.values(), *(lamp[0] for lamp in r.LAMPS.values())]}
    still = [o for o in objs if o.name not in own and o.name not in r.HOTAS and o.name not in r.RIDES
             and not o.name.startswith(("stick", "throttle", "eject", "bow_", "compass_card", "HUD_glass"))]
    for o in still:  # what faces the nose is never seen (the HUD and the hood are, through the windscreen)
        if not o.name.startswith(("hud_", "hood_", "arch")):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.y > 0.6], context='FACES')
            bm.to_mesh(o.data)
            bm.free()
    rest = [o for o in objs if o not in still]
    f35.AO_FLOOR = 0.6  # the fill has its own shade (bake_fill): the paint keeps most of its colour for the sun
    objs = rest + [kit.join(still, "body_baked")]
    _bake_atlas(objs, baked, spread)
    bake_fill(objs)


# The light a face open to the whole canopy takes, of the bake's sky: the fill's 1.0 in the game (bake_fill).
FILL_OPEN = 0.55


def bake_fill(objs):
    """The daylight through the canopy, baked (Cycles): the sky's light, brighter overhead than at the horizon and dim
    from the ground, on every face of `objs` inside the jet's own shell and seat, the edges' normals rounded so they
    catch it. Its product with the paint is the material's emission, the game's day fill (<out>.json `baked_fill`,
    cockpit3d.gd _setup_light): the hood's shade on the panel, the consoles' under the sills, the corners'."""
    sc, m = kit.scene(), bpy.data.materials["cockpit_baked"]
    nt = m.node_tree
    before = set(sc.objects)
    shell = os.path.join(os.path.dirname(r.OUT_DIR.rstrip("/\\")), "f15c")
    bpy.ops.import_scene.gltf(filepath=os.path.join(shell, "cockpit_fg.glb"))
    ex, ey, ez = json.load(open(os.path.join(shell, "aircraft.json")))["eye"]
    k = Matrix.Translation(Vector((r.EYE_G[0], -r.EYE_G[2], r.EYE_G[1]))) @ Matrix.Scale(1.0 / r.PRESENT_SCALE, 4) @ Matrix.Translation(-Vector((ex, -ez, ey)))
    walls_ = [o for o in sc.objects if o not in before]
    for o in walls_:
        if o.parent is None:
            o.matrix_world = k @ o.matrix_world
    glasses = [o for o in sc.objects if o.type == "MESH" and ("glass" in o.name.lower() or o.name in ("HUD_glass",))]
    for o in glasses:
        o.hide_render = True
    world = bpy.data.worlds.new("canopy")
    world.use_nodes = True
    wn = world.node_tree
    at, sep, ramp = (wn.nodes.new("ShaderNode" + t) for t in ("TexCoord", "SeparateXYZ", "ValToRGB"))
    wn.links.new(at.outputs["Generated"], sep.inputs["Vector"])
    half = wn.nodes.new("ShaderNodeMapRange")  # the direction's height -1 to 1 along the ramp
    half.inputs["From Min"].default_value = -1.0
    wn.links.new(sep.outputs["Z"], half.inputs["Value"])
    wn.links.new(half.outputs["Result"], ramp.inputs["Fac"])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.46, (0.22, 0.22, 0.22, 1)
    e[1].position, e[1].color = 1.0, (1.25, 1.25, 1.25, 1)
    mid = e.new(0.54)
    mid.color = (0.75, 0.75, 0.75, 1)
    wn.links.new(ramp.outputs["Color"], wn.nodes["Background"].inputs["Color"])
    world_, sc.world = sc.world, world
    b = nt.nodes["Principled BSDF"]
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples, bev.inputs["Radius"].default_value = 8, 0.0018 / r.PRESENT_SCALE
    nt.links.new(bev.outputs["Normal"], b.inputs["Normal"])
    px = f35.ATLAS_PX
    light = bpy.data.images.new("cockpit_light", px, px, is_data=True, float_buffer=True)
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = light
    nt.nodes.active = n
    kit.deselect()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    sc.cycles.samples, sc.cycles.diffuse_bounces = FILL_SAMPLES, 2
    kit._cycles_gpu(sc)
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'DIRECT', 'INDIRECT'})
    irr = np.array(light.pixels[:], dtype=np.float32).reshape(px, px, 4)[:, :, :1] / FILL_OPEN
    lit = irr[irr > 0]
    print("FILL of open sky, p5 25 50 75 95:", np.percentile(lit, (5, 25, 50, 75, 95)).round(2), flush=True)
    irr = np.maximum(irr, 0.0) ** FILL_SOFT
    colour = next(x.image for x in nt.nodes if x.type == 'TEX_IMAGE' and x.image.name.startswith("cockpit_colour"))
    c = np.array(colour.pixels[:], dtype=np.float32).reshape(px, px, 4)
    lin = np.where(c[..., :3] <= 0.04045, c[..., :3] / 12.92, ((c[..., :3] + 0.055) / 1.055) ** 2.4) * irr
    c[..., :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.minimum(lin, 1.0) ** (1 / 2.4) - 0.055)
    fill = bpy.data.images.new("cockpit_fill", px, px)
    fill.pixels.foreach_set(c.ravel())
    fill.pack()
    nt.links.remove(b.inputs["Normal"].links[0])
    nt.nodes.remove(bev)
    n.image = fill
    nt.links.new(n.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 1.0
    sc.world = world_
    for o in glasses:
        o.hide_render = False
    for o in walls_:
        bpy.data.objects.remove(o)


FILL_SAMPLES = 128
FILL_SOFT = 0.8  # the shade as the eye sees it: at 1.0 half the panel falls under a seventh of the open sky's light


def spread(objs):
    """More of the atlas for what the pilot faces: each island whose faces look aft or up keeps its scale, the others
    get 0.4 of it."""
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        uv = bm.loops.layers.uv.active
        left = set(bm.faces)
        while left:
            island, todo = [], [left.pop()]
            while todo:
                f = todo.pop()
                island.append(f)
                for a in f.loops:
                    for b in a.edge.link_loops:
                        if b.face in left and (a[uv].uv - b.link_loop_next[uv].uv).length_squared < 1e-12:
                            left.remove(b.face)
                            todo.append(b.face)
            seen = sum(f.calc_area() * (f.normal.y < -0.4 or f.normal.z > 0.6) for f in island)
            if seen < 0.5 * sum(f.calc_area() for f in island):
                for f in island:
                    for a in f.loops:
                        a[uv].uv *= 0.4
        bm.to_mesh(o.data)
        bm.free()


f35.bake_atlas = bake_atlas


FLAT = ("fastener", "label", "bow_print", "needle", "mpd_glass", "fg_photo", "fg_photo_dim", "gauge_glass")


# Sheets and prints seen from behind too; every other material draws its front faces only (1 ms on the Iris Xe).
TWO_SIDED = ("cockpit_baked", "hood_edge", "dial", "label", "f15e_yellow")


def one_sided(doc):
    for m in doc["materials"]:
        if m["name"].split(".")[0] not in TWO_SIDED:
            m.pop("doubleSided", None)


def own_node(doc, names, end, of=""):
    """In each mesh whose node's name ends with `of`: the faces of the materials `names` in a node of their own (its
    name + `end`) under it."""
    mine = [i for i, m in enumerate(doc["materials"]) if m["name"].split(".")[0] in names]
    for node in list(doc["nodes"]):
        prims = doc["meshes"][node["mesh"]]["primitives"] if "mesh" in node and node["name"].endswith(of) else []
        own = [p for p in prims if p["material"] in mine]
        if own and len(own) < len(prims):
            doc["meshes"][node["mesh"]]["primitives"] = [p for p in prims if p["material"] not in mine]
            doc["meshes"].append({"name": node["name"] + end, "primitives": own})
            doc["nodes"].append({"name": node["name"] + end, "mesh": len(doc["meshes"]) - 1})
            node.setdefault("children", []).append(len(doc["nodes"]) - 1)


def finish(out):
    """The Baz's own entries of <out>.json."""
    path = os.path.splitext(out)[0] + ".json"
    meta = json.load(open(path))
    meta["blank"] = {"MPD_L": [0.04, 0.09, 0.05], "MPD_R": [0.03, 0.08, 0.05], "MPCD": [0.06, 0.06, 0.07],
                     "UFC_LCD": [0.02, 0.03, 0.04]}
    meta["blank_power"] = {"UFC_LCD": "f15i/power/ufcd"}
    meta["emer_gen_lit"] = ["UFC_LCD"]
    # (at NIGHT_ATLAS the baked frames glowed grey round the plain black panel)
    meta["night_fills"] |= {"cockpit_baked": 1.0, "card_white": 0.35, "seat_webbing": 0.35}
    # The day's light (cockpit3d.gd _setup_canopy_light, _setup_light): most of the plain parts' fill comes through the
    # canopy, the painted ones' is baked with its shade (bake_fill).
    meta["day_fill"], meta["canopy_light"], meta["baked_fill"] = 0.6, [0.65, 0.75], "cockpit_baked"
    meta["day_fills"] |= {"cockpit_baked": 0.65}
    meta["pixel_lit"] = ["cockpit_baked"]  # the large faces; the rest is lit per vertex
    meta["ufc_keys"] = UFC_AT
    meta["glass_edge"] = [0.07, 0.75]  # the bezels' shadow on the displays
    ex, ey, ez = meta["eye"]
    meta["buttons"] = {n: [round(v, 5) for v in (ex + p.x * meta["scale"], ey + p.z * meta["scale"], ez - p.y * meta["scale"])]
                       for n, p in MFD_AT.items()}
    json.dump(meta, open(path, "w"), indent=1)
    if not os.environ.get("NO_BAKE"):
        doc, blob = r.glb_ktx2.read_glb(out)
        own_node(doc, ("cockpit_baked",), "_baked")  # the light through the canopy leaves them out by the node
        one_sided(doc)
        own_node(doc, FLAT, "_flat", "_body")  # too thin to shade anything: no shadow (cockpit3d.gd)
        r.glb_ktx2.write_glb(out, doc, [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in doc["bufferViews"]])


def main():
    r.main()
    if not r.PREVIEW:
        import sys
        finish(sys.argv[sys.argv.index("--glb") + 1])


if __name__ == "__main__":
    main()
