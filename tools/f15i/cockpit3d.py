# The F-15I Ra'am's front cockpit (docs/f15i.md §4.1), ours: modelled in Blender in metres around the pilot's eye
# after the TO 1F-15E-1 foldout's front cockpit (figures FO-2, FO-3 and the right console's page; the F-15I's own panels
# are not public) and the F-15E cockpit photos of modern-iaf/docs/research/f15i.md §3.1, written as the game's real-time
# 3D cockpit (shared/cockpit/cockpit3d.gd) the F-35I's way (tools/f35i/cockpit3d.py, docs/f35i.md §4.5). Its builders
# are the F-35I's: this script imports that one's helpers (put_toggle, put_push, insert, grip, bake_atlas ...).
#
#   blender -b --python tools/f15i/cockpit3d.py -- shared/extra/planes/f15i --glb shared/extra/models/cockpit3d/f15i.glb
#       NO_BAKE=1: plain colours, a quick look (about a minute); PREVIEW=<png>: a Cycles still from the eye instead
#       (PREVIEW_YAW, PREVIEW_PITCH, PREVIEW_FOV deg; NIGHT=1 the night floods), nothing written to the repo.
#
# The model is in Blender's frame about the eye (x right, +y ahead, z up, metres); the export moves it into the
# cockpit-view model's frame (f15i_bc.gltf beside the descriptor, half size about its eye, as the F-35I's) and writes
# beside the glb <out>.json (its eye, lamps, animations and controls) and f15i_bc.gltf.
#
# Places: the main panel's parts are measured off the foldout's front view (FO-3, "MAIN PANEL" items 1-39) in its
# pixels at FOLDOUT_M per pixel (px(); the MPD's bezel, 180 px, as 0.195 m: inferred, no public size), the consoles'
# off FO-2 and the right console's page. Every place and size the foldout does not give is inferred.
import importlib.util
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "plane")]
import arch  # noqa: E402
import glb_ktx2  # noqa: E402
import kit  # noqa: E402
import knobs  # noqa: E402

_spec = importlib.util.spec_from_file_location("f35_cockpit3d", os.path.join(HERE, "..", "f35i", "cockpit3d.py"))
f35 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(f35)  # its builders only: its main() runs as a script alone

# What tools/f15c/cockpit3d.py (the F-15C Baz: this module with its own panel, consoles and places) sets for its jet.
NAME, SHELL = "f15i", "cockpit_fg.glb"
f35.ATLAS_GAIN = 2.2  # its paints reach the panel's mid grey (PAINT)
f35.toggle, f35.rotary_knob = knobs.toggle, knobs.rotary_knob  # the F-15's switches and knobs
f35.ROUGH_PX = 1024  # at 512 the glareshield's narrowest faces took their neighbours' gloss in the atlas: a blue glint of sky
kit.FILL_SOFT = 0.5  # the shade stays in the corners and under the glareshield: at the Baz's 0.8 it lay over whole consoles
OUT_DIR = sys.argv[sys.argv.index("--") + 1]
PREVIEW = os.environ.get("PREVIEW", "")
PRESENT_SCALE = f35.PRESENT_SCALE  # the cockpit-view model's half size about the eye (tools/f35i/bc.py)
# The eye in the airframe's glTF frame (+Y up, -Z nose) and the canopy's hinge at its aft end: the descriptor's that
# setup writes beside the exterior (crates/iaf-tools/src/raam.rs: "eye", "parts.canopy.hinge"). The eye agrees with the
# photo from the seat's camera (1.158 m) and the seat's reference point + 0.795 m (docs/f15i.md §4.1).
EYE_G = [0.0, 1.1523, -5.3563]

# --- the main panel (tools/f15i/panel: FO-3 traced and folded to the photos) --------------------------------------
PANEL_DIR = os.path.join(HERE, "panel")
PLACES = {}  # build.py's page -> airframe move per fold group (PLACES)


def panel_import():
    """The main panel, its hood and the HUD's frame and glass: tools/f15i/panel/build.py's glb (the airframe's glTF
    frame), moved into the eye's frame."""
    import subprocess
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        glb, pl = os.path.join(tmp, "panel.glb"), os.path.join(tmp, "places.json")
        subprocess.run([bpy.app.binary_path, "-b", "--python", "build.py", "--", "panel_data.json",
                        os.path.join(PANEL_DIR, "tex.png"), "fold", glb], cwd=PANEL_DIR, env=dict(os.environ, PLACES=pl), check=True, capture_output=True)
        PLACES.update(json.load(open(pl)))
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=glb)
        for img in bpy.data.images:
            img.pack()
    eye = Vector((EYE_G[0], -EYE_G[2], EYE_G[1]))
    for o in set(bpy.data.objects) - before:
        if o.parent is None:
            o.matrix_world = Matrix.Translation(-eye) @ o.matrix_world
    for name in ("MPD_L", "MPD_R", "MPCD", "UFC_LCD"):
        SCREENS[name] = bpy.data.objects[name]


def fo3(px, py, d=0.0, g="M"):
    """The frame on the main panel at FO-3's page pixel (px, py) of fold group `g` (build.py: M upper, U the UFC, L
    lower, C the MPCD, WL / WR the knee panels, P the pedestal), `d` m toward the pilot: x right, y up the face, z
    toward the pilot (the eye's frame)."""
    P = PLACES
    flat = Vector(((px - P["CX"]) * P["S"], P["Y0"] - d, P["Z0"] - (py - P["PY0"]) * P["S"]))
    eye = Vector((EYE_G[0], -EYE_G[2], EYE_G[1]))
    axes = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    return Matrix.Translation(-eye) @ Matrix(P["groups"][g]) @ Matrix.Translation(flat) @ axes


# --- the old panel face (the tub's front wall still hangs from it) -------------------------------------------------
TILT = 10.0  # the main panel leans back (deg; inferred from the photos)
FACE_Y, FACE_Z = 0.74, -0.35  # the face passes through (0, FACE_Y, FACE_Z): the MPDs 0.74 m ahead of the eye
# The foldout's front view (FO-3's right page, as rendered at 110 dpi and halved: 1,600 px across both pages): its
# centre line (the UFC's middle) at FOLDOUT_X px, the HUD's foot (item 4's bottom) at FOLDOUT_Y px, FOLDOUT_M m a px.
FOLDOUT_X, FOLDOUT_Y, FOLDOUT_M = 1118.0, 370.0, 0.00108
HUD_FOOT_Z = -0.14  # the combiner's foot, 8 deg under the eye 0.62 m ahead (inferred: the photo's)


def on_face(x, z, depth=0.0):
    """A point on the panel face at lateral x, height z (m about the eye); `depth` toward the pilot along its normal."""
    t = math.radians(TILT)
    return (x, FACE_Y + (z - FACE_Z) * math.tan(t) - depth * math.cos(t), z + depth * math.sin(t))


def face_m(x, z, depth=0.0):
    """The local frame on the face at (x, z): x right, y up the face, z toward the pilot."""
    return Matrix.Translation(on_face(x, z, depth)) @ Matrix.Rotation(math.radians(90 - TILT), 4, 'X')


def fx(px):
    return (px - FOLDOUT_X) * FOLDOUT_M


def fz(py):
    return HUD_FOOT_Z - (py - FOLDOUT_Y) * FOLDOUT_M


def pm(px, py, depth=0.0):
    """The face's frame at the foldout's pixel (px, py)."""
    return face_m(fx(px), fz(py), depth)


UFC_D = 0.06  # the UFC's face over the panel's (inferred)
UFC_TOP = 418  # its top edge (foldout px): under the hood's lip, as the photo shows it
FV = 1 / math.cos(math.radians(TILT))  # a height difference on the face as a length along it


def outline_px(pts, py0):
    """Foldout pixels as the face frame's local (x, y) about the row py0 (x at the centre line)."""
    return [(fx(x), (fz(y) - fz(py0)) * FV) for x, y in pts]


# --- the consoles, the tub, the canopy --------------------------------------------------------------------------
CZ = -0.60  # the consoles' top (0.60 m under the eye; inferred, as the F-35I's 0.57)
SILL_X = 0.52  # the rails' middle: the canopy's 0.58 m outside half-width less the frame (inferred)
FLOOR_Z = -1.06
# The centre stick: its boot in the floor (x, y, z) and the grip's top 0.55 m above it (inferred: the stick between
# the knees, its grip at the thighs' height, as the photos show the F-15E's).
STICK_FOOT = (0.0, 0.36, FLOOR_Z + 0.06)
STICK_LEN = 0.46
# The shell's textured walls, seat and sills (FlightGear's F-15C, pale blue-grey) as the F-15E's black tub (P2):
# their colour factor (cockpit3d.gd); the walls' mean (0.50, 0.55, 0.60) to about 0.10 grey: at 0.15 the photo's
# light blotches showed on the left wall in the sun.
SHELL_TINT = [0.2, 0.18, 0.17]
STICK_DEG = 9.0  # its tilt at full deflection (inferred: the F-15's long-throw stick)
# The throttles on the left console's inboard column (FO-2 item 4), built at military power (the quadrant's MIL, page y
# 645): THROTTLE_AFT aft at idle (IDLE, 705) and THROTTLE_AB forward at full afterburner (MAX, 572): 0.85 mm a page pixel.
THROTTLE_AFT, THROTTLE_AB = 0.051, 0.062
# The day's light (cockpit3d.gd _setup_canopy_light, _setup_light): the plain parts' fill, most of it through the canopy, and
# the painted parts' baked with its shade (bake_fill). The canopy jettison grip, in the shade under the left sill, reads
# a pale cream at the plain parts' (the tonemapper whitens a bright yellow); at 0.4 its yellow has P1's hue.
DAY_FILL, CANOPY_LIGHT = 0.9, [0.2, 0.75]
# The consoles' white print is a second layer over their faces, f15e_console_legend (console_legends; console_legend.png), so
# that at night it glows (CONSOLE_GLOW x its texels) and the grey under it does not. FACE_FACTOR its base colour (linear).
FACE_FACTOR = 0.09
CONSOLE_GLOW = [0.18, 0.6, 0.25]
DAY_FILLS = {"cockpit_baked": 0.95, "f15e_console_legend": 1.85, "jett_yellow": 0.4}
NIGHT_FLOOD = 0.4
FLOOD_RGB = (0.92, 0.96, 1.0)  # as the F-35I's neutral white (MIL-STD-3009's white; the F-15I's own tint open)

REG = f35.REG  # every control its own node (f35.reg): put_toggle & co register into it


class Mats(f35.Mats):
    """The F-35I's materials with the F-15E's paint, as its photos show it: a mid grey main panel (build.py's texture),
    near-black consoles, display bezels, UFC and glareshield, black dials, white legends. A fan site says the F-15I is "painted black inside
    for goggles" (docs/f15i.md §4); no F-15I photo shows it (searched 2026-12-15), so the photos' grey stays."""

    def __init__(self, flat=False):
        super().__init__(flat)
        m = kit.material
        if flat:
            def m(*a, grain=0.0, wear=0.0, coat=0.0, **k):
                return kit.material(*a, **k)
        self.panel = m("panel_grey", (0.016, 0.016, 0.018), roughness=0.62, grain=0.05, wear=0.5)  # consoles: P1 / P2 near black
        self.housing = m("housing_grey", (0.022, 0.023, 0.025), roughness=0.55, grain=0.05, wear=0.45)
        self.plate = m("insert_grey", (0.012, 0.012, 0.013), roughness=0.55, wear=0.4)
        self.hood = m("glareshield_dark", (0.020, 0.021, 0.023), roughness=0.85, grain=0.10, wear=0.25)
        self.floor = m("tub_floor_grey", (0.034, 0.035, 0.037), roughness=0.9, grain=0.15, wear=0.3)
        self.dial = m("dial", (0.006, 0.006, 0.007), roughness=0.6)
        self.needle = m("needle", (0.70, 0.70, 0.68), roughness=0.5)
        self.sky = m("adi_sky", (0.10, 0.108, 0.14), roughness=0.4)  # P1: blue-grey 118/124/133 of 255 (0.18 read a grey 162; review 26)
        self.earth = m("adi_earth", (0.012, 0.012, 0.012), roughness=0.4)
        self.screen = m("mpd_glass", (0.004, 0.005, 0.006), roughness=0.05, coat=1.0)
        self.lens_cluster = m("lens_dark", (0.03, 0.012, 0.008), roughness=0.15)
        self.helmet = m("seat_pad", (0.03, 0.035, 0.025), roughness=0.9, grain=0.1)
        # The handles' yellow (P1's canopy jettison handle): the F-35I's stripe_yellow reads orange in the sun, 0.70 / 0.45 cream
        self.yellow = m("f15e_yellow", (0.55, 0.32, 0.01), roughness=0.5)
        # The canopy jettison grip: P1's 234 / 186 / 80 in the sun (f15e_yellow reads 190 / 160 / 100 there); matte, so
        # the sky's sheen does not wash it pale
        # 0.70 / 0.27 read 141 / 116 / 75 in the game's shade (P1 220 / 182 / 78): full red, more green
        # (1.0 / 0.45 / 0 read 189 / 143 / 50, 0.84 / 0.45 / 0.12 183 / 146 / 95; P1 169 / 140 / 74; review 29; 0.78 / 0.43 /
        # 0.06 a median 173 / 134 / 62, P1 173 / 145 / 74; review 31)
        self.jett_yellow = m("jett_yellow", (0.78, 0.51, 0.09), roughness=0.85)
        self.jett_band = m("jett_band", (0.075, 0.068, 0.062), roughness=0.7)  # its bands: P1 grey 113 / 109 / 101 (0.11 / 0.085 / 0.075 read 139 / 122 / 112, review 32), not black (0.22 / 0.20 / 0.25 read 173 / 166 / 171; reviews 29, 30)
        self.gear_knob = m("gear_knob", (0.055, 0.060, 0.068), roughness=0.5)  # P1's pale blue-grey jettison knob
        self.lever_grey = m("lever_grey", (1, 1, 1), roughness=0.5, image=lever_tones())  # the fuel selector
        self.hud_mount = m("hud_mount", (0.13, 0.125, 0.12), roughness=0.5)  # P1's HUD mount fittings: 150 / 145 / 140
        self.hud_mount_l = m("hud_mount_l", (0.055, 0.05, 0.058), roughness=0.6)  # P1's left arm darker: 85-120 (review 24), lilac grey ~105/95/105 (review 29: 0.06/0.052/0.044 read tan)
        self.red_cap = m("red_cap", (0.035, 0.004, 0.003), roughness=0.5)  # its red centre (P1)
        self.sill_plate = m("sill_plate", (0.03, 0.03, 0.032), roughness=0.6)  # P1's mid grey wall by the canopy jettison
        # the right wall (wall_r.json) faces the seat out of the sun: sill_plate read 45 / 255 there, P1 78, blue-grey
        self.wall_r = m("wall_r", (0.035, 0.037, 0.040), roughness=0.6)  # 0.055 read 98 in the game's sun, P1 67-78
        self.box_r = m("box_r", (0.009, 0.0045, 0.0045), roughness=0.7)  # P1's dark brown box right of it (30 / 19 / 23)
        self.sill_lip = m("sill_lip", (0.09, 0.09, 0.09), roughness=0.6)  # P1's pale lip along the left sill (100-120)
        self.sill_dark = m("sill_dark", (0.013, 0.013, 0.014), roughness=0.6)  # P1's sill under the lip (45-55)
        self.arch_paint = arch.paint_material()  # the windscreen's arch and the canopy's front frame (arch.py)
        self.heel, self.strip_grey = m("stick_column", (0.030, 0.034, 0.040), roughness=0.62, wear=0.6), m("stick_joint", (0.0276, 0.0313, 0.0368), roughness=0.55, wear=0.6)
        self.pickle = m("pickle_red", (0.42, 0.012, 0.010), roughness=0.45)  # the grip's red buttons (a Baz's photos of 2005)
        self.bow_seal = m("bow_seal", (0.30, 0.28, 0.23), roughness=0.8)  # the canopy's front seal: P4's pale beige
        self.bow_print = m("bow_print", (0.35, 0.35, 0.33), roughness=0.6)  # the compass card's and READY's white print
        self.flag = m("flag_red", (0.60, 0.075, 0.035), roughness=0.6)  # the instruments' OFF flags (P1's standby attitude)
        self.bow_black = m("bow_black", (0.014, 0.014, 0.014), roughness=0.8)  # the frame's parts: black in P4
        self.bow_mirror = m("bow_mirror", (0.8, 0.8, 0.8), metallic=1.0, roughness=0.1)  # the game's: bow_mirror.gdshader
        # unlit: a tenth of the lit colour; the engine fire lights near black (P1: their unlit lenses read 18-25)
        for key, rgb, off in (("caution", (1.0, 0.62, 0.05), 0.10), ("fire", (1.0, 0.08, 0.04), 0.10),
                              ("green", (0.1, 1.0, 0.2), 0.10), ("ready", (0.1, 1.0, 0.2), 0.10),
                              ("fire_dark", (1.0, 0.08, 0.04), (0.06, 0.036, 0.033)), ("fire_pale", (1.0, 0.08, 0.04), (0.2, 0.2, 0.2)),
                              # the caution lights panel and EMIS LMT: P1's unlit windows near black (18 / 17 / 15)
                              ("caution_dark", (1.0, 0.62, 0.05), 0.006),
                              # the canopy bow's READY, white letters unlit (bow_print)
                              ("ar_ready", (0.1, 1.0, 0.2), None),
                              # the words on an unlit lens (lens_print): white, no light of their own
                              ("print", (0.0, 0.0, 0.0), None),
                              # the HUD panel's master mode buttons' legends (green: inferred), its BIT ball's white
                              ("mode", (0.1, 1.0, 0.2), 0.03), ("bit", (0.15, 0.15, 0.15), 4.7)):
            unlit = off if isinstance(off, tuple) else tuple(c * off for c in rgb) if off else (0.35, 0.35, 0.33)
            self.lens[key] = m("lens_" + key, unlit, roughness=0.15,
                               coat=0.5,
                               emission=(rgb, 0.0))
        # The parts of knobs.py, their colours a front cockpit's photos' (docs/f15i.md §4.1 "The knobs, switches and levers")
        self.knob_grey = m("knob_grey", (0.105, 0.125, 0.150), roughness=0.45)  # the consoles' knobs: pale blue-grey
        self.wheel_red = m("gear_wheel_red", (0.130, 0.008, 0.010), roughness=0.4)
        self.hook_brown = m("hook_brown", (0.085, 0.022, 0.014), roughness=0.5)
        self.guard_green = m("guard_green", (0.012, 0.050, 0.024), roughness=0.5)
        self.red_cap_bright = m("regulator_red", (0.42, 0.035, 0.018), roughness=0.5)
        self.regulator_green = m("regulator_green", (0.020, 0.21, 0.035), roughness=0.5)
        self.ball_white = m("ball_white", (0.170, 0.170, 0.172), roughness=0.4)
        jet_materials(self, flat)


def jet_materials(m, flat):
    """The seat's and the footwell's, and the round gauges' glass (the Baz has its own)."""
    k = 1.0 if PREVIEW else PRESENT_SCALE  # the export bakes the model at half size
    m.gauge_glass = kit.material("gauge_glass", (0.0, 0.0, 0.0), roughness=0.06, alpha=0.02)
    # The fasteners and the switches' levers as dull bare metal: a mirror of metal takes the sky's blue in the shade.
    m.alu = kit.material("fastener", (0.072, 0.074, 0.078), roughness=0.34)
    m.metal = kit.material("switch", (0.16, 0.16, 0.165), roughness=0.34)
    for name, colour, rough, wear, blotch in (
            ("strip_grey", (0.0116, 0.0131, 0.0155), 0.50, 0.8, 0.25), ("heel", (0.021, 0.0235, 0.027), 0.62, 1.0, 0.25),
            ("wall_black", (0.018, 0.019, 0.021), 0.55, 1.0, 0.6),  # the side walls and sills (wall_lining)
            # the F-15's pan cushion: dark grey-green coated cloth; the webbing grey, the buckles
            # bare metal (docs/f15i.md §4.1)
            ("cushion", (0.0105, 0.013, 0.0115), 0.62, 0.12, 0.35), ("webbing", (0.028, 0.029, 0.027), 0.90, 0.10, 0.3),
            ("buckle", (0.110, 0.112, 0.115), 0.35, 0.4, 0.2)):
        setattr(m, name, painted_metal("well_" + name, colour, rough, wear, k, blotch))


# --- builders -----------------------------------------------------------------------------------------------------

pbox = f35.pbox


def gauge(name, m, r, mats, ticks=12, needle=True, case=True):
    """A round instrument at frame `m`: its case, black dial with white ticks and its needle (`name`_needle, about the
    dial's centre); returns the needle's objects. Without `case` the needle alone, on the dial at `m` (the panel's
    texture draws the dial)."""
    def build():
        kit.cyl(name + "_case", (0, 0, 0.006), r + 0.004, 0.012, mats.bezel, rot=(0, 0, 0), verts=32)
        kit.cyl(name + "_dial", (0, 0, 0.0125), r, 0.001, mats.dial, rot=(0, 0, 0), verts=32)
        for k in range(ticks):
            a = 2 * math.pi * k / ticks
            kit.box(f"{name}_tick{k}", (math.sin(a) * r * 0.85, math.cos(a) * r * 0.85, 0.0132),
                    (0.0012, r * 0.18, 0.0004), mats.needle, rot=(0, 0, -math.degrees(a)), bevel=0)
    if case:
        f35.placed(m, build)
    if not needle:
        return []
    parts = []
    z = 0.0145 if case else 0.0025
    f35.placed(m, lambda: parts.append(kit.box(name + "_needle", (0, r * 0.35, z), (0.0016, r * 0.95, 0.0006),
                                               mats.needle, bevel=0)))
    return parts


KEEP_PNG = ("f15e_console_legend", "f15e_arch", "lever_grey", "cockpit_baked")  # (BC1 shows its blocks in the dark paint)
BAKE_ALSO = ()  # further materials (Mats' names) whose look goes into the atlas: a jet's own (the Baz's)
GLASSES = []  # the round instruments' glasses: (name, frame, radius, height over the face), built last (glasses)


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


ANIMS = {}  # node -> [its parts, pivot (Blender, full size), the animation records (their axes glTF)]


def anim(node, parts, pivot, recs):
    ANIMS[node] = [parts, Vector(pivot), recs]


def face_axis(m, local=(0, 0, 1)):
    return f35.gltf((m.to_3x3() @ Vector(local)).normalized())


def needle(node, m, r, mats, prop, factor=0.0, offset=0.0, table=None, ticks=12, case=True):
    """A gauge with its needle turning clockwise (seen from the eye) by `prop`."""
    parts = gauge(node, m, r, mats, ticks=ticks, case=case)
    rec = {"prop": prop, "centre": [0, 0, 0], "axis": face_axis(m, (0, 0, -1))}
    if table is not None:
        rec["table"] = table
    else:
        rec.update(factor=factor, offset=offset)
    anim(node, parts, m @ Vector((0, 0, 0.0145 if case else 0.0025)), [rec])


def off_flag(node, m, prop, mats, at=(0, 0), size=(0, 0), turn=0, z=0.0024, word=None, mat=None, outline=None):
    """An instrument's flag on the face `m`: a bar of `size` at `at` (m) turned `turn` degrees, or the shape `outline`, `word`
    printed on it in black; in view while `prop` is 1, else behind the face."""
    name, mat = node + "_flag", mat or mats.flag
    if outline:
        f35.prism(name, outline, m, z - 0.0002, z + 0.0002, mat)
    else:
        f35.placed(m, lambda: kit.box(name, (*at, z), (*size, 0.0004), mat, rot=(0, 0, turn), bevel=0))
    p = [bpy.data.objects[name]]
    if word:
        bpy.context.view_layer.update()
        p.append(printed(lambda u, v: m @ Matrix.Translation((at[0] + u, at[1] - v, z + 0.0002)), 0, 0, word, size[1] * 0.62,
                         mats.bow_black, node + "_word", off=0.0001))
    anim(node + "_FLAG", p, m @ Vector((*at, z)), [{"prop": prop, "type": "translate", "axis": face_axis(m, (0, 0, 1)),
                                                    "table": [[0, -0.006 / PRESENT_SCALE], [1, 0]]}])


def cage_knob(at, mats):
    """The standby attitude indicator's knob on a stem at its case's lower right corner, pulled to cage the gyro and held
    out (FO-3 and FO-2 give its place, P1 and the Baz's photos of 2005 its shape; its 10 mm of travel is inferred)."""
    node = "SBY_CAGE"
    f35.placed(at, lambda: (kit.cyl("m_" + node, (0, 0, 0.0025), 0.0062, 0.005, mats.dial, rot=(0, 0, 0), verts=24),
                            kit.cyl(f"c_{node}_stem", (0, 0, 0.008), 0.0021, 0.020, mats.alu, rot=(0, 0, 0), verts=12),
                            kit.cyl(f"c_{node}_rim", (0, 0, 0.0190), 0.0056, 0.008, mats.gear_knob, rot=(0, 0, 0), verts=24),
                            kit.cyl(f"c_{node}_face", (0, 0, 0.0231), 0.0038, 0.0006, mats.dial, rot=(0, 0, 0), verts=20),
                            kit.cyl(f"c_{node}_screw", (0, 0, 0.0234), 0.0016, 0.0006, mats.alu, rot=(0, 0, 0), verts=12)))
    f35.put_push(node, at, mats, "f15/standby/cage", travel=0.010, pull=True,
                 parts=[f"c_{node}_{k}" for k in ("stem", "rim", "face", "screw")])


def screen(name, m, w, h, mat):
    """A flat screen in frame `m` (the game draws it: a lit blank or a display), its UVs 0..1 left to right and top
    to bottom."""
    me = bpy.data.meshes.new(name)
    corners = [tuple(m @ Vector((dx * w / 2, dy * h / 2, 0.0))) for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    me.from_pydata(corners, [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name="UVMap")
    for li, st in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[li].uv = st
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    return o


SCREENS = {}  # node -> object


def lamp_lens(name, m, w, h, mat, d0=0.0):
    pbox(m, name + "_lens", 0, 0, w, h, d0, d0 + 0.006, mat, bevel=0.001)
    return bpy.data.objects[name + "_lens"]


LAMPS = {}  # node -> (object, key, lens material key)
RIDES = {}  # node -> the node it moves with (a light on the canopy's frame, a button's legend)
PRINTS = {}  # node -> the object: the words on a lamp's lens (lens_print)


def lamp(node, m, w, h, mats, key, colour):
    LAMPS[node] = (lamp_lens(node, m, w, h, mats.lens[colour]), key, colour)


# A counter's figures, drawn by the game: name -> [where, its right, up and face directions] (glTF).
READOUTS = {}


def readout(name, m):
    READOUTS[name] = [list(f35.gltf(m @ Vector((0, 0, 0.001))))] + [list(face_axis(m, a))
                                                                   for a in ((1, 0, 0), (0, 1, 0), (0, 0, 1))]


# lever_knob's sections, the panel up: (height, half width, circle radius, the front face's inset) in mm, and the grey
# there (its red of 255): the cockpit's shade falls evenly, so the photo's dark flare over the base, the light edge
# round the top and the top lighter than the sides are painted on.
LEVER = (((0.0, 11.0, 11.0, 0.0), 56), ((2.0, 11.0, 11.0, 0.0), 64), ((2.5, 10.6, 10.6, 0.0), 72),
         ((3.4, 8.7, 10.6, 0.0), 46), ((4.8, 7.2, 10.6, 0.0), 44), ((6.8, 6.1, 10.5, 0.0), 50),
         ((9.5, 5.4, 10.5, 0.0), 57), ((13.0, 5.0, 10.4, 0.0), 62), ((18.9, 4.9, 10.3, 0.0), 66),
         ((19.6, 4.7, 10.1, 0.2), 104), ((20.0, 4.2, 9.6, 0.7), 98), ((20.0, 3.8, 9.2, 1.1), 82))


LEVER_FACTOR = 0.2  # lever_grey's base colour factor: its texels stored lighter, as the panel face's (FACE_FACTOR)


def lever_tones():
    """lever_grey's texture: LEVER's greys, a section each eighth of its rows, a little blue as in the photos."""
    n = 8 * (len(LEVER) - 1) + 1
    grey = np.interp(np.arange(n) / 8, range(len(LEVER)), [g for _, g in LEVER]) / 255
    lin = ((np.stack([grey, grey * 1.07, grey * 1.13], 1) + 0.055) / 1.055) ** 2.4 / LEVER_FACTOR
    rows = np.hstack([1.055 * lin ** (1 / 2.4) - 0.055, np.ones((n, 1))])[::-1]
    return kit.image("lever_grey", np.repeat(rows[:, None], 8, 1))


def lever_knob(name, mats):
    """The fuel quantity selector: a bar handle across a round base, its pointer end +y. Its shape and sizes are read
    off an F-15 panel photo from the seat (docs/f15i.md §4.1): the base 22 mm across, the handle 10 mm wide and 20 mm
    off the panel, its sides flaring into the base, its tail rounded over the rim, its front face sloping down to the
    rim; the white pointer on its black inlay runs from the rim up that slope and ends in an arrow on the top."""
    mm = 0.001
    front = lambda z: 10.9 - 3.6 * max(0.0, z - 2.5) / 17.5  # the front face's y at height z

    def ring(z, w, r, inset=0.0):
        """The section at height z: a bar of half width w (its front corners rounded) cut by the circle r."""
        f, c = r if w >= r else front(z) - inset, 1.4  # (the base: a full circle)
        half = [((w - c) * k / 6, f) for k in range(6)] + [(w - c + c * math.sin(a), f - c + c * math.cos(a))
                                               for a in (0.0, math.pi / 8, math.pi / 4, math.pi * 3 / 8, math.pi / 2)]
        half += [(w, f - c - (f - c + r) * k / 10) for k in range(1, 11)] + [(w * (1 - k / 6), -r) for k in range(1, 7)]
        pts = half + [(-x, y) for x, y in half[-2:0:-1]]
        k = [min(1.0, r / math.hypot(x, y)) for x, y in pts]
        return [(x * a * mm, y * a * mm, z * mm) for (x, y), a in zip(pts, k)]

    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows = [[bm.verts.new(p) for p in ring(*sec)] for sec, _ in LEVER]
    v = {p: (8 * k + 0.5) / (8 * (len(LEVER) - 1) + 1) for k, row in enumerate(rows) for p in row}
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a)):
            bm.faces.new((a[i - 1], b[i - 1], b[i], a[i]))
    bm.faces.new(rows[-1])
    for face in bm.faces:
        for loop in face.loops:
            loop[uv].uv = (0.5, v[loop.vert])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = f35._mesh(name, bm, mats.lever_grey)
    o.data.shade_smooth()
    o.data.set_sharp_from_angle(angle=math.radians(40))

    def strip(suffix, path, off, mat):
        """A ribbon on the front face and the top through `path` [(y, z, half width)], `off` mm proud."""
        bm = bmesh.new()
        rows = [[bm.verts.new((s * w * mm, (y + (off if z < 20.0 else 0.0)) * mm, (z + (off if z > 18.9 else 0.0)) * mm))
                 for s in (1, -1)] for y, z, w in path]
        for (a, b), (c, d) in zip(rows, rows[1:]):
            bm.faces.new((a, c, d, b))
        f35._mesh(name + suffix, bm, mat)
        return name + suffix

    edge = [(front(z) - d, z) for z, d in ((2.5, 0.0), (18.9, 0.0), (19.6, 0.2), (20.0, 0.7))]
    return [name,
            strip("_inlay", [(y, z, 1.9) for y, z in edge] + [(-2.4, 20.0, 1.9)], 0.15, mats.dial),
            strip("_index", [(y, z, 0.65) for y, z in edge] + [(3.6, 20.0, 0.65), (1.4, 20.0, 1.4), (0.7, 20.0, 1.4),
                                                             (0.6, 20.0, 0.7), (-1.0, 20.0, 0.7)], 0.3, mats.label)]


def label(m, text, u, v, mats, size=0.0046):
    f35.lab(m @ Matrix.Translation((u, v, 0.0)), text, 0, 0, mats, size=size)


# --- the main panel (FO-3, the foldout's items numbered) ---------------------------------------------------------

def gear_wheel(mats):
    """The landing gear handle about its slot: the lever and the thick red wheel at its end, its axle across the cockpit
    (a front cockpit's photos; FO-3 draws it edge on, 19 by 44 mm); the last part is the lamp, a lit band round it."""
    axle = Matrix.Translation((0, 0, 0.060)) @ Matrix.Rotation(math.radians(90), 4, "Y")
    r = 0.022
    return [kit.sweep("gearm_lever", mats.alu, kit.rounded_rect(0.008, 0.012, 0.003, 2), [(0, 0, 0.0), (0, 0, 0.048)], ref=(1, 0, 0)),
            knobs.turned("gearm_wheel", [(r * 0.55, -0.0105), (r * 0.86, -0.0105), (r * 0.98, -0.0075), (r, -0.004), (r, 0.004),
                                         (r * 0.98, 0.0075), (r * 0.86, 0.0105), (r * 0.55, 0.0105)], mats.wheel_red, 40, axle,
                         flutes=20, depth=0.0008),
            knobs.turned("gearm_lamp", [(r * 1.012, -0.0022), (r * 1.018, 0.0), (r * 1.012, 0.0022)], mats.lens["gear"], 40, axle)]


def hazard_plate(name, m, w, h, mats):
    """A yellow plate `w` by `h` (m) with black diagonal bands."""
    def build():
        o = kit.box(name, (0, 0, 0.0008), (w, h, 0.0016), mats.yellow, bevel=0)
        band(o, mats.hatg, Vector((0.75, 0.66, 0.0)), [k * 0.0105 for k in range(-3, 4)], 0.0048)
    f35.placed(m, build)


def jett_grip(mats):
    """The canopy jettison handle's grip, y up its dome: a flat-bottomed yellow dome, thin black lines over it, its white
    unlock tab at its lower inboard edge (the photos of an F-15E's and a Baz's; its place and size P1's)."""
    g = knobs.loft("canopy_jett", [[(x * f, y, z * f * 0.90) for x, z in knobs.oval(0.043, 0.043, 32)]
                                   for y, f in ((-0.0120, 0.93), (-0.0105, 0.97), (-0.004, 1.0), (0.004, 0.985), (0.0115, 0.92),
                                                (0.0175, 0.80), (0.0220, 0.62), (0.0250, 0.40), (0.0265, 0.14))],
                   mats.jett_yellow, sharp=60)
    band(g, mats.jett_band, Vector((0.6, 0.0, 0.8)), (-0.011, 0.0, 0.011), 0.0018)
    kit.box("canopy_jett_unlock", (-0.010, -0.0065, 0.0185), (0.013, 0.010, 0.006), mats.needle, rot=(-8, -36, 0),
            bevel=0.002)
    return ["canopy_jett", "canopy_jett_unlock"]


def emergency_pull(node, m, mats, prop, w, h, tag=False):
    """An emergency pull handle: the yellow oval on its stem, two thin slanted black bands at each end and PULL along its
    middle, black, or with `tag` yellow on a black label (the Baz's); pulled out."""
    parts = []
    s, up = max(w, h), h > w

    def build():
        parts.extend(knobs.pull_handle("c_" + node, mats, w, h, mats.yellow, p=2.0))
        along, across = (Vector((0, 1, 0)), Vector((1, 0, 0))) if up else (Vector((1, 0, 0)), Vector((0, 1, 0)))
        band(bpy.data.objects["c_" + node], mats.hatg, (along * 0.93 + across * 0.37).normalized(),
             (-0.39 * s, -0.27 * s, 0.27 * s, 0.39 * s), 0.045 * s)
        if tag:
            a, b = 0.44 * s, 0.50 * min(w, h)
            kit.box("c_" + node + "_tag", (0, 0, 0.0282), (b, a, 0.0006) if up else (a, b, 0.0006), mats.hatg, bevel=0)
            parts.append("c_" + node + "_tag")
    f35.placed(m, build)
    f35.put_push(node, m, mats, prop, pull=True, travel=f35.PULL_M, parts=parts)
    cap = 0.079 * s if up else 0.30 * min(w, h)  # down the handle: the four letters inside the label, between the bands
    on_button(node, lambda u, v: m @ Matrix.Translation((u, -v, 0)), 0, 0, "PULL", cap, mats.yellow if tag else mats.bow_black,
              cap * 1.35 if up else 0.0)


def main_panel(mats):
    """The main panel's moving and lit parts on tools/f15i/panel's panel (panel_import), at FO-3's items (fo3(): page
    pixels of the rectified drawing): the needles and the attitude ball over the drawn dials, the lamps, the handles,
    switches and knobs, the engine monitor's screen. Their places within an item are FO-3's where the drawing shows
    them, else inferred (marked)."""
    px = PLACES["S"]  # m a page pixel
    # The standby instruments (items 21-23, 28, 29): needles over the dials the texture draws (the cases' faces 12 mm
    # proud of the panel).
    # Their dials are FlightGear's photo faces (build.py FG_DECALS, the F-15C's same instruments): each scale below is
    # read off its dial (the marks' angles clockwise from 12 o'clock).
    # (the airspeed dial at P1's size: its tick ring 42 x 48 of 1420 x 950, ours was 69 x 60; review 28)
    needle("ASI", fo3(234.5, 961, 0.012, "L"), 25 * px, mats, "instrumentation/airspeed-indicator/indicated-speed-kt",
           table=[[0, 0], [50, 20], [100, 85], [150, 151], [200, 216], [300, 253], [400, 278], [500, 293], [600, 310],
                  [700, 323], [800, 339]], case=False)
    needle("ALT", fo3(396, 960, 0.012, "L"), 30 * px, mats, "instrumentation/altimeter/indicated-altitude-ft",
           factor=0.36, case=False)
    # Their OFF flags in the windows FO-3 draws; the standby attitude's red crescent as P1 shows it.
    off_flag("AOA", fo3(232, 1038, 0.012, "L"), "f15/flag/adc", mats, (-13.2 * px, 0), (11 * px, 4.2 * px), z=0.0014, word="OFF")
    off_flag("VVI", fo3(312, 1038, 0.012, "L"), "f15/flag/adc", mats, (0, -12.5 * px), (11 * px, 4.2 * px), z=0.0014, word="OFF")
    needle("AOA", fo3(232, 1038, 0.012, "L"), 30 * px, mats, "fdm/jsbsim/fcs/fly-by-wire/pitch/alpha-indicated",
           table=[[0, 263], [10, 182], [20, 100], [30, 30], [40, -31], [45, -60]], case=False)
    needle("VVI", fo3(312, 1038, 0.012, "L"), 30 * px, mats, "f16/avionics/vvi-indicated-speed-fps",
           table=[[-100, 88], [-66.7, 122], [-33.3, 162], [-16.7, 200], [-8.33, 236], [0, 270], [8.33, 304],
                  [16.7, 340], [33.3, 378], [66.7, 418], [100, 452]], case=False)  # 1000 ft/min = 16.7 ft/s
    at, rad = fo3(308, 962, 0.012, "L"), 34 * px
    adi(at, rad, mats, case=False)
    turns = [math.radians(a) for a in np.linspace(252, 322, 12)]
    off_flag("SBY_ADI", at, "f15/standby/flag", mats, z=0.0045,
             outline=[(k * rad * math.sin(a), k * rad * math.cos(a)) for k, way in ((0.74, 1), (0.52, -1)) for a in turns[::way]])
    cage_knob(at @ Matrix.Translation((27 * px, -26 * px, 0)), mats)
    # The round gauges' glasses, over their needles, as wide as the dials (build.py ROUND, DISCS).
    for name, x, y, r, g, d in (("ASI", 234.5, 961, 24.8, "L", 0.012), ("ALT", 396, 960, 31, "L", 0.012), ("AOA", 232, 1038, 27, "L", 0.012),
                                ("VVI", 312, 1038, 29.9, "L", 0.012), ("ADI", 308, 962, 27, "L", 0.0155), ("CLOCK", 734, 960, 32.7, "R", 0.012),
                                ("CABIN", 741.5, 1048, 30.4, "R", 0.012), ("UTL", 979, 785, 16.3, "M0", 0.004), ("PC1", 959, 837, 14.6, "M0", 0.004),
                                ("PC2", 1001, 837, 14.6, "M0", 0.004)):
        GLASSES.append((name, fo3(x, y, d, g), r * px, 0.0038))
    # The right side: the clock (item 15), the cabin pressure altimeter (16), the engine monitor display (17, a lit
    # blank: its formats are not built), the fuel quantity indicator (18), the hydraulic pressure gauges (12).
    clock_m = fo3(734, 960, 0.012, "R")
    r = 30 * px
    for name, length, rate in (("CLOCK_H", 0.6, 360.0 / 43200.0), ("CLOCK_M", 0.9, 360.0 / 3600.0)):
        p = []
        f35.placed(clock_m, lambda name=name, length=length: p.append(
            kit.box(name + "_needle", (0, r * length * 0.4, 0.0025 + (0.0006 if "M" in name else 0)),
                    (0.0018, r * length, 0.0006), mats.needle, bevel=0)))
        anim(name, p, clock_m @ Vector((0, 0, 0.0025)), [{"prop": "instrumentation/clock/indicated-sec",
                                                         "centre": [0, 0, 0], "axis": face_axis(clock_m, (0, 0, -1)),
                                                         "factor": rate, "offset": 0.0}])
    needle("CABIN_ALT", fo3(741.5, 1048, 0.012, "R"), 30 * px, mats, "f16/cockpit/pressure-ft",
           table=[[0, 180], [10000, 223], [20000, 296], [30000, 360], [40000, 424], [50000, 497]], case=False)
    # The engine monitor's window (FO-3 item 17's inner window, page 790-900 x 980-1080).
    SCREENS["EMD"] = screen("EMD", fo3(845, 1022, 0.0125, "R"), 94 * px, 88 * px, mats.screen)  # P1's window
    fq = fo3(964, 995, 0.012, "R")  # the fuel gauge's dial in the case's upper part (the photo from the seat)
    p = []
    f35.placed(fq, lambda: p.append(kit.box("FUEL_needle", (0, 0.007, 0.0025), (0.0018, 0.018, 0.0006), mats.needle,
                                            bevel=0)))
    # One needle on the internal fuel: the sum of the sim's two needle sources (its tanks' groups, cockpit3d.gd
    # _fuel_qty), the dial's 0-14,000 lb from 245 deg to 467 deg.
    k = 222.0 / 14000.0
    # The bingo index on the dial's rim (TO p. 1-15), set by its knob at the case's upper right, under "BINGO" (P1).
    bug = []
    f35.placed(fq, lambda: bug.append(kit.box("FUEL_BINGO_bug", (0, 0.0205, 0.0022), (0.0028, 0.0035, 0.0006),
                                              mats.red, bevel=0)))
    anim("FUEL_BINGO", bug, fq @ Vector((0, 0, 0.0022)),
         [{"prop": "f15i/fuel/bingo-index", "centre": [0, 0, 0], "axis": face_axis(fq, (0, 0, -1)), "factor": k,
           "offset": 245.0}])
    # The selector at the centre of the face's printed arc, its seven positions 45 deg apart (BIT to CONF TANK,
    # TANK 1 up); the bingo knob under "BINGO".
    f35.put_rotary("FUEL_QTY_SEL", fo3(963, 1060, 0.012, "R"), mats, "f15i/fuel/qty-sel", ("",) * 7, deg=45.0,
                   knob=lever_knob)
    f35.put_rotary("FUEL_BINGO_SET", fo3(1002, 983, 0.012, "R"), mats, "f15i/fuel/bingo-set", ("", ""), r=0.0042)
    # The counters' windows where the face leaves room for them (P1): TOTAL over "TOTAL LBS", LEFT and RIGHT under
    # their words, either side of "LBS" (cockpit3d.gd _f15_levers writes the figures).
    for name, x, y, w in (("fuel_total", 964, 1014, 25), ("fuel_left", 946, 1033, 19), ("fuel_right", 981, 1033, 19)):
        m = fo3(x, y, 0.0125, "R")
        f35.placed(m, lambda: kit.box("cnt_" + name, (0, 0, 0), (w * px, 7.5 * px, 0.0008), mats.seal, bevel=0))
        readout(name, m)
    anim("FUEL_QTY", p, fq @ Vector((0, 0, 0.0025)),
         [{"prop": "f16/fuel/hand-fwd-lag", "centre": [0, 0, 0], "axis": face_axis(fq, (0, 0, -1)), "factor": k,
           "offset": 245.0},
          {"prop": "f16/fuel/hand-aft-lag", "centre": [0, 0, 0], "axis": face_axis(fq, (0, 0, -1)), "factor": k,
           "offset": 0.0}])
    # (their centres FO-3's drawn dials, where P1 shows them: the UTL in its dark inset, PC1 and PC2 under it)
    for name, (x, y), r, prop in (("HYD_UTL", (979, 785), 16, "f15i/hydraulics/utl-psi"),
                                  ("HYD_PC1", (959, 837), 14, "fdm/jsbsim/systems/hydraulics/sysa-psi"),
                                  ("HYD_PC2", (1001, 837), 14, "fdm/jsbsim/systems/hydraulics/sysb-psi")):
        needle(name, fo3(x, y, 0.004, "M0"), r * px, mats, prop, case=False,
               table=[[0, 100], [1000, 180], [2000, 298], [3000, 360], [4000, 414]])

    # Each MPD's BRT and CONT rockers at its bottom corners (tools/f15i/panel/panel_data.json `rockers`; which is
    # which inferred: BRT left, CONT right): a click steps the level down, from the bottom round to full.
    rockers = json.load(open(os.path.join(PANEL_DIR, "panel_data.json")))["rockers"]
    for node, prop, (x0, y0, x1, y1, _host) in zip(("MPD_L_BRT", "MPD_L_CON", "MPD_R_BRT", "MPD_R_CON"),
                                                   ("l-brt", "l-con", "r-brt", "r-con"), rockers):
        m = fo3((x0 + x1) / 2, (y0 + y1) / 2, 0.025, "M")
        f35.placed(m, lambda: kit.box("c_" + node, (0, 0, 0.0016), ((x1 - x0) * px, (y1 - y0) * px, 0.0032),
                                      mats.hat, bevel=0.0008))
        f35.reg(node, ["c_" + node], m @ Vector((0, 0, 0)),
                [{"centre": [0, 0, 0], "axis": f35.gltf(m.to_3x3() @ Vector((1, 0, 0))), "factor": 12.0,
                  "offset": -6.0}],
                {"prop": "f15i/mpd/" + prop, "mode": "cycle", "min": 0.25, "max": 1.0, "step": 0.25, "wrap": True,
                 "modelled": 1.0})
    # MASTER CAUTION (item 6) over the left MPD; the fire warning / extinguishing panel (item 8): the L ENG and R ENG
    # push-lights (its lower pair) and the extinguisher switch between (their places inferred within the panel).
    # MASTER CAUTION at P1's place (its lens 505-542 x 434-456 of 1420 x 950): FO-3's (375, 609) on the turned upper face
    lamp("lamp_master_caution_0", fo3(375, 609, 0.008, "M"), 30 * px, 24 * px, mats, "master_caution", "caution")
    lens_print("lamp_master_caution_0", "MASTER|CAUTION", 4 * px, mats, fo3(375, 609, 0.008, "M"))
    # The EMIS LMT light (FO-3's unnumbered light left of MASTER CAUTION, build.py's item E1 its housing): its lens
    # near black unlit (P1 near black there, lens_dark read rust in the sun), lit while EMIS LMT is selected. P1's dark lens is 20-24 px wide of
    # 1420 x 950 at 457-479: the housing's right side trimmed to page x 330 (FO-3's drawn 340.8 read 12 px wider).
    lamp("emis_lmt", fo3(319.1, 604.3, 0.008, "M0"), 17 * px, 12 * px, mats, "emis_lmt", "caution_dark")
    lens_print("emis_lmt", "EMIS|LMT", 3.6 * px, mats, fo3(319.1, 604.3, 0.008, "M0"))
    # The warning / caution / advisory lights (item 11) right of the UFC: FO-3's five cells, each a square red lens in a
    # dark housing, where P1 shows them: the second, fourth and fifth lit there (its (963-987, 1015-1037, 1042-1063) x
    # (430-452) of 1420 x 950), the first and third dark. P1's pitch, the row 2 px right of it to clear the UFC's side
    # plate. The words are FO-3's; AI over SAM is one split lens.
    for k, (x, lights) in enumerate(((732, (("rwr_ai", "AI"), ("rwr_sam", "SAM"))), (750.5, (("low_alt", "LOW|ALT"),)),
                                     (769, (("obst", "OBST"),)), (787.5, (("tf_fail", "TF|FAIL"),)),
                                     (806, (("canopy", "CAN|UNLKD"),)))):
        pbox(fo3(x, 604, 0.004, "M0"), f"wca_housing_{k}", 0, 0, 18.5 * px, 21 * px, 0.0, 0.004, mats.hatg, bevel=0.001)
        for half, (key, words) in enumerate(lights):
            node = f"wca_{k}" + (f"_{half}" if len(lights) > 1 else "")
            lm = fo3(x, 604 + (half - 0.5) * 8.5 * (len(lights) > 1), 0.008, "M0")
            lamp(node, lm, 15.5 * px, 17 * px / len(lights), mats, key, "fire")
            lens_print(node, words, (2.9 if "UNLKD" in words else 3.7) * px, mats, lm)
    for k, x in enumerate((135, 177)):
        lamp(f"lamp_eng_fire_{k}", fo3(x, 824, 0.004, "F"), 34 * px, 18 * px, mats, ("eng_fire_l", "eng_fire_r")[k], "fire_dark")
        lens_print(f"lamp_eng_fire_{k}", "FIRE|PUSH", 5 * px, mats, fo3(x, 824, 0.004, "F"))
    # The AMAD FIRE PUSH light over them and, on the panel's lower plate, the L and R BURN THRU lights: FO-3's boxes and
    # words. P1 shows that plate pale and even: the unlit lenses grey, their words black.
    lamp("lamp_amad_fire", fo3(155, 787, 0.004, "F"), 28 * px, 27 * px, mats, "amad_fire", "fire_dark")
    lens_print("lamp_amad_fire", "FIRE|PUSH", 5 * px, mats, fo3(155, 787, 0.004, "F"))
    for side, x in (("l", 140.3), ("r", 171.7)):
        lm = fo3(x, 859.6, 0.001, "F")
        lamp(f"lamp_burn_thru_{side}", lm, 26.6 * px, 12 * px, mats, f"burn_thru_{side}", "fire_pale")
        lens_print(f"lamp_burn_thru_{side}", f"{side.upper()}|BURN THRU", 2.8 * px, mats, lm, unlit=False)
    f35.put_toggle("FIRE_EXT", fo3(168, 752, 0.004, "F"), mats, "f15i/fire/ext", lo=-1.0, hi=1.0, modelled=0.0,
                   rest=0.0, length=0.012)

    # The armament control panel (item 24): the jettison knob (its round dial) over MASTER ARM; the emergency
    # jettison button (item 30).
    # The jettison knob is FO-3's large round knob (its ring about 40 mm across): P1's pale blue-grey knob at (160, 400)
    # of 710 x 475, its red centre facing the seat. Its four positions (the manual's) are printed on the panel.
    jk = fo3(145, 965, 0.004, "L")
    f35.put_rotary("JETT_KNOB", jk, mats, "f15i/armt/jett-knob", ("",) * 4, deg=40.0, modelled=0.0, r=0.016, h=0.018,
                   mat=mats.gear_knob)
    f35.placed(jk, lambda: kit.cyl("jett_knob_red", (0, 0, 0.0185), 0.008, 0.002, mats.red_cap, rot=(0, 0, 0), verts=24))
    bpy.context.view_layer.update()
    printed(lambda u, v: fo3(u, v, 0.0235, "L"), 145, 965, "JETT", 4.5 * px, mats.bow_print, "jett_knob_print")
    f35.put_toggle("MASTER_ARM", fo3(159, 1030, 0.004, "L"), mats, "f15i/armt/master-arm", modelled=0.0,
                   length=0.014)
    # The button stands in the plate's wide yellow ring, 56 % down the plate (P1; tools/f15i/panel/tex.py), no bezel of
    # its own: 24 mm across, inside the ring's dark centre, so the ring shows all round it
    f35.put_push("EMER_JETT", fo3(408, 1042, 0.004, "L"), mats, "f15i/armt/emer-jett", w=0.024, mat=mats.hatg,
                 round_=True, bezel=False)
    on_button("EMER_JETT", lambda u, v: fo3(u, v, 0.004, "L"), 408, 1042, "PUSH|TO|JETT", 4.5 * px, mats.bow_print)

    # The landing gear handle (item 25), its wheel standing edge on to the pilot; the three gear lamps over it.
    gm = fo3(105, 1165, 0.004, "L")
    gear = []
    f35.placed(gm, lambda: gear.extend(gear_wheel(mats)))
    LAMPS["lamp_gear_transit_0"] = (gear[-1], "gear_transit", "gear")
    anim("gear_handle", gear, gm @ Vector((0, 0, 0.0)),
         [{"prop": "controls/gear/gear-down", "centre": [0, 0, 0], "axis": face_axis(gm, (1, 0, 0)),
           "factor": -30.0, "offset": 15.0}])
    for k, key in enumerate(("gear_nose", "gear_left", "gear_right")):
        x, y = ((128, 1115), (112, 1129), (144, 1129))[k]  # FO-3's three light boxes, each with its word
        lamp(f"lamp_{key}_0", fo3(x, y, 0.004, "L"), 22 * px, 13 * px, mats, key, "green")
        lens_print(f"lamp_{key}_0", ("NOSE", "LEFT", "RIGHT")[k], 4.5 * px, mats, fo3(x, y, 0.004, "L"))
    # The gear warning's silence button over its words: a low black button in a white ring (150817-F-IO108-010; FO-3's place).
    m = fo3(156.5, 1155, 0.004, "L")
    f35.placed(m, lambda: (kit.cyl("m_TONE_SIL", (0, 0, 0.0005), 0.0045, 0.0010, mats.needle, rot=(0, 0, 0), verts=24),
                           kit.cyl("c_TONE_SIL", (0, 0, 0.0015), 0.0036, 0.0026, mats.hat, rot=(0, 0, 0), verts=24)))
    f35.put_push("TONE_SIL", m, mats, "f15i/tone-sil", travel=0.0012, parts=["c_TONE_SIL"])
    f35.put_toggle("PITCH_RATIO", fo3(192, 1180, 0.004, "L"), mats, "f15i/pitch-ratio", modelled=1.0)
    # The left knee panel: the arresting hook switch (item 36), the emergency landing gear handle (39).
    f35.put_toggle("HOOK", fo3(380, 1291, 0.004, "WL"), mats, "f15i/hook", modelled=0.0)
    # The two FLAP position lights on its foot: FO-3's box split in two, FLAP in each half. TO 1F-15E-1 gives the colours,
    # yellow in transit and green down; the yellow one over the green is inferred.
    # Nearly flush with their block (its face 8 mm off the panel), so they leave RADIO CALL under them in sight.
    for key, colour, y, h in (("flap_transit", "caution", 1367, 13), ("flap_down", "green", 1382, 15)):
        lamp(f"lamp_{key}", fo3(373.5, y, 0.0023, "WL"), 36 * px, h * px, mats, key, colour)
        lens_print(f"lamp_{key}", "FLAP", 6 * px, mats, fo3(373.5, y, 0.0023, "WL"))
    # The emergency landing gear handle: the oval handle on its stem FO-3 draws under the hatched EMERG LG plate, upright,
    # its ends black (the photos of a front cockpit); the plate's hatching beside the hook switch.
    hazard_plate("emerg_lg_plate", fo3(323, 1302, 0.0042, "WL"), 72 * px, 22 * px, mats)
    emergency_pull("ALT_GEAR", fo3(325, 1387, 0.004, "WL"), mats, "f15i/gear/emer-handle", 0.017, 0.048)
    # The internal canopy jettison handle: "black and yellow striped ... under the left canopy sill just aft of the
    # instrument panel" (TO 1F-15E-1 section I, Canopy). On the sill's inboard wall where P1 shows it: P1's (95, 437)
    # of 710 x 475 cast through its camera onto the shell (the wall's normal there 0.966 / 0 / -0.259). Its grip: jett_grip.
    n = Vector((0.966, 0.0, -0.259))
    up = Vector((0.259, 0.0, 0.966))
    wall = Matrix((up.cross(n), up, n)).transposed().to_4x4()  # x aft-to-nose, y up the wall, z inboard
    wall.translation = Vector((-0.510, 0.679, -0.579))

    def canopy_jett():
        kit.box("canopy_jett_plate", (0, 0, 0.002), (0.060, 0.095, 0.004), mats.sill_plate, bevel=0.002)

        # on a black post bent to the wall
        f35.placed(Matrix.Translation((-0.045, 0.0375, 0.018)), lambda: (jett_grip(mats), kit.sweep(
            "canopy_jett_post", mats.hatg, kit.rounded_rect(0.013, 0.017, 0.004),
            [(0.0, -0.010, 0.0), (0.0, -0.040, 0.0), (0.008, -0.058, -0.004), (0.020, -0.070, -0.012), (0.032, -0.076, -0.016)],
            ref=(0, 0, 1))))

    before = set(bpy.data.objects)
    f35.placed(wall, canopy_jett)
    # The handle and what moves with it: unlocked and pulled aft, it stays there (TO p. 1-158).
    jett = [o.name for o in set(bpy.data.objects) - before if o.name != "canopy_jett_plate"]
    f35.put_push("CANOPY_JETT", wall, mats, "f15i/canopy/jettison", pull=True, travel=f35.PULL_M, parts=jett)
    f35.REG["CANOPY_JETT"]["anim"][0]["axis"] = f35.gltf(Vector((0.0, -1.0, 0.0)))  # aft
    _latching("CANOPY_JETT")
    # The emergency vent handle (FO-3, the right main instrument sub panel, "TURN / PULL"): FO-3 draws the
    # emergency landing gear handle's oval.
    vm = fo3(872, 1420, 0.004, "WR")
    emergency_pull("EMER_VENT", vm, mats, "f15i/ecs/emer-vent", 0.018, 0.054)
    _latching("EMER_VENT")
    # The wall around it: P1 shows it mid grey (63 / 255 sRGB) where the shell is black. P1's polygon there cast through
    # its camera onto the shell, 4 mm proud (sill_wall.json); the handle's black placard (P1 (115-138, 423-455), about
    # 3.5 x 7.5 cm) on it, 3 mm proud of the wall.
    sill_wall(mats)
    pa, pb, pc = Vector((-0.4824, 0.7022, -0.5691)), Vector((-0.4510, 0.7130, -0.5767)), Vector((-0.4948, 0.7048, -0.6431))
    u, v = (pb - pa).normalized(), (pa - pc).normalized()
    pl = Matrix((u, v, u.cross(v))).transposed().to_4x4()
    pl.translation = (pb + pc) / 2 + u.cross(v) * 0.003
    # P1's placard is black with small white lettering: four thin grey lines of it across (its mean 35 of 255; at sill_lip
    # they read white in the game).
    f35.placed(pl, lambda: [kit.box("canopy_jett_placard", (0, 0, 0.001), (0.034, 0.075, 0.002), mats.hatg, bevel=0.0)]
               + [kit.box(f"canopy_jett_placard_l{k}", (0, y, 0.0022), (0.024, 0.002, 0.0004), mats.sill_plate, bevel=0.0)
                  for k, y in enumerate((0.026, 0.012, -0.004, -0.020))])
    # The lower right (item 19): the JFS control handle, an oval grip pointed at
    # its ends, near black with PULL down it (the photo of a front cockpit), and the brake hold switch.
    jm = fo3(946, 1141, 0.004, "R")
    jfs = []
    f35.placed(jm, lambda: (kit.cyl("jfsm_hub", (0, 0, 0.003), 0.0145, 0.006, mats.hud_mount, rot=(0, 0, 0), verts=28),
                            jfs.extend(knobs.pull_handle("jfsm", mats, 0.021, 0.056, mats.hatg, stem=0.014, thick=0.011, p=1.7))))
    f35.put_push("JFS_HANDLE", jm, mats, "f15i/engine/jfs-handle", pull=True, travel=f35.PULL_M, parts=jfs)
    on_button("JFS_HANDLE", lambda u, v: fo3(u, v, 0.004, "R"), 946, 1141, "PULL", 5 * px, mats.bow_print, 8 * px)
    f35.put_toggle("BRAKE_HOLD", fo3(1000, 1158, 0.004, "R"), mats, "f15i/brake-hold", modelled=0.0)
    # The centre pedestal: the emergency brake / steering handle (item 31), the pedal adjust knob (32).
    emergency_pull("EMER_BRAKE", fo3(486, 1147, 0.004, "P"), mats, "f15i/emer-brake", 0.058, 0.021)
    f35.put_push("PEDAL_ADJ", fo3(642, 1150, 0.012, "P"), mats, "f15i/pedal-adj", w=0.026, mat=mats.ball_white, round_=True,
                 pull=True, travel=0.01, bezel=False, h=0.010)
    on_button("PEDAL_ADJ", lambda u, v: fo3(u, v, 0.012, "P"), 642, 1150, "PULL", 6 * px, mats.bow_black)
    # The avionics' own power (the F-15E has no avionics master; TO pp. 1-68, 1-84, 2-8): the HUD control panel's BRT
    # knob (Fig 1-21, under the UFC: build.py's knob 5, FO-3's at (474, 782)), OFF at its detent 120 deg left of the
    # drawn index (inferred: Fig 1-21 prints OFF at its lower left), and each display's power rocker (Fig 1-24, build.py
    # POWER), ON up.
    hud_panel(mats)
    for name, (x, y, d, g) in PLACES["power"].items():
        pm = fo3(x, y, d + 0.0015, g)
        f35.reg("PWR_" + name, [f"pwr_{name}"], pm @ Vector((0, 0, 0)),
                [{"centre": [0, 0, 0], "axis": f35.gltf(pm.to_3x3() @ Vector((1, 0, 0))), "factor": -16.0,
                  "offset": 8.0}],
                {"prop": f"f15i/power/{name.lower()}", "mode": "cycle", "min": 0.0, "max": 1.0, "step": 1.0,
                 "wrap": True, "modelled": 1.0})



CAP_H = 0.729  # the built-in font's capitals, of its size


def legend(at, x, y, t, size, mat, name, rot=0.0, line=None, off=0.0004, curve=None, reach=0.05):
    """The text `t` (its lines split by "|") printed at (x, y) of a drawing, on the first surface under that place:
    `at(x, y)` the drawing's frame there (z toward the pilot), `rot` degrees anticlockwise as drawn, `size` the font's
    (m), `line` the lines' pitch (m; kit.text_decal)."""
    m = at(x, y)
    a = math.radians(rot)
    right = at(x + math.cos(a), y - math.sin(a)).translation - m.translation
    return kit.text_decal(name, t.replace("|", "\n"), mat, m @ Vector((0, 0, reach)), tuple(-m.to_3x3().col[2]), size,
                          tuple(right), off=off, curve=curve, line=line)


def printed(at, x, y, t, cap, mat, name, rot=0.0, stack=0.0, off=0.0004, tol=0.0015, reach=0.05):
    """A legend with capitals `cap` m high standing within `tol` of the face `at` draws (else the build stops: it hit a
    part); `stack` > 0 sets its letters one under the other, that pitch (m)."""
    size = cap / CAP_H
    o = legend(at, x, y, "|".join(t) if stack else t, size, mat, name, rot, stack or 1.65 * cap, off, 3, reach)
    m = at(x, y).inverted()
    z = [(m @ v.co).z - off for v in o.data.vertices]
    if max(map(abs, z)) > tol:
        raise SystemExit(f"legend {t!r} at ({x}, {y}): {min(z) * 1000:.1f} .. {max(z) * 1000:.1f} mm off its face")
    return o


FRONT_LEGENDS = json.load(open(os.path.join(PANEL_DIR, "front_legends.json")))["parts"]


def front_legends(mats):
    """The front panel's printed legends (panel/front_legends.json), set before the switches and knobs stand on it."""
    for p in FRONT_LEGENDS:
        mat = mats.bow_black if p.get("ink") == "black" else mats.label
        for t, x, y, *r in p["legends"]:
            cap, rot, stack = (r + [4, 0, 0][len(r):])[:3]
            printed(lambda u, v, p=p: fo3(u, v, p["d"], p["g"]), x, y, t, cap * PLACES["S"], mat,
                    "lbl_" + p["part"], rot, stack * PLACES["S"])


def on_button(node, at, x, y, t, cap, mat, stack=0.0):
    """Words on the face of a button or handle: a part of it, so they move with it."""
    bpy.context.view_layer.update()
    printed(at, x, y, t, cap, mat, node + "_print", stack=stack, tol=0.04)
    REG[node]["parts"].append(node + "_print")


def lens_print(node, words, cap, mats, m, unlit=True):
    """The words on the lens of lamp `node` (frame `m`): black, read on the lit lens, and over them the same words white
    while the lamp is dark (key `<key>_unlit`, cockpit3d.gd); each its own part, riding on the lens. `unlit` false: a pale lens, the black words alone."""
    bpy.context.view_layer.update()
    for name, mat, off in ((f"print_{node}", mats.bow_black, 0.0002),
                           (f"unlit_{node}", mats.lens["print"], 0.0005))[:1 + unlit]:
        o = printed(lambda x, y: m @ Matrix.Translation((x, -y, 0.006)), 0, 0, words, cap, mat, name, off=off)
        RIDES[name] = node
        if name.startswith("print_"):
            PRINTS[name] = o
        else:
            LAMPS[name] = (o, LAMPS[node][1] + "_unlit", "print")


def hud_panel(mats):
    """The HUD control panel (TO 1F-15E-1 Fig 1-21, pp. 1-68, 1-69) on build.py's hud_panel_face. The rows and the
    buttons' size from FO-3, the places across from P1, which shows the toggles 9 and 15 page px right of FO-3's."""
    def at(x, y):
        return fo3(x, y, 0.026, "U")

    def text(x, y, t, size=0.0034, mat=None, name="lbl_hud"):
        return legend(at, x, y, t, size, mat or mats.label, name)

    for x, y, t in ((474, 771, "BRT"), (460, 794, "OFF"), (497, 774.5, "NORM"), (497, 782, "REJ 1"), (497, 789.5, "REJ 2"),
                    (531, 775.5, "S"), (531, 782, "Y"), (531, 788.5, "M"), (546.5, 774.5, "DAY"), (546.5, 782, "AUTO"),
                    (546.5, 789.5, "NIGHT"), (574, 766, "HUD"), (590, 780, "BIT"), (605.5, 775.5, "V"), (605.5, 782, "I"),
                    (605.5, 788.5, "D"), (613, 796, "MIN"), (621, 771, "BRT"), (656.8, 771, "CONT"), (645, 794, "OFF")):
        text(x, y, t)
    # The three knobs (build.py's 5, 8, 9), their index up as drawn: BRT's OFF 120 deg left of it, VID BRT's middle
    # step up (its usual place), VID CONT's full up and its OFF as BRT's (the angles inferred: Fig 1-21 prints OFF and
    # MIN at the lower left).
    for node, k, x, prop, top, deg in (("HUD_BRT", 5, 474, "f15i/hud/brt", 1, 120.0),
                                       ("HUD_VID_BRT", 8, 621, "f15i/hud/vid-brt", 4, 50.0),
                                       ("HUD_VID_CONT", 9, 656.8, "f15i/hud/vid-cont", 3, 40.0)):
        rest = 2.0 if node == "HUD_VID_BRT" else float(top)
        m = at(x, 782)
        f35.reg(node, [f"knob{k}_{p}" for p in ("skirt", "body", "cap", "index")], m @ Vector((0, 0, 0)),
                [{"centre": [0, 0, 0], "axis": f35.gltf(m.to_3x3() @ Vector((0, 0, 1))), "factor": -deg,
                  "offset": deg * rest}],
                {"prop": prop, "mode": "cycle", "min": 0.0, "max": float(top), "step": 1.0, "wrap": True,
                 "modelled": rest})
    # The two toggles, bright metal bats in a pale ring (P1): SYM (2 NORM, 1 REJ 1, 0 REJ 2), DAY / AUTO / NIGHT.
    for node, x in (("HUD_SYM", 516.5), ("HUD_DAY", 565.5)):
        m = at(x, 782)
        f35.placed(m, lambda: (kit.cyl(f"m_{node}_ring", (0, 0, 0.0008), 0.0066, 0.0016, mats.hud_mount, rot=(0, 0, 0),
                                       verts=24),
                               kit.cyl(f"m_{node}_well", (0, 0, 0.0010), 0.0052, 0.0016, mats.dial, rot=(0, 0, 0),
                                       verts=24)))
        f35.put_toggle(node, m, mats, "f15i/hud/sym", lo=0.0, hi=2.0, length=0.0095, nut=0.0032)
    # DAY / AUTO / NIGHT is the sim's one switch (Settings.hud_brt_switch: 0 DAY, up, 1, 2 NIGHT), as the F-16's
    # HUD_MODE: its property and its table row, no control of the model's own.
    f35.REG["HUD_DAY"]["control"] = None
    f35.REG["HUD_DAY"]["anim"][0].update(prop="f16/avionics/hud-brt-switch", factor=f35.TOGGLE_DEG / 2, offset=0.0)
    # The test pushbutton over the BIT indicator: a black ball, its white face shown with the HUD failed.
    f35.put_push("HUD_TEST", at(590, 769.5), mats, "f15i/hud/test", w=0.0068, mat=mats.hat, round_=True, h=0.003)
    m = at(590, 791)
    f35.placed(m, lambda: (kit.cyl("m_hud_bit_rim", (0, 0, 0.0008), 0.0042, 0.0016, mats.hud_mount, rot=(0, 0, 0),
                                   verts=20),
                           kit.cyl("m_hud_bit", (0, 0, 0.0011), 0.0032, 0.0016, mats.dial, rot=(0, 0, 0), verts=20)))
    f35.placed(m, lambda: LAMPS.update(hud_bit_white=(kit.cyl("hud_bit_white", (0, 0, 0.0020), 0.0031, 0.0006,
                                                              mats.lens["bit"], rot=(0, 0, 0), verts=20), "hud_bit",
                                                      "bit")))
    # The four master mode buttons, each legend printed over it and lit on it while its mode is on.
    for k, t in (("aa", "A/A"), ("ag", "A/G"), ("nav", "NAV"), ("inst", "INST")):
        x = {"aa": 513.8, "ag": 547.7, "nav": 581.8, "inst": 616.0}[k]
        node, m = "HUD_" + k.upper(), at(x, 814.5)
        f35.placed(m, lambda: kit.box("m_" + node, (0, 0, 0.0014), (0.0205, 0.0095, 0.0028), mats.dial, bevel=0.0006))
        text(x, 805, t)
        f35.placed(m, lambda: kit.box("c_" + node, (0, 0, 0.0033), (0.0180, 0.0072, 0.0044), mats.hat, bevel=0.0008))
        bpy.context.view_layer.update()
        f35.put_push(node, m, mats, "f15i/hud/mode-" + k, travel=0.002, parts=["c_" + node])
        LAMPS["lamp_mode_" + k] = (text(x, 814.5, t, 0.0042, mats.lens["mode"], "lamp_mode_" + k), "mode_" + k, "mode")
        RIDES["lamp_mode_" + k] = node


def band(o, mat, nrm, offsets, width, ymax=None, face=None):
    """Paints `o` with `mat` in bands `width` wide across it, square to the local direction `nrm` at `offsets` (its
    faces cut along the bands' edges): the hazard stripes of a handle. With `ymax`, only below that local height; with
    `face`, only on faces whose normal is within 60 degrees of that local direction. Other faces keep their material
    (a second call adds bands)."""
    if mat.name not in o.data.materials:
        o.data.materials.append(mat)
    k = o.data.materials.find(mat.name)
    vs = [v.co for v in o.data.vertices]
    offsets = [c + nrm.dot((Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2) for c in offsets]  # about its centre
    for c in offsets:
        for d in (c - width / 2, c + width / 2):
            kit.bisect([o], lambda _p: True, nrm * d, nrm)
    if ymax is not None:
        kit.bisect([o], lambda _p: True, Vector((0, ymax, 0)), Vector((0, 1, 0)))
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for f in bm.faces:
        t = f.calc_center_median().dot(nrm)
        if (any(abs(t - c) < width / 2 for c in offsets) and (ymax is None or f.calc_center_median().y < ymax)
                and (face is None or f.normal.dot(face) > 0.5)):
            f.material_index = k
    bm.to_mesh(o.data)
    bm.free()


def cast_rows(name, fname, band_mats, key="rows"):
    """A surface from rows of P1's pixels cast through its camera onto the shell (tools/f15i/<fname>, its `key`), a quad
    between each two neighbours of two rows; the band between rows j and j + 1 takes band_mats[j] (zero-height quads
    left out)."""
    rows = json.load(open(os.path.join(HERE, fname)))[key]
    n = len(rows[0])
    verts = [p for row in rows for p in row]
    faces, mat_ix = [], []
    for j in range(len(rows) - 1):
        for i in range(n - 1):
            if rows[j][i] == rows[j + 1][i] and rows[j][i + 1] == rows[j + 1][i + 1]:
                continue
            faces.append([j * n + i, j * n + i + 1, (j + 1) * n + i + 1, (j + 1) * n + i][::-1])  # toward the seat
            mat_ix.append(min(j, len(band_mats) - 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for mt in band_mats:
        me.materials.append(mt)
    for f, k in zip(me.polygons, mat_ix):
        f.material_index = k
    bm = bmesh.new()  # each paint an island of its own in the atlas: their border the mesh's, not a stair of texels
    bm.from_mesh(me)
    bmesh.ops.split_edges(bm, edges=[e for e in bm.edges if len({f.material_index for f in e.link_faces}) > 1])
    bm.to_mesh(me)
    bm.free()
    kit.scene().collection.objects.link(bpy.data.objects.new(name, me))


# The caution lights panel's legends top down, (left, right) per window row (the DCS F-15E manual's 2 x 10 panel,
# second-hand: TO 1F-15E-1 p. 3-45 gives the set, no places); P1's frame cuts the panel after the seventh row.
CAUTION_ROWS = [("cm_program", "cm_minimum"), ("cm_chaff", "cm_flare"), ("jet_emer_bst_on", "jet_bst_sys_mal"),
                ("nuclear", "jet_fuel_low"), ("jet_l_gen", "jet_r_gen"), ("jet_engine", "jet_flt_contr"),
                ("jet_hyd", "av_bit")]
CAUTION_WORDS = [("PROGRAM", "MINIMUM"), ("CHAFF", "FLARE"), ("EMER|BST ON", "BST SYS|MAL"), ("NUCLEAR", "FUEL|LOW"),
                 ("L GEN", "R GEN"), ("ENGINE", "FLT|CONTR"), ("HYD", "AV BIT")]  # (FO-3)


def caution_lenses(mats):
    """The caution lights panel's lamps: a lens over each dark window of caution_r (its screen bands j = 2, 4, ..., 14
    between rows j and j + 1, left and right of the divider), 1 mm toward the eye."""
    d = json.load(open(os.path.join(HERE, "wall_r.json")))
    rows, div = [[Vector(p) for p in r] for r in d["caution"]], [[Vector(p) for p in e] for e in d["divider"]]

    def at(row, s):  # the row's point at fractional index s
        i = min(int(s), len(row) - 2)
        return row[i].lerp(row[i + 1], s - i)

    def split(row, side):  # the fractional index nearest the divider's edge at the row's height
        t = (row[len(row) // 2].z - div[0][side].z) / (div[1][side].z - div[0][side].z)
        c = div[0][side].lerp(div[1][side], t)
        return min((k / 20.0 for k in range(20 * (len(row) - 1) + 1)), key=lambda s: (at(row, s) - c).length)

    for r, keys in enumerate(CAUTION_ROWS):
        j = 2 + 2 * r
        for side, key in enumerate(keys):
            ends = [(0.0, split(rw, 0)) if side == 0 else (split(rw, 1), len(rw) - 1.0) for rw in rows[j:j + 2]]
            pts = [at(rw, a + (b - a) * u / 4) for rw, (a, b) in zip(rows[j:j + 2], ends) for u in range(5)]
            pts = [p * (1 - 0.001 / p.length) for p in pts]
            mid, wide = pts[2].lerp(pts[7], 0.5), pts[4] - pts[0]
            me = bpy.data.meshes.new(f"caution_{r}_{side}_lens")
            me.from_pydata(pts, [], [(i, i + 5, i + 6, i + 1) for i in range(4)])
            me.materials.append(mats.lens["caution_dark"])
            o = bpy.data.objects.new(me.name, me)
            kit.scene().collection.objects.link(o)
            LAMPS[f"caution_{r}_{side}"] = (o, key, "caution_dark")
            words = CAUTION_WORDS[r][side]
            high = min((0.3 if "|" in words else 0.36) * (pts[2] - pts[7]).length, 0.85 * wide.length / (0.9 * max(map(len, words.split("|")))))
            bpy.context.view_layer.update()
            name = f"print_caution_{r}_{side}"
            PRINTS[name] = kit.text_decal(name, words.replace("|", "\n"), mats.bow_black, mid * 0.9, mid, high / CAP_H, wide,
                                          off=0.0003, curve=3, line=1.25 * high)
            RIDES[name] = f"caution_{r}_{side}"


def sill_wall(mats):
    """The mid grey wall left of the main panel (tools/f15i/sill_wall.json: rows of P1's pixels across its polygon cast
    onto the shell); and the left sill's front: P1's sill runs level at its y 400 from x 46 out to the frame's edge with
    a pale lip, where the shell's edge drops away (sill_cap.json: that edge and the lip cut at the shell's edge's
    distance ahead, so the cap stands on the shell's sill, 4 mm proud)."""
    cast_rows("sill_wall", "sill_wall.json", [mats.sill_plate])
    cast_rows("sill_cap", "sill_cap.json", [mats.sill_lip, mats.sill_dark])
    # Right of the main panel, under the right sill, P1 shows a mid grey wall with the caution lights panel (FO-3 item
    # 34) in it: near black (P1 18 / 17 / 15), two columns of unlit lamp windows (dark glass) in rows; right of it a
    # dark brown box. The shell is black there (wall_r.json: P1's polygons cast onto the shell as above, the wall and
    # the box 4 mm proud of it, the panel 8 mm).
    cast_rows("wall_r", "wall_r.json", [mats.wall_r], "wall")
    cast_rows("caution_r", "wall_r.json", [mats.hatg] + [mats.hatg, mats.screen] * 8, "caution")
    cast_rows("caution_r_div", "wall_r.json", [mats.panel], "divider")
    caution_lenses(mats)
    cast_rows("box_r", "wall_r.json", [mats.box_r], "box")


def adi(m, r, mats, case=True):
    """The standby attitude indicator (item 22): its case and a ball, grey sky over black earth with a white horizon,
    turned by the roll (about the view) and the pitch (about its lateral axis)."""
    if case:
        gauge("ADI_case", m, r, mats, needle=False, ticks=0)
    # A ball larger than the dial (1.4 r), its centre 1.19 r behind the case's face: it stands 6 mm proud and fills the
    # bezel's window (radius 0.74 r: build.py FG_DECALS "22", inside the photo's roll scale), so from the seat (30 deg
    # over the face) the horizon sits near the window's middle as in P1. At 0.95 r and 0.6 r behind, a dome 8 mm proud,
    # the seat saw its top: all sky. The pitch moves the horizon 1.4 times the real ball's (inferred).
    R = r * 1.4
    c = m @ Vector((0, 0, -r * 1.19))  # sunk into the case: only its front cap shows through the dial's window (P1)
    parts = []
    for name, mat, z0 in (("ADIm_sky", mats.sky, 1), ("ADIm_earth", mats.earth, -1)):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=R, location=(0, 0, 0))
        o = bpy.context.active_object
        o.name = name
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0),
                               plane_no=(0, 0, -z0), clear_outer=True)  # clear_outer drops the normal's side
        bm.to_mesh(o.data)
        bm.free()
        o.data.materials.append(mat)
        bpy.ops.object.shade_smooth()
        parts.append(o)
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=0.0008, location=(0, 0, 0))
    hz = bpy.context.active_object
    hz.name = "ADIm_horizon"
    hz.data.materials.append(mats.needle)
    parts.append(hz)
    # The ball's z up is the face's up, its x right: placed at the dial's centre with the face's turn.
    rot = m.to_3x3().to_4x4() @ Matrix.Rotation(math.radians(-90), 4, 'X')
    for o in parts:
        o.matrix_world = Matrix.Translation(c) @ rot @ o.matrix_world
    kit.box("ADI_wings", tuple(m @ Vector((0, 0, 0.016))), (r * 1.1, 0.0016, 0.0016), mats.needle, bevel=0)
    f35.placed(m, lambda: kit.box("ADI_wings_dot", (0, 0, 0.0165), (0.003, 0.003, 0.0016), mats.needle, bevel=0))
    anim("ADI_ball", parts, c,
         [{"prop": "f15/standby/roll-deg", "centre": [0, 0, 0], "axis": face_axis(m, (0, 0, -1)), "factor": 1.0,
           "offset": 0.0},
          {"prop": "f15/standby/pitch-deg", "centre": [0, 0, 0], "axis": face_axis(m, (1, 0, 0)), "factor": 1.0,
           "offset": 0.0}])


# --- the glareshield, the HUD, the canopy's bow and rails ----------------------------------------------------------

def canopy(mats):
    """The windscreen's aft arch (fixed) and the canopy's front frame with FO-3's bow items and the photos' mirrors and
    grips (bow_items: on the canopy, cockpit3d.gd): arch.py. The canopy and its rails are FlightGear's (setup's
    cockpit_fg.glb: raam.rs cockpit). And the HUD's camera and mount fittings."""
    def lamp_on_bow(node, o, key, colour):
        LAMPS[node] = (o, key, colour)
        RIDES[node] = "bow_items"

    arch.build(mats, f35.placed, anim, f35.gltf, lamp_on_bow)
    # The HUD camera on the combiner's foot, on the jet's centre line (P1 (734-776, 330-364) of 1420 x 950, cast through
    # its camera onto the foot): a dark box 3 cm wide, its pale grey dome on top (fixed: not on the canopy).
    kit.box("hud_camera", (0.0, 0.665, -0.104), (0.030, 0.020, 0.022), mats.hood, bevel=0.002)
    kit.cyl("hud_camera_top", (0.0, 0.667, -0.093), 0.011, 0.016, mats.gear_knob, verts=24)
    # The HUD's mount fittings, pale metal, each side of its lower bar down to the coaming (P1 of 1420 x 950, cast
    # through its camera 0.632 m ahead, just in front of the coaming): left a bent arm (553, 352) - (565, 370) -
    # (575, 398); right an upright loop about (941, 380), 10 x 11 mm, on a stem down to (941, 402) (P1's loop 17 x 15 px,
    # its top at y 372; 19 mm read 32 px from 363, review 32).
    disc = [(0.003 * math.cos(a * math.pi / 4), 0.003 * math.sin(a * math.pi / 4)) for a in range(8)]
    # left: P1's bracket ~20 px wide (13 mm), a flat bar 4 mm thick
    kit.sweep("hud_mount_l", mats.hud_mount_l, [(u * 2.2, v * 0.8) for u, v in disc],
              [(-0.1454, 0.632, -0.0962), (-0.1400, 0.632, -0.1040), (-0.1375, 0.632, -0.1089),
               (-0.1340, 0.632, -0.1190), (-0.1313, 0.632, -0.1291)], ref=(0, 1, 0))
    kit.sweep("hud_mount_r", mats.hud_mount, [(u * 0.6, v * 0.6) for u, v in disc],
              [(0.1264 + 0.0048 * math.sin(a * math.pi / 8), 0.632, -0.1160 + 0.0055 * math.cos(a * math.pi / 8))
               for a in range(17)], ref=(0, 1, 0))
    kit.sweep("hud_mount_r_stem", mats.hud_mount, [(u * 0.6, v * 0.6) for u, v in disc],
              [(0.1264, 0.632, -0.1218), (0.1276, 0.632, -0.1313)], ref=(0, 1, 0))


# --- the consoles (tools/f15i/panel/consoles.json: TO 1F-15E-1's console pages traced) ---------------------------
# Both consoles are the TO's face-on drawings (FO-2 the left, the right console's page) at their pixels: each panel a
# slab CONSOLE_D proud of the deck, its face console_tex.png (panel/consoles.py: the drawing in the panel grey, its
# legends white), every control the drawing shows built at its pixel. CS m a page pixel (FO-3's measured 0.85 mm;
# inferred: the foldout's pages one scale); the inboard edges CONSOLE_IN off the centre line, the forward ends at
# CONSOLE_FWD (the knee panels' foot, as before).
CONSOLES = json.load(open(os.path.join(PANEL_DIR, "consoles.json")))
CS = CONSOLES["scale"]
CONSOLE_IN, CONSOLE_FWD, CONSOLE_D = 0.245, 0.52, 0.004
CONSOLE_TEX = os.path.join(PANEL_DIR, "console_tex.png")


def cpx(side, px, py):
    """Console `side`'s page pixel as (x, y) about the eye."""
    S = CONSOLES[side]
    s = -1 if side == "left" else 1
    return (s * CONSOLE_IN + (px - S["inner_px"]) * CS, CONSOLE_FWD - (py - S["fwd_py"]) * CS)


def cpage(side, px, py, d=0.0):
    """The frame on console `side`'s panel face at page pixel (px, py), `d` m above it: x right, y forward, z up."""
    return Matrix.Translation((*cpx(side, px, py), CZ + CONSOLE_D + d))


SLAB_BEVEL = 0.0012


def _slab(name, side, pts, h0, h1, top, wall, to3d=None, uv=True):
    """A prism over the page polygon `pts` (console `side`'s pixels) between heights h0 and h1 along its normal, its
    outer face `top` (UVs into console_tex.png at the page pixels), its walls `wall`; `to3d(px, py, h)` places a page
    pixel (by default on the deck: h the height z)."""
    import bmesh
    S = CONSOLES[side]
    to3d = to3d or (lambda px, py, h: (*cpx(side, px, py), h))
    x0, y0 = S["crop"][:2]
    widths = [CONSOLES[k]["crop"][2] - CONSOLES[k]["crop"][0] for k in ("left", "right")]
    off = 0 if side == "left" else widths[0]
    W, H = sum(widths), max(CONSOLES[k]["crop"][3] - CONSOLES[k]["crop"][1] for k in ("left", "right"))
    bm = bmesh.new()
    lo = [bm.verts.new(to3d(px, py, h0)) for px, py in pts]
    hi = [bm.verts.new(to3d(px, py, h1)) for px, py in pts]
    page = {v: p for vs in (lo, hi) for v, p in zip(vs, pts)}
    bm.faces.new(hi).material_index = 0
    n = len(pts)
    for i in range(n):
        bm.faces.new((lo[i], lo[(i + 1) % n], hi[(i + 1) % n], hi[i])).material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    ul = bm.loops.layers.uv.new("UVMap")  # (the name every part uses: one layer after the join)
    for face in bm.faces:
        for lp in face.loops:
            px, py = page[lp.vert]
            lp[ul].uv = ((off + px - x0) / W, 1 - (py - y0) / H) if uv else (0, 0)
    # The top's edges rounded (a panel's machined edge; flat slabs read as paper): their UVs interpolated
    rim = [e for e in bm.edges if all(v in hi for v in e.verts)]
    bmesh.ops.bevel(bm, geom=rim, offset=min(SLAB_BEVEL, abs(h1 - h0) / 3), segments=2, affect="EDGES",
                    profile=0.5)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(top)
    me.materials.append(wall)
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    return o


# The wall items (consoles.json "wall"): drawn folded out beside the console, so on the wall the drawing's x away from
# the console's outer edge is height above the deck (inferred from the fold); their housings stand WALL_D out from
# the wall at WALL_X off the centre line, their faces toward the seat.
# WALL_Z0: their foot above the deck, clear of the console's controls by its outer edge (at 0.012 the IFF ANT SEL and
# EWWS housings came down over TEWS, UHF ANT and MODE; the shell's wall leans in over that strip, so they cannot go
# further out: its inner face is at |x| 0.531 at the deck, 0.519 5 cm up).
WALL_X, WALL_D, WALL_Z0 = 0.553, 0.035, 0.024
# The items the shell's ribs stand in front of there stand further out, clear of them, so their legends and switches
# show (by the item's middle page row: VMAX, NCTR ENABLE, SEAT ADJUST, ARMAMENT SAFETY OVERRIDE; inferred).
WALL_DS = {538.0: 0.067, 598.5: 0.045, 772.0: 0.067, 1242.5: 0.042}
WALL_ZS = {772.0: 0.046}  # SEAT ADJUST's foot: higher, so TEWS under it shows from the seat (inferred)


def _wall_edge(side, py):
    """The console's outer edge (page px) at page row py: the wall's foot."""
    S = CONSOLES[side]
    xs = [x for (x, y), (x2, y2) in zip(S["outline"], S["outline"][1:] + S["outline"][:1])
          if x == x2 and min(y, y2) <= py <= max(y, y2)]
    return min(xs) if side == "left" else max(xs)


def wall3d(side, py_ref):
    s = -1 if side == "left" else 1
    edge = _wall_edge(side, py_ref)
    return lambda px, py, h: (s * (WALL_X - h), cpx(side, px, py)[1], CZ + WALL_ZS.get(py_ref, WALL_Z0) + abs(px - edge) * CS)


def wpage(side, px, py, py_ref, d=0.0):
    """The frame on a wall item's face at page pixel (px, py): x forward, y up, z out of the wall (toward the seat)."""
    s = -1 if side == "left" else 1
    p = Vector(wall3d(side, py_ref)(px, py, WALL_DS.get(py_ref, WALL_D) + d))
    lz, ly = Vector((-s, 0, 0)), Vector((0, 0, 1))
    return Matrix.Translation(p) @ Matrix((ly.cross(lz), ly, lz)).transposed().to_4x4()


def _inset(s, k=1.0):
    """A panel's outline (page px) drawn k px in from its edges: the seams between the slabs."""
    if "rect" in s:
        x0, y0, x1, y1 = s["rect"]
        return [(x0 + k, y0 + k), (x1 - k, y0 + k), (x1 - k, y1 - k), (x0 + k, y1 - k)]
    P = s["poly"]
    cx, cy = sum(p[0] for p in P) / len(P), sum(p[1] for p in P) / len(P)
    return [(cx + (x - cx) * 0.99, cy + (y - cy) * 0.99) for x, y in P]


HOUSING_H = 0.014  # the AERP connector block's height (inferred)


def _part(kind, n, m, mats, r=0, turn=0, reach=0.75):
    """A control the drawing shows and the sim does not work, at frame `m`: its kind as consoles.json's; a dial's needle
    stands `turn` degrees clockwise of up, `reach` of its radius long."""
    if kind in "tTg":
        f35.placed(m, lambda: f35.toggle(n, 0, 0, mats, z0=0.0, length=0.010, lean=0 if kind == "T" else 20,
                                         guard=mats.red if kind == "g" else None))  # T: 3-position, at its centre
    elif kind == "L":  # a lever standing in its slot
        f35.placed(m, lambda: (kit.box(n + "_slot", (0, 0, 0.0005), (0.008, 0.026, 0.001), mats.seal, bevel=0),
                               kit.box(n, (0, 0.004, 0.007), (0.005, 0.006, 0.014), mats.metal, bevel=0.0015)))
    elif kind in "kK":
        rr = 0.0075 if kind == "K" else 0.0055
        f35.placed(m, lambda: f35.rotary_knob(n, mats, rr, 0.009, mats.knob, ribs=8 if kind == "K" else 0))
    elif kind == "b":
        f35.placed(m, lambda: (kit.cyl(n + "_bz", (0, 0, 0.0015), 0.0068, 0.003, mats.bezel, rot=(0, 0, 0), verts=20),
                               kit.cyl(n, (0, 0, 0.004), 0.0052, 0.004, mats.hat, rot=(0, 0, 0), verts=20)))
    elif kind == "B":
        f35.placed(m, lambda: (kit.box(n + "_bz", (0, 0, 0.002), (0.019, 0.019, 0.004), mats.bezel, bevel=0.001),
                               kit.box(n, (0, 0, 0.0055), (0.015, 0.015, 0.004), mats.hat, bevel=0.001)))
    elif kind == "w":
        f35.placed(m, lambda: kit.box(n, (0, 0, 0.0015), (0.017, 0.009, 0.003), mats.lens_cluster, bevel=0.0008))
    elif kind == "r":
        f35.placed(m, lambda: kit.cyl(n, (0, 0, 0.002), 0.0052, 0.004, mats.lens_cluster, rot=(0, 0, 0), verts=16))
    elif kind == "d":  # a dial: the face is the texture's; its rim and needle
        rm = r * CS
        f35.placed(m, lambda: (kit.cyl(n + "_rim", (0, 0, 0.002), rm + 0.002, 0.004, mats.bezel, rot=(0, 0, 0),
                                       verts=32),
                               kit.cyl(n + "_glass", (0, 0, 0.0042), rm, 0.0004, mats.dial, rot=(0, 0, 0), verts=32)))
        f35.placed(m @ Matrix.Rotation(math.radians(-turn), 4, "Z"),
                   lambda: kit.box(n + "_n", (0, rm * (reach / 2 - 0.025), 0.0048), (0.0012, rm * reach, 0.0004),
                                   mats.needle, bevel=0))
        if n == "lox_needle":  # the liquid oxygen gauge: 0 at the left, 10 l at the right (LOX_SCALE)
            anim(n, [bpy.data.objects[n + "_n"]], m @ Vector((0, 0, 0.0048)),
                 [{"prop": "f16/cockpit/oxygen-liters-output", "centre": [0, 0, 0], "axis": face_axis(m, (0, 0, -1)),
                   "factor": 18.0, "offset": -90.0}])
    elif kind == "X":  # a raised housing (the AERP's connector block), `r` its page size (w, h)
        f35.placed(m, lambda: kit.box(n, (0, 0, HOUSING_H / 2), (r[0] * CS, r[1] * CS, HOUSING_H), mats.housing,
                                      bevel=0.003))
    elif kind == "U":  # the utility light: a lamp body lying fore and aft on its clip, its lens aft
        f35.placed(m, lambda: (kit.box(n + "_clip", (0, 0, 0.004), (0.020, 0.016, 0.008), mats.bezel, bevel=0.002),
                               kit.cyl(n, (0, 0, 0.022), 0.016, 0.070, mats.housing, rot=(90, 0, 0), verts=20),
                               kit.cyl(n + "_lens", (0, -0.036, 0.022), 0.013, 0.003, mats.lens_cluster,
                                       rot=(90, 0, 0), verts=20)))
    elif kind == "F":  # a hose stowage fitting
        f35.placed(m, lambda: kit.cyl(n, (0, 0, 0.006), 0.009, 0.012, mats.alu, rot=(0, 0, 0), verts=16))
    elif kind == "V":  # the anti-g valve's square fitting with its hose port
        f35.placed(m, lambda: (kit.box(n, (0, 0, 0.006), (0.028, 0.028, 0.012), mats.bezel, bevel=0.003),
                               kit.cyl(n + "_port", (0, 0, 0.013), 0.009, 0.004, mats.alu, rot=(0, 0, 0), verts=20)))


# The controls the sim works through _wired's own props and modes; every other named control is _control's.
WIRED = {"ANTI_ICE_ENG", "ANTI_ICE_PITOT", "ANTI_ICE_WSHLD", "ANTI_SKID", "CAS_PITCH", "CAS_ROLL", "CAS_YAW",
         "EMER_GEN", "ENG_CONTR_L", "ENG_CONTR_R", "ENG_MASTER_L", "ENG_MASTER_R", "EXT_LIGHTS", "FLAP", "FUEL_CFT",
         "FUEL_EXT_CTR", "FUEL_EXT_WING", "GEN_L", "GEN_R", "INS", "JFS", "JTIDS", "LAND_TAXI", "LT_CONSOLE",
         "LT_FLOOD", "LT_INST", "LT_TEST", "NAV_FLIR", "NAV_FLIR_GAIN", "OXY_SUPPLY", "RADAR", "RDR_ALT", "SLIPWAY",
         "TEWS_VOL", "TF_COUPLE", "TF_RADAR", "TO_TRIM", "lamp_jfs_ready_0", "lamp_to_trim_0", "lamp_m4_reply_0",
         "lamp_vtrs_rec_0", "lamp_vtrs_eot_0", "SYNC_METER", "TEWS_LAUNCH_VOL", "RIC_WPN", "RIC_TACAN"}
# The console's caution lamps of the sim's own (node -> lamp key, lens, w, h).
CONSOLE_LAMPS = {"lamp_jfs_ready_0": ("jfs_run", "ready", 0.010, 0.010),
                 "lamp_to_trim_0": ("to_trim_light", "ready", 0.010, 0.010),
                 "lamp_m4_reply_0": ("m4_reply", "ready", 0.017, 0.009),
                 "lamp_vtrs_rec_0": ("vtrs_rec", "ready", 0.015, 0.015),
                 "lamp_vtrs_eot_0": ("vtrs_eot", "caution", 0.017, 0.009)}


def _latching(node):
    """A handle that stays where a click puts it (a push handle returns when let go)."""
    c = f35.REG[node]["control"]
    f35.REG[node]["control"] = {"prop": c["prop"], "mode": "cycle", "min": 0.0, "max": 1.0, "step": 1.0, "wrap": True,
                                "modelled": 0.0}


# Where a light's or a handle's control stands when the flight starts, where the drawing's kind would differ.
MODELLED = {"LT_FORMATION": 0.0, "LT_CHART": 0.0, "LT_TAIL_FLOOD": 0.0, "LT_DISPLAY": 1.0}


def _wired(node, m, mats):
    """The controls the sim works or moves (their props, modes and commands as before the rebuild; their legends are
    the texture's)."""
    t, rot, push = f35.put_toggle, f35.put_rotary, f35.put_push
    if node.startswith("CAS_"):
        t(node, m, mats, f"f15i/cas/{node[4:].lower()}", modelled=1.0, length=0.011)
    elif node == "TO_TRIM":
        push(node, m, mats, "f15i/cas/to-trim", w=0.010, round_=True)
    elif node == "LAND_TAXI":  # the exterior lights' shared properties (cockpit3d.gd LAND_TAXI, LIGHTS_MASTER)
        t(node, m, mats, "f35i/lights/land-taxi", lo=0.0, hi=2.0, modelled=0.0, length=0.011)
    elif node == "EXT_LIGHTS":
        # OFF, 1-5, BRT, FLASH (TO p. 1-137)
        rot(node, m, mats, "f35i/lights/master", ("",) * 8, deg=36.0, modelled=0.0, r=0.0055)
    elif node == "INS":  # the sim's INS alignment (command 214)
        rot(node, m, mats, "f15i/sensor/ins", ("",) * 6, deg=36.0, modelled=0.0, r=0.0075, ribs=8)
    elif node == "RADAR":  # the radar's power (OFF / on), as the F-16's switches: between the drawing's OFF and ON
        # ticks (STBY between, EMERG past ON: TO Fig 1-44)
        rot(node, m, mats, "f15i/sensor/radar", ("", ""), deg=85.0, modelled=0.0, r=0.0075, ribs=8)
    elif node == "JTIDS":  # OFF, POLL, NORM, SIL, HOLD on the drawing's ticks (Fig 1-44: OFF 35 deg left of POLL, the
        # rest about 34 deg apart): it moves; the sim's data link is not on this jet
        rot(node, m @ Matrix.Rotation(math.radians(-33.0), 4, "Z"), mats, "f15i/sensor/jtids", ("",) * 5, deg=34.0,
            modelled=0.0, r=0.0075, ribs=8)
    elif node in ("TF_RADAR", "NAV_FLIR"):  # OFF, STBY, ON (Fig 1-44): the navigation pod's (nav_pod.gd)
        t(node, m, mats, f"f15i/sensor/{node.lower()}", hi=2.0, modelled=0.0, length=0.010)
    elif node == "RDR_ALT":  # OFF, ON, OVERRIDE bottom to top (TO Fig 1-44): the system rdr_alt15
        t(node, m, mats, "f15i/sensor/rdr_alt", hi=2.0, modelled=0.0, length=0.010)
    elif node == "TF_COUPLE":  # the CAS panel's: terrain following coupled (nav_pod.gd TF_COUPLE)
        t(node, m, mats, "f15i/cas/tf_couple", modelled=0.0, length=0.011)
    elif node == "TEWS_VOL":  # the intercom panel's TEWS volume: the threat warning's tones (system threat_vol)
        rot(node, m, mats, "f15i/comm/tews", (), slide=True, **dual_inner(mats))
    elif node == "NAV_FLIR_GAIN":  # the navigation FLIR's gain (nav_pod.gd GAINS, cockpit3d_controls.gd nav_flir_gain)
        rot(node, m, mats, "f15i/sensor/nav_flir_gain", (), slide=True, r=0.0075, h=0.009, ribs=8)
    elif node.startswith("FUEL_"):  # STOP REFUEL, NORM, STOP TRANS bottom to top (FO-2)
        t(node, m, mats, f"f15i/fuel/{node.lower()[5:]}", hi=2.0, modelled=1.0, length=0.011)
    elif node == "FLAP":  # the flaps' key's (command 12; cockpit3d_controls.gd alt_flaps)
        t(node, m, mats, "f15i/flaps", modelled=0.0, length=0.011)
    elif node == "ANTI_SKID":  # TO p. 1-24: NORM, PULSER, OFF (moving only)
        t(node, m, mats, "f15i/anti-skid", lo=0.0, hi=2.0, modelled=2.0, length=0.011)
    elif node == "SLIPWAY":  # CLOSE, OPEN, ORIDE bottom to top (FO-2): the door (command 296), the flight model's ORIDE
        t(node, m, mats, "f15i/fuel/slipway", hi=2.0, modelled=0.0, length=0.017)
    elif node in ("TEWS_LAUNCH_VOL", "RIC_WPN", "RIC_TACAN"):  # a dual knob's outer ring, under its inner knob
        rot(node, m, mats, "f15i/comm/" + node.lower(), (), slide=True, r=0.0088, h=0.004, ribs=16, skirt=False)
    elif node == "SYNC_METER":  # the compass panel's sync meter: its needle ±5 deg of error over ±45 deg
        f35.placed(m, lambda: kit.cyl(node + "_face", (0, 0, 0.001), 0.0058, 0.002, mats.bezel, rot=(0, 0, 0),
                                      verts=20))
        parts = []
        f35.placed(m, lambda: parts.append(kit.box(node + "_needle", (0, 0.0022, 0.0024), (0.0009, 0.0046, 0.0006),
                                                   mats.needle, bevel=0)))
        anim(node, parts, m @ Vector((0, 0, 0.0024)),
             [{"prop": "f15i/compass/sync-meter", "centre": [0, 0, 0], "axis": face_axis(m, (0, 0, -1)),
               "factor": 9.0, "offset": 0.0}])
    elif node == "OXY_SUPPLY":
        t(node, m, mats, "f15i/oxy/supply", modelled=1.0, length=0.012)
    elif node in ("GEN_L", "GEN_R"):  # either is the sim's one main power (start.rs)
        t(node, m, mats, f"f15i/elec/gen-{node[-1].lower()}", modelled=1.0, length=0.011)
    elif node == "EMER_GEN":
        t(node, m, mats, "f15i/elec/emer-gen", lo=0.0, hi=2.0, modelled=1.0, length=0.011)
    elif node.startswith("ENG_CONTR_"):
        t(node, m, mats, f"f15i/engine/contr-{node[-1].lower()}", modelled=1.0, length=0.011)
    elif node == "JFS":  # the sim's starter step
        t(node, m, mats, "f16/engine/jfs-start-switch", modelled=1.0, length=0.011)
    elif node.startswith("ENG_MASTER_"):
        t(node, m, mats, f"f15i/engine/master-{node[-1].lower()}", modelled=1.0, guard=mats.guard_green, length=0.011)
    elif node in CONSOLE_LAMPS:
        key, colour, w, h = CONSOLE_LAMPS[node]
        lamp(node, m @ Matrix.Translation((0, 0, 0.002)), w, h, mats, key, colour)
    elif node in ("LT_CONSOLE", "LT_INST", "LT_FLOOD"):  # the dimmers (cockpit3d.gd F15_FLOOD, F15_LABELS)
        rot(node, m, mats, f"f15i/lights/{node[3:].lower()}", (), slide=True, r=0.0065)
    elif node == "LT_TEST":
        t(node, m, mats, "f15i/lights/test", modelled=0.0, rest=0.0, length=0.011)
    elif node.startswith("ANTI_ICE_"):
        t(node, m, mats, f"f15i/anti-ice/{node.lower()[9:]}", modelled=0.0, length=0.010)
    else:
        raise KeyError(node)


# The rest of the consoles' controls (consoles.json's names): each its own node that a click moves through its
# positions, as the drawing draws it (f15i_status.json says what each does in the sim). The knobs that turn without
# detents (volumes, dimmers, trims, latitude) slide; the others step through these positions, `deg` apart.
SLIDE_KNOBS = {"LT_FORMATION", "RIC_ICS", "RIC_ILS", "OXY_COMM_OXY", "OXY_COMM_COMM", "TEMP_KNOB",
               "LT_UFC", "LT_CHART", "LT_WARN_CAUT", "COMPASS_LAT", "AERP_KNOB",
               "BAZ_LT_CONSOLE_R", "BAZ_LT_AUX", "BAZ_LT_ENG"}
KNOB_STEPS = {"AIR_SOURCE": 4, "COMPASS_SLAVE": 3}
THREE_WAY = "T"  # consoles.json's 3-position toggle, drawn at its centre
# The 2-position kinds (t, g, L) of three positions on the real jet (TO section I), drawn at the centre too
THREE_POS = {"NUC_CONSENT", "RIC_CRYPTO", "RIC_MIC", "UHF_ANT", "IFF_MODE4", "IFF_M4_LIGHT", "SEAT_ADJUST",
             "IFF_ANT_SEL", "OXY_EMERG", "TEMP_MODE", "LT_TAIL_FLOOD"}
SPRING_CENTRE = {"SEAT_ADJUST"}  # held up or down, back to the centre when let go (TO section I)


# The switches that move across their panel's up: their lever's top position turned that many degrees counter-clockwise.
# FO-2 prints the ground power's ON left of AUTO and the tank transfer's L and R either side; the wall's four move along
# the jet (their OVERRIDE, OPEN, UPPER, ON forward).
TURN = {n: 90.0 for n in ("GND_PWR_1", "GND_PWR_2", "GND_PWR_3", "GND_PWR_4", "GND_PWR_CC", "GND_PWR_PACS", "GND_PWR_MPDP",
                          "CFT_EMERG_TRANS", "RUD_TRIM")} | {
    n: -90.0 for n in ("ARMT_SAFETY_ORIDE", "EMER_AR", "IFF_ANT_SEL", "NCTR_ENABLE")}


def dual_inner(mats):
    """A dual volume knob's inner knob, standing out of its outer ring."""
    return {"r": 0.0050, "h": 0.013, "mat": mats.hud_mount, "skirt": False}


def _control(node, kind, m, mats):
    """A console control by its consoles.json kind, its property f15i/console/<node>."""
    prop = "f15i/console/" + node.lower()
    m = m @ Matrix.Rotation(math.radians(TURN.get(node, 0.0)), 4, "Z")
    if node == "CFT_EMERG_TRANS":  # the system's 0 NORM, 1 L, 2 R: NORM at the centre, L and R to the sides
        f35.put_toggle(node, m, mats, prop, hi=2.0, modelled=0.0)
        a = f35.REG[node]["anim"][0]
        f35.REG[node]["anim"] = [{"centre": a["centre"], "axis": a["axis"],
                                  "table": [[0, f35.TOGGLE_DEG / 2], [1, 0], [2, f35.TOGGLE_DEG]]}]
    elif node == "ECS_FLOW":  # MIN, NORM, MAX bottom to top (the console's page)
        f35.put_toggle(node, m, mats, prop, modelled=0.5)
        f35.REG[node]["control"]["step"] = 0.5
    elif node == "RUD_TRIM":  # it leans by the trim set (0 full left, 1 full right)
        f35.put_toggle(node, m, mats, prop)
        f35.REG[node]["control"].update(mode="slide", step=0.05, wrap=False, modelled=0.5)
        f35.REG[node]["anim"][0].update(factor=f35.TOGGLE_DEG, offset=0.0)
    elif kind in "tTgL":
        three = kind == THREE_WAY or node in THREE_POS
        f35.put_toggle(node, m, mats, prop, hi=2.0 if three else 1.0, modelled=1.0 if three else 0.0,
                       guard=mats.red if kind == "g" else None, length=0.014 if kind == "L" else 0.010,
                       rest=1.0 if node in SPRING_CENTRE else None)
    elif kind in "kK":
        r = 0.0075 if kind == "K" else 0.0055
        if node in ("RIC_ICS", "RIC_ILS"):
            f35.put_rotary(node, m, mats, prop, (), slide=True, **dual_inner(mats))
        elif node in SLIDE_KNOBS:
            f35.put_rotary(node, m, mats, prop, (), slide=True, r=r, h=0.009, ribs=8 if kind == "K" else 0)
        else:
            f35.put_rotary(node, m, mats, prop, ("",) * KNOB_STEPS.get(node, 3), deg=30.0, r=r, h=0.009,
                           ribs=8 if kind == "K" else 0)
    elif kind in "bB":
        f35.put_push(node, m, mats, prop, w=0.0104 if kind == "b" else 0.015, round_=kind == "b")
    else:
        raise KeyError(node)


# The liquid oxygen gauge's scale (0 to 10 litres over its upper half): its centre and tick radius, page px.
LOX_SCALE = (309, 339.5, 27)
# The words on a console's light, by its consoles.json label (white on a dark lens, black on a pale cap).
LENS_WORDS = ("REPLY", "RCD", "EOT")


def console_print(side, mats, dial=False):
    """Console `side`'s printed legends (panel/console_legends.json) as text on its panels and wall items; `dial`: those
    on a gauge's face instead (printed once the gauge stands)."""
    walls = [(r, (r[1] + r[3]) / 2) for _, _, r in CONSOLES[side].get("wall", [])]
    for lg in json.load(open(os.path.join(PANEL_DIR, "console_legends.json")))["legends"]:
        if lg["side"] != side or bool(lg.get("dial")) != dial:
            continue
        x, y = lg["c"]
        # (over _part's gauge glass; on the rudder trim switch's pad)
        d = 0.0044 if dial else QUAD_PAD["RUD_TRIM"] if side == "left" and x > 1185 and 746 < y < 778 else 0.0
        ref = next((m for (x0, y0, x1, y1), m in walls if x0 <= x <= x1 and y0 <= y <= y1), None)
        printed(qpage if on_quad(side, x, y) else (lambda u, v: cpage(side, u, v, d)) if ref is None else (lambda u, v: wpage(side, u, v, ref)), x, y,
                lg["text"], lg["cap"] * CS, mats.bow_black if lg.get("ink") == "black" else mats.label, "lbl_console_" + side,
                lg.get("rot", 0), lg.get("stack", 0) * CS, off=LEGEND_D + 0.0003,
                reach=0.015)  # (under the wall items, WALL_Z0 over the deck)
    if dial and side == "right":
        d, (x, y, r) = 0.0044, LOX_SCALE
        for k in range(21):
            a = math.pi * k / 20
            m = cpage(side, x - r * math.cos(a), y - r * math.sin(a), d) @ Matrix.Rotation(math.pi / 2 - a, 4, "Z")
            f35.placed(m, lambda: kit.box("lox_tick", (0, 0, 0.0002), (0.0004, (0.003, 0.0018)[k % 4 > 0], 0.0002),
                                          mats.label, bevel=0))


# The throttle quadrant (FO-2's page px, the left console): an arched housing, the throttles' two slots in it closed by
# bristles, MAX to OFF printed between them, the flap and rudder trim switches on low pads at its aft corners (Fig 1-14,
# the photos of the 1990 simulator and of a Baz). Its height over the deck is inferred.
QUAD_Y = (536.0, 778.0)
QUAD_SLOTS = ((1067.0, 1092.0), (1134.6, 1158.8))
QUAD_H = 0.036
QUAD_PAD = {"FLAP": 0.010, "RUD_TRIM": 0.010}


def quad_h(py):
    """The arched housing's height (m) over the panel's face at page row `py`."""
    return 0.006 + QUAD_H * math.sin(math.pi * min(1.0, max(0.0, (py - QUAD_Y[0]) / (QUAD_Y[1] - QUAD_Y[0])))) ** 0.75


def qpage(px, py, d=0.0):
    """cpage on the quadrant: on its arch, turned with its slope."""
    slope = (quad_h(py + 1) - quad_h(py - 1)) / (2 * CS)  # up per metre aft
    return cpage("left", px, py, quad_h(py) + d) @ Matrix.Rotation(-math.atan(slope), 4, "X")


def on_quad(side, px, py):
    return side == "left" and 1057 < px < 1185 and QUAD_Y[0] < py < QUAD_Y[1]


def quadrant(mats):
    z = CZ + CONSOLE_D
    rows = np.linspace(*QUAD_Y, 25)

    def strip(name, prof, mat, rows=rows):  # prof(h) -> [(page x, height)], counter-clockwise from aft
        knobs.loft("quadrant_" + name, [[(*cpx("left", x, py), z + dz) for x, dz in prof(quad_h(py))] for py in rows], mat)

    (a0, a1), (b0, b1) = QUAD_SLOTS
    aft = rows[rows < 746]  # the outer flanks stop at the switches' pads
    strip("flank_l", lambda h: [(1033, 0), (1057, 0), (1057, h), (1046, h * 0.72)], mats.housing, aft)
    strip("rib_l", lambda h: [(1057, 0), (a0, 0), (a0, h), (1057, h)], mats.housing)
    strip("centre", lambda h: [(a1, 0), (b0, 0), (b0, h + 0.0004), (a1, h + 0.0004)], mats.housing)
    strip("rib_r", lambda h: [(b1, 0), (1184, 0), (1184, h), (b1, h)], mats.housing)
    strip("flank_r", lambda h: [(1184, 0), (1204, 0), (1199, h * 0.55), (1184, h)], mats.housing, aft)
    for k, (x0, x1) in enumerate(QUAD_SLOTS):  # two rows of bristles meeting in the slot's middle
        c = (x0 + x1) / 2
        strip(f"brush{k}", lambda h: [(x0, 0), (x1, 0), (x1, h - 0.0012), (c + 0.6, h - 0.0045), (c - 0.6, h - 0.0045), (x0, h - 0.0012)],
              mats.rubber)
    for node, x0, x1 in (("FLAP", 1034, 1056.5), ("RUD_TRIM", 1185, 1207)):
        h = QUAD_PAD[node]
        f35.placed(cpage("left", (x0 + x1) / 2, 762, h / 2), lambda: kit.box(
            "quadrant_pad_" + node, (0, 0, 0), ((x1 - x0) * CS, 32 * CS, h), mats.housing, bevel=0.0015))
    # The friction lever on the inboard flank: a ball on its arm out of a slot along the arch (Fig 1-14).
    knobs.loft("quadrant_friction_slot", [[(*cpx("left", x, py), z + quad_h(py) * f + dz) for x, f, dz in
                                          ((1198.6, 0.60, 0.0), (1200.2, 0.60, 0.0), (1197.0, 0.76, 0.0), (1195.4, 0.76, 0.0))]
                                         for py in np.linspace(590, 700, 12)], mats.seal)
    p = Vector((*cpx("left", 1197, 632), z + quad_h(632) * 0.68))
    kit.sweep("quadrant_friction_arm", mats.alu, kit.rounded_rect(0.004, 0.004, 0.001, 2), [p, p + Vector((0.010, 0, 0.003))], ref=(0, 1, 0))
    knobs.turned("quadrant_friction_ball", [(0.0035, 0.0), (0.0062, 0.002), (0.0072, 0.006), (0.0062, 0.010), (0.0030, 0.012)],
                 mats.ball_white, 16, Matrix.Translation(p + Vector((0.009, 0, 0.003))) @ Matrix.Rotation(math.radians(80), 4, "Y"))


def canopy_lever(mats, x, y, z, mat, ball):
    """The canopy control handle (Fig 1-53): a block with two bolts under the right sill and a cranked rod with a ball
    that swings about an upright pin, forward along the wall LOCKED (value 1), 100 degrees on, inboard and a little aft,
    UP (value 0)."""
    at = Matrix.Translation((x, y, z))
    f35.placed(at, lambda: (kit.box("canopy_quadrant", (0.012, 0.0, 0.004), (0.034, 0.066, 0.010), mats.plate, bevel=0.002),
                            kit.box("canopy_quadrant_foot", (0.012, 0.0, -0.022), (0.034, 0.060, 0.008), mats.plate, bevel=0.002),
                            kit.box("canopy_quadrant_back", (0.026, 0.0, -0.009), (0.008, 0.066, 0.034), mats.plate, bevel=0.002),
                            *(knobs.turned(f"canopy_quadrant_bolt{s}", [(0.0048, 0.0), (0.0048, 0.0035), (0.0038, 0.0045)], mats.alu, 6,
                                           Matrix.Translation((0.008, s * 0.022, 0.009))) for s in (-1, 1))))

    def rod():
        kit.sweep("canopym_arm", mat, kit.rounded_rect(0.015, 0.009, 0.003, 2),
                  [(0, 0, -0.009), (0, 0.040, -0.009), (0, 0.058, -0.013), (0, 0.082, -0.028), (0, 0.108, -0.030)], ref=(0, 0, 1))
        a = [k * math.pi / 10 for k in range(11)]
        knobs.turned("canopym_ball", [(max(0.0004, 0.0135 * math.sin(q)), -0.0135 * math.cos(q)) for q in a], ball, 24,
                     Matrix.Translation((0, 0.116, -0.030)))
    f35.placed(at, rod)
    f35.reg("CANOPY", ["canopym_arm", "canopym_ball"], Vector((x, y, z - 0.009)),
            [{"centre": [0, 0, 0], "axis": f35.gltf(Vector((0, 0, 1))), "factor": -100.0, "offset": 100.0}],
            {"prop": "f15i/canopy", "mode": "cycle", "min": 0.0, "max": 1.0, "step": 1.0, "wrap": True,
             "modelled": 0.0})


def consoles(mats):
    dark, mats.knob = mats.knob, mats.knob_grey
    face = kit.material("f15e_console_face", (1, 1, 1), roughness=0.62, image=bpy.data.images.load(CONSOLE_TEX))
    n = 0
    for side in ("left", "right"):
        S = CONSOLES[side]
        # the console's body: its outline from the floor to the deck, the deck dark between the panels
        _slab(f"console_{side}", side, S["outline"], FLOOR_Z, CZ, mats.plate, mats.panel, uv=False)
        for item, _, s in S["panels"]:
            _slab(f"cpanel_{side}_{item}", side, _inset(s), CZ, CZ + CONSOLE_D, face, mats.panel)
        for item, name, (x0, y0, x1, y1) in S.get("wall", []):
            if side == "left":  # the drawing's outline a few px over the wall's foot
                x1 = min(x1, _wall_edge(side, (y0 + y1) / 2))
            pts, to3d = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], wall3d(side, (y0 + y1) / 2)
            if "VENT" in name:  # a cooling vent: a dark grille of slats
                _slab(f"cvent_{side}_{item}", side, pts, 0.0, WALL_D, mats.housing, mats.housing, to3d, uv=False)
                for k in range(6):
                    py = y0 + (y1 - y0) * (k + 0.5) / 6
                    _slab(f"cvent_{side}_{item}_{k}", side, [(x0 + 4, py - 2), (x1 - 4, py - 2), (x1 - 4, py + 2),
                                                             (x0 + 4, py + 2)], WALL_D, WALL_D + 0.004, mats.seal, mats.seal,
                          to3d, uv=False)
            else:
                _slab(f"cwall_{side}_{item}", side, pts, 0.0, WALL_DS.get((y0 + y1) / 2, WALL_D), face, mats.panel, to3d)
        if side == "left":
            quadrant(mats)
            bpy.context.view_layer.update()
        console_print(side, mats)  # (before the controls stand on the panels)
        for c in S.get("wall_controls", []):
            kind, px, py = c[:3]
            ref = next((y0 + y1) / 2 for _, _, (x0, y0, x1, y1) in S["wall"] if y0 <= py <= y1 and x0 - 30 <= px <= x1)
            if c[3]:
                _control(c[3], kind, wpage(side, px, py, ref), mats)
            else:
                n += 1
                _part(kind, f"sp{n}", wpage(side, px, py, ref), mats)
        housings = [(c[1] - c[5] / 2, c[2] - c[6] / 2, c[1] + c[5] / 2, c[2] + c[6] / 2) for c in S["controls"]
                    if c[0] == "X"]
        for c in S["controls"]:
            kind, px, py, node = c[:4]
            on_x = kind != "X" and any(x0 <= px <= x1 and y0 <= py <= y1 for x0, y0, x1, y1 in housings)
            m = cpage(side, px, py, HOUSING_H if on_x else QUAD_PAD.get(node, 0.0))  # (a control on a housing: on its top)
            if node and node in WIRED:
                _wired(node, m, mats)
            elif node and kind != "d":  # (a dial: _part)
                _control(node, kind, m, mats)
            else:
                n += 1
                _part(kind, node or f"sp{n}", m, mats, c[5:] if kind == "X" else c[5] if len(c) > 5 else 0,
                      *(c[6:] if kind == "d" else ()))
            if c[4] in LENS_WORDS:
                at = lambda u, v: cpage(side, u, v)
                if node and node not in CONSOLE_LAMPS:
                    on_button(node, at, px, py, c[4], 4 * CS, mats.bow_black)
                else:
                    bpy.context.view_layer.update()
                    printed(at, px, py, c[4], 4 * CS, mats.bow_print, "lbl_lens", tol=0.01)
            if kind == "d":
                GLASSES.append((node or f"sp{n}", m, c[5] * CS, 0.0056))
        if side == "right":  # the VTRS panel's MIN REMAIN window: its figures the game's
            readout("vtrs_min", cpage(side, 132, 517, 0.0032))
        bpy.context.view_layer.update()
        console_print(side, mats, dial=True)
    for node, v in MODELLED.items():
        f35.REG[node]["control"]["modelled"] = v
    mats.knob = dark
    throttles(mats)
    # The canopy control handle (item 4 of the right console's key: abeam page row 410), on the right wall.
    canopy_lever(mats, SILL_X - 0.055, cpx("right", 0, 410)[1], CZ + 0.125, mats.ball_white, mats.ball_white)


# The two throttle heads (FO-2's plan, its page px, the throttles at MIL as drawn): each one's outboard and inboard ends
# as (front, aft) corners, canted 11 deg; heights over CZ and the fore and aft section (across, up; 0..1) after Fig 1-14
# and the grips' photos: barrels with a rolled top, the outboard one tapering to its outboard end.
GRIP_HEADS = ((((1040, 636), (1056, 704)), ((1110, 621.5), (1112, 692))), (((1121, 616), (1125, 688)), ((1190, 602), (1204, 671))))
GRIP_Z = (0.080, 0.166)
ARM_ROW = 645  # the arms' feet: the quadrant's MIL
GRIP_SECTION = [(0.12, 0.0), (0.02, 0.10), (0.0, 0.34), (0.0, 0.60), (0.07, 0.81), (0.22, 0.94), (0.42, 1.0), (0.62, 0.98), (0.82, 0.87),
                (0.95, 0.68), (1.0, 0.44), (0.98, 0.18), (0.86, 0.02), (0.50, -0.02)]


def grip_at(head, t, s, h, off=0.0):
    """A point of throttle head `head` at `t` from its outboard (0) to its inboard (1) end, `s` from its front to its aft
    face, `h` up it (0..1), `off` m out along its axle; and the axle's inboard direction."""
    (of, oa), (nf, na) = GRIP_HEADS[head]
    a, b = (Vector(cpx("left", *p)).lerp(Vector(cpx("left", *q)), s) for p, q in ((of, oa), (nf, na)))
    f, g = Vector(cpx("left", *nf)), Vector(cpx("left", *na))
    axle = Vector((f.y - g.y, g.x - f.x)).normalized()
    p = a.lerp(b, t) + axle * off
    return Vector((p.x, p.y, CZ + GRIP_Z[0] + (GRIP_Z[1] - GRIP_Z[0]) * h)), Vector((axle.x, axle.y, 0.0))


def _section():
    """GRIP_SECTION through a closed spline."""
    n, out = len(GRIP_SECTION), []
    for i in range(n):
        a, b, c, d = (Vector(GRIP_SECTION[(i + k) % n]) for k in (-1, 0, 1, 2))
        out += [0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u ** 3) for u in (0.0, 1 / 3, 2 / 3)]
    return out


def grip_loft(name, head, stations, mat):
    """The head's skin between the `stations` (t, scale of the section about its middle, m out along the axle)."""
    sec = _section()
    return knobs.loft(name, [[grip_at(head, t, 0.5 + (s - 0.5) * k, 0.46 + (h - 0.46) * k, off)[0] for s, h in sec]
                             for t, k, off in stations], mat, sharp=50)


# The grips' switches (TO Figs 1-13 and 1-14): each its own node, child of the stick or of the throttle, pressed
# HOTAS_TRAVEL along its direction while its key is held (cockpit3d.gd _hotas: f15i.json "hotas"), the
# antenna elevation wheel turned. HOTAS[node]: its grip's node.
HOTAS = {}
# The parts' prefix of each grip's switches (the left throttle, `throttle_l`, outboard; the right, `throttle`).
HOTAS_PREFIX = {"stick": "stickh_", "throttle": "throttleh_", "throttle_l": "throttlelh_"}
# The prefix of each grip's own parts: export_glb joins them into the grip's node.
HOTAS_BODY = {"stick": "stickm_", "throttle": "throttlem_", "throttle_l": "throttlel_"}
HOTAS_TRAVEL = 0.0015  # m (inferred: a hat's throw)
HOTAS_WHEEL_DEG = 25.0  # the thumbwheel's turn at full up or down (inferred)


# Each switch's key commands (modern-iaf/data/keys.json, the F-15I's notes on their labels; docs/f15i.md §4.1): the gun
# trigger (66), weapon release (64), the castle (240: DMS and its press), trim (230), nosewheel steering (280, 0),
# the auto acquisition switch (222: the radar's submode), the paddle (293), the communications switch (107: the
# tower's call), speed brake (206), BOAT (62: forward, missile reject; 221, 1: aft, undesignate), weapon mode select
# (251: SRM, MRM; 305, 2: GUN), TDC (221, 0: released, designate; 139, 140: the cursor's slew), COOLIE (101: up; 45:
# down; 260: outboard), the thumbwheel (225: the antenna's elevation), laser fire (106), pinky (261, 263: the
# countermeasures programs; 68, 69: chaff and flares).
HOTAS_KEYS = {"trigger": [[66]], "pickle": [[64]], "castle": [[240]], "trim": [[230]], "nws": [[280, 0]],
              "auto_acq": [[222]], "paddle": [[293]], "mic": [[107]], "spdbrk": [[206]], "boat": [[62], [221, 1]],
              "wpn_mode": [[251], [305, 2]], "tdc": [[221, 0], [139], [140]], "coolie": [[101], [45], [260]],
              "ant_elev": [[225]], "laser": [[106]], "cmd": [[261], [263], [68], [69]]}


def hotas_hat(grip_, name, c, nrm, r, mats, four_way=False):
    """f35.hat as a grip switch: its boss stays on the grip (and slides with it), the cap moves."""
    pre = HOTAS_PREFIX[grip_] + name
    f35.hat(pre, c, nrm, r, mats, four_way=four_way)
    bpy.data.objects[pre + "_boss"].name = HOTAS_BODY[grip_] + name + "_boss"
    hotas_reg(grip_, name, -Vector(nrm).normalized())


def hotas_reg(grip_, name, press, turn=False):
    """The switch `name`'s parts (every object named <grip>h_<name>*) as the node hotas_<name>: pressed along
    `press` (Blender's frame), or `turn`ed about it (the wheel)."""
    pre = HOTAS_PREFIX[grip_] + name
    bpy.context.view_layer.update()
    parts = [o.name for o in kit.scene().objects if o.name == pre or o.name.startswith(pre + "_")]
    vs = [o.matrix_world @ Vector(b) for o in map(bpy.data.objects.get, parts) for b in o.bound_box]
    centre = (Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2
    prop = "f15i/hotas/" + name
    anim = ({"prop": prop, "centre": [0, 0, 0], "axis": f35.gltf(press), "factor": HOTAS_WHEEL_DEG, "offset": 0.0}
            if turn else
            {"prop": prop, "type": "translate", "axis": f35.gltf(press.normalized()),
             "factor": HOTAS_TRAVEL / PRESENT_SCALE, "offset": 0.0})
    f35.reg("hotas_" + name, parts, centre, [anim], None)
    HOTAS["hotas_" + name] = {"stick": "side_stick", "throttle": "throttle", "throttle_l": "throttle_l"}[grip_]


def throttles(mats):
    """The two throttles side by side on the left console's inboard column (item 4) at MIL: barrel heads on flat arms out
    of the quadrant's slots, their switches as Fig 1-14 names them (its view looking aft: the right, inboard throttle is
    at its left): on the inboard end the microphone, the speed brake, the undesignate / missile reject (boat) and the
    weapon / mode switch down the thumb's side; the target designator and the coolie on the right throttle's front; the
    left one with the laser fire switch in front, the antenna elevation wheel round its outboard end and the
    countermeasures dispenser's lever under the little finger. Their parts throttlem_* / throttlel_*: the export joins
    them into `throttle` / `throttle_l`, slid by the sim."""
    for k, (g, slot) in enumerate(zip("lm", QUAD_SLOTS)):
        foot = Vector((*cpx("left", sum(slot) / 2, ARM_ROW), CZ + 0.012))
        top = grip_at(k, 0.5, 0.52, 0.06)[0]
        kit.sweep(f"throttle{g}_arm", mats.bezel, kit.rounded_rect(0.011, 0.034, 0.003, 2),
                  [foot, foot.lerp(top, 0.62) - Vector(((top.x - foot.x) * 0.6, 0, 0)), foot.lerp(top, 0.86), top + Vector((0, 0, 0.004))],
                  ref=(0, 1, 0))
        lift, _ = grip_at(k, 0.5, -0.02, -0.02)
        o = kit.box(f"throttle{g}_lift", (0, 0, 0), (0.040, 0.017, 0.004), mats.alu, bevel=0.0012)  # the finger lift
        o.matrix_world = Matrix.Translation(lift) @ Matrix.Rotation(math.radians(11.5), 4, "Z") @ Matrix.Rotation(math.radians(-8), 4, "X") @ o.matrix_world
    # The heads, the joint's ring between them on the outboard one, the inboard one's plate a dull metal.
    grip_loft("throttlel_head", 0, [(0.0, 0.70, 0.0), (0.02, 0.76, 0.0), (0.45, 0.90, 0.0), (0.92, 0.985, 0.0), (0.97, 0.96, 0.0), (1.0, 0.88, 0.0)], mats.grip)
    grip_loft("throttlem_head", 1, [(0.0, 0.90, 0.0), (0.04, 0.985, 0.0), (0.10, 1.0, 0.0), (0.80, 1.0, 0.0), (0.93, 0.975, 0.0), (1.0, 0.90, 0.0)], mats.grip)
    grip_loft("throttlem_ring", 1, [(0.80, 1.0, 0.0), (0.805, 1.012, 0.0), (0.925, 0.990, 0.0), (0.93, 0.975, 0.0)], mats.heel)

    def on(head, t, s, h, out, off=0.0):  # a frame on a head: z along `out`, y up
        z = out.normalized()
        y = (Vector((0, 0, 1)) - z * z.z).normalized()
        return Matrix.Translation(grip_at(head, t, s, h)[0] + z * off) @ Matrix((y.cross(z), y, z)).transposed().to_4x4()

    inboard = grip_at(1, 1.0, 0.5, 0.5)[1]
    ahead = Vector((-inboard.y, inboard.x, 0.0))
    disc = [(0.0070, 0.0), (0.0070, 0.0030), (0.0058, 0.0044)]
    for name, s, h, mat in (("mic", 0.36, 0.77, mats.ball_white), ("spdbrk", 0.50, 0.54, mats.knob_grey), ("boat", 0.62, 0.31, mats.hud_mount)):
        m = on(1, 1.0, s, h, inboard)
        pre = "throttleh_" + name
        knobs.turned("throttlem_" + name + "_boss", [(0.0086, -0.002), (0.0086, 0.0010), (0.0078, 0.0016)], mats.bezel, 20, m)
        if name == "spdbrk":  # a dome with its nub
            knobs.turned(pre, [(0.0066, 0.0), (0.0066, 0.003), (0.0052, 0.0056), (0.0026, 0.0070)], mat, 20, m)
            knobs.turned(pre + "_nub", [(0.0022, 0.006), (0.0020, 0.0092), (0.0010, 0.0102)], mat, 10, m)
        else:  # a disc with a ridge across it
            knobs.turned(pre, disc, mat, 20, m)
            f35.placed(m @ Matrix.Rotation(math.radians(24), 4, "Z"), lambda: kit.box(pre + "_ridge", (0, 0, 0.0056), (0.0030, 0.0112, 0.0036), mat, bevel=0.0010))
        hotas_reg("throttle", name, -inboard)
    m = on(1, 1.0, 0.62, 0.08, inboard)  # the weapon / mode switch: a notched rocker
    f35.placed(m, lambda: (kit.box("throttlem_wpn_base", (0, 0, 0.001), (0.019, 0.010, 0.004), mats.bezel, bevel=0.001),
                           kit.sweep("throttleh_wpn_mode", mats.hud_mount, [(-0.0036, 0.0), (0.0036, 0.0), (0.0030, 0.0065), (-0.0030, 0.0065)],
                                     [(-0.0080, 0, 0.0052), (-0.0052, 0, 0.0040), (0.0, 0, 0.0016), (0.0052, 0, 0.0040), (0.0080, 0, 0.0052)], ref=(0, 0, 1))))
    hotas_reg("throttle", "wpn_mode", ahead)  # forward MRM, aft GUN: pressed toward its selection
    # The right throttle's front: the target designator in its housing, the coolie beside it, inboard.
    m = on(1, 0.38, 0.0, 0.64, ahead)
    f35.placed(m, lambda: kit.box("throttlem_tdc_box", (0, 0, 0.004), (0.025, 0.026, 0.012), mats.bezel, bevel=0.002))
    knobs.turned("throttleh_tdc", [(0.0050, 0.009), (0.0050, 0.0115), (0.0085, 0.0125), (0.0088, 0.0145), (0.0070, 0.0160), (0.0030, 0.0150)], mats.hatg, 20, m)
    hotas_reg("throttle", "tdc", -ahead)
    m = on(1, 0.80, 0.02, 0.66, ahead)
    knobs.turned("throttlem_coolie_post", [(0.0060, -0.002), (0.0060, 0.004), (0.0032, 0.0052)], mats.bezel, 14, m)
    knobs.turned("throttleh_coolie", [(0.0030, 0.004), (0.0030, 0.0075), (0.0080, 0.0098), (0.0084, 0.0112), (0.0060, 0.0112), (0.0026, 0.0098)], mats.hatg, 20, m)
    hotas_reg("throttle", "coolie", -ahead)
    # The left throttle: the left multifunction (laser fire) switch, the antenna wheel, the dispenser's lever.
    m = on(0, 0.42, 0.045, 0.62, ahead)
    knobs.turned("throttlel_laser_boss", [(0.0072, -0.003), (0.0072, 0.0035), (0.0040, 0.0045)], mats.bezel, 16, m)
    knobs.turned("throttlelh_laser", [(0.0036, 0.003), (0.0036, 0.0075), (0.0058, 0.0085), (0.0058, 0.0110), (0.0044, 0.0120)], mats.hatg, 16, m)
    hotas_reg("throttle_l", "laser", -ahead)
    m = on(0, 0.0, 0.5, 0.48, -inboard)
    r = 0.0245
    knobs.turned("throttlelh_ant_elev", [(r - 0.003, -0.0055), (r, -0.0045), (r, 0.0025), (r - 0.002, 0.0035)], mats.ball_white, 60, m, flutes=30, depth=0.0014)
    hotas_reg("throttle_l", "ant_elev", inboard, turn=True)
    knobs.turned("throttlel_end", [(r - 0.004, -0.003), (r - 0.004, 0.0040), (r - 0.007, 0.0065)], mats.bezel, 32, m)
    m = on(0, 0.0, 0.88, 0.16, -inboard)
    f35.placed(m, lambda: (kit.box("throttlel_cmd_base", (0, 0, 0.002), (0.012, 0.014, 0.010), mats.bezel, bevel=0.002),
                           kit.box("throttlelh_cmd", (0, 0, 0.0165), (0.0085, 0.0045, 0.022), mats.hud_mount, bevel=0.0015)))
    hotas_reg("throttle_l", "cmd", Vector((0, 0, 1)))  # up program 2, down program 1


# The grip's head seen square from its face (mm; right, up the face), clockwise from the right: the wide kidney of the
# photos of 2005, its lower edge drawn out into a tongue that runs down the stem.
GRIP_HEAD = [(49, 0), (46, -13), (36, -24), (25, -28), (18, -35), (10, -43), (2, -36), (-7, -30), (-20, -29), (-36, -26), (-47, -15), (-49, -2),
             (-44, 12), (-32, 23), (-12, 29), (10, 30), (30, 25), (43, 14)]
GRIP_CLEAR = 0.146  # m, the stem from the collar to the head


def eagle_grip(mats, base):
    """The front stick's grip, the same in both F-15s: TO 1F-15E-1 Figs 1-6 and 1-13 and USAF photos of an F-15E's and an
    F-15C's, and the photos of a Baz of 2005 (modern-iaf/docs/research/f15baz.md §3.3). A stem leaning forward; the wide
    flat head, its face turned up to the pilot, in three fields: the weapon release (left), the castle and the trim
    switch (right); on the stem's left a pod with the auto acquisition switch, the trigger ahead under the head, the nosewheel steering button low at the
    front with the paddle ahead of it. `base`: the collar's top. Sizes inferred from the photos (the stem 32 mm)."""
    base = Vector(base)
    sec = [(0.000, 0, 0.0215, 0.023, 0.0215, 0), (0.014, 0, 0.0215, 0.028, 0.0215, 0), (0.045, 2, 0.0200, 0.029, 0.0205, 0), (0.075, 6, 0.0178, 0.025, 0.0190, 0),
           (0.105, 14, 0.0162, 0.021, 0.0175, 0), (0.132, 24, 0.0155, 0.019, 0.0165, 0), (GRIP_CLEAR, 30, 0.0120, 0.012, 0.0050, 0)]
    g = f35.grip("stickm_grip", base, sec, mats.grip, n=28)
    top = g[-1][0]
    seam = [tuple(f35.on_grip(g, 3.4, a, -0.0002)[0]) for a in range(0, 375, 15)]  # the joint across the stem
    kit.sweep("stickm_seam", mats.dial, [(0.0006, 0), (0, 0.0006), (-0.0006, 0), (0, -0.0006)], seam)
    # The head: its left end lower and further ahead, its face 44 degrees from level.
    head = (Matrix.Translation(top + Vector((0.001, 0.009, 0.022))) @ Matrix.Rotation(math.radians(-8), 4, "Z") @ Matrix.Rotation(math.radians(6), 4, "Y").inverted()
            @ Matrix.Rotation(math.radians(44), 4, "X"))
    line = f35.spline([(*p, 0.0) for p in GRIP_HEAD[-1:] + GRIP_HEAD + GRIP_HEAD[:2]], 4 * (len(GRIP_HEAD) + 2) + 1)[4:-8]  # (closed: a round start)
    ring = [Vector((x, y)) * 0.001 for x, y, _ in line]
    neck = head.inverted() @ (top - Vector((0, 0.002, 0.012)))
    bm = bmesh.new()

    def loop(scale, n, at=(0.0, 0.0)):  # the outline drawn in by `scale` (m, or a share under the head)
        out = []
        for k, p in enumerate(ring):
            t = (ring[(k + 1) % len(ring)] - ring[k - 1]).normalized()
            q = p + Vector((t.y, -t.x)) * scale
            out.append(bm.verts.new((q.x + at[0], q.y + at[1], n)))
        return out

    stem = [bm.verts.new((neck.x + 0.015 * math.cos(a), neck.y + 0.017 * math.sin(a), neck.z)) for a in (math.atan2(p.y, p.x) for p in ring)]
    mid = [bm.verts.new((neck.x * 0.3 + p.x * 0.62, neck.y * 0.3 + p.y * 0.70, -0.0330)) for p in ring]
    rings = [stem, mid, loop(-0.0050, -0.0260), loop(-0.0006, -0.0185), loop(0.0, -0.0050), loop(-0.0012, -0.0012), loop(-0.0032, 0.0), loop(-0.0052, -0.0003), loop(-0.0062, -0.0016)]
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(len(ring)):
            bm.faces.new((r0[k], r0[(k + 1) % len(ring)], r1[(k + 1) % len(ring)], r1[k]))
    bmesh.ops.triangulate(bm, faces=[bm.faces.new(rings[-1])])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
    f35._mesh("stickm_head", bm, mats.grip).matrix_world = head
    face = -0.0016  # the face's height under its rim

    def groove(name, a, b):  # the line between two fields
        a, b = Vector((*a, 0)) * 0.001, Vector((*b, 0)) * 0.001
        return kit.box(name, ((a.x + b.x) / 2, (a.y + b.y) / 2, face + 0.0001), ((b - a).length, 0.0011, 0.0007), mats.dial, rot=(0, 0, math.degrees(math.atan2(b.y - a.y, b.x - a.x))), bevel=0)

    f35.placed(head, lambda: (
        groove("stickm_line0", (-35, 18), (-23, -24)), groove("stickm_line1", (12, 25), (10, -36)),
        kit.cyl("stickm_castle_pod", (-0.009, -0.005, face + 0.0008), 0.0150, 0.0030, mats.grip, rot=(0, 0, 0), verts=36),
        kit.cyl("stickm_castle_well", (-0.009, -0.005, face + 0.0021), 0.0112, 0.0008, mats.dial, rot=(0, 0, 0), verts=32),
        kit.cyl("stickm_trim_pod", (0.028, -0.004, face + 0.0008), 0.0155, 0.0032, mats.grip, rot=(0, 0, 0), verts=36),
        kit.cyl("stickm_trim_well", (0.028, -0.004, face + 0.0022), 0.0138, 0.0008, mats.dial, rot=(0, 0, 0), verts=36),
        kit.cyl("stickm_head_screw0", (0.003, 0.014, face + 0.0006), 0.0032, 0.0016, mats.alu, rot=(0, 0, 0), verts=16),
        kit.cyl("stickm_head_screw1", (0.022, 0.017, face + 0.0004), 0.0018, 0.0010, mats.dial, rot=(0, 0, 0), verts=12),
        kit.cyl("stickm_pickle_seat", (-0.0375, -0.006, face + 0.0006), 0.0072, 0.0018, mats.dial, rot=(0, 0, 0), verts=24),
        kit.cyl("stickh_pickle", (-0.0375, -0.006, face + 0.0032), 0.0052, 0.0058, mats.pickle, rot=(0, 0, 0), verts=24)))
    nrm = (head.to_3x3() @ Vector((0, 0, 1))).normalized()
    # The castle: a stalk and a thick cap with four teeth; the trim switch: a wide stepped cone (the photos).
    f35.placed(head @ Matrix.Translation((-0.009, -0.005, face)), lambda: (
        kit.cyl("stickh_castle", (0, 0, 0.0070), 0.0046, 0.0100, mats.dial, rot=(0, 0, 0), verts=20),
        kit.cyl("stickh_castle_cap", (0, 0, 0.0115), 0.0076, 0.0040, mats.hatg, rot=(0, 0, 0), verts=24),
        *(kit.box(f"stickh_castle_tooth{k}", (0.0058 * math.cos(a), 0.0058 * math.sin(a), 0.0142), (0.0034, 0.0052, 0.0030), mats.hatg, rot=(0, 0, math.degrees(a)), bevel=0.0007)
          for k, a in enumerate(math.radians(90 * q) for q in range(4)))))
    hotas_reg("stick", "castle", -nrm)
    f35.placed(head @ Matrix.Translation((0.028, -0.004, face)), lambda: [
        kit.cyl("stickh_trim" + (f"_{k}" if k else ""), (0, 0, z), rad, 0.0030, mats.hatg, rot=(0, 0, 0), verts=32)
        for k, (rad, z) in enumerate(((0.0128, 0.0040), (0.0104, 0.0058), (0.0080, 0.0076), (0.0056, 0.0094), (0.0034, 0.0112)))])
    hotas_reg("stick", "trim", -nrm)
    hotas_reg("stick", "pickle", -nrm)
    # The pod on the left of the stem, a web under it, the auto acquisition switch on its flat top.
    pod = Matrix.Translation(base + Vector((-0.0270, 0.0130, 0.1000))) @ Matrix.Rotation(math.radians(-32), 4, "Y") @ Matrix.Rotation(math.radians(-12), 4, "X")
    lid = [pod @ Vector((x, y, z)) for x, y, z in ((-0.010, -0.011, 0), (0.014, -0.012, 0), (0.014, 0.011, 0), (-0.010, 0.010, 0), (-0.010, -0.011, -0.010), (-0.010, 0.010, -0.010))]
    f35.hull("stickm_pod", [*lid, *(base + Vector(p) for p in ((-0.012, -0.008, 0.108), (-0.010, 0.020, 0.104), (-0.016, -0.004, 0.046), (-0.014, 0.018, 0.046)))], mats.grip, bevel=0.0035)
    up = (pod.to_3x3() @ Vector((0, 0, 1))).normalized()
    f35.placed(pod, lambda: (kit.cyl("stickm_auto_acq_collar", (0, 0, 0.0010), 0.0068, 0.0030, mats.dial, rot=(0, 0, 0), verts=24),
                             kit.cyl("stickh_auto_acq", (0, 0, 0.0065), 0.0046, 0.0090, mats.hatg, rot=(0, 0, 0), verts=20),
                             kit.box("stickh_auto_acq_tip", (0, 0, 0.0115), (0.0082, 0.0062, 0.0030), mats.hatg, bevel=0.0009)))
    hotas_reg("stick", "auto_acq", -up)
    p, nrm_ = f35.on_grip(g, 4.6, 90)
    blade = [tuple(p + Vector((0, y, z))) for y, z in ((-0.004, 0.004), (0.009, 0.001), (0.0125, -0.010), (0.0105, -0.021), (0.0125, -0.028))]
    kit.sweep("stickh_trigger", mats.hatg, kit.rounded_rect(0.006, 0.011, 0.002), f35.spline(blade, 12), ref=(1, 0, 0))
    hotas_reg("stick", "trigger", Vector((0, -1, 0)))
    p, nrm_ = f35.on_grip(g, 1.8, 118)
    rot = [math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(nrm_).to_euler()]
    kit.cyl("stickm_nws_seat", p + nrm_ * 0.0015, 0.0082, 0.0170, mats.dial, rot=rot, verts=20)
    kit.cyl("stickh_nws", p + nrm_ * 0.0125, 0.0058, 0.0060, mats.pickle, rot=rot, verts=20)
    hotas_reg("stick", "nws", -nrm_)
    lever = [tuple(base + Vector((0, y, z))) for y, z in ((0.034, -0.034), (0.036, -0.020), (0.043, 0.000), (0.043, 0.018), (0.038, 0.030))]
    kit.sweep("stickh_paddle", mats.strip_grey, kit.rounded_rect(0.0025, 0.020, 0.001), f35.spline(lever, 12), ref=(1, 0, 0))
    hotas_reg("stick", "paddle", Vector((0, -1, 0)))
    kit.box("stickm_paddle_block", base + Vector((0, 0.034, -0.036)), (0.034, 0.026, 0.018), mats.strip_grey, bevel=0.002)


def stick_post(mats, foot, base):
    """What carries the grip: a square column up from `foot`, a joint, the bare metal collar under `base`."""
    x, y, z = base
    kit.box("stickm_column", (x, y, (foot + z - 0.032) / 2), (0.042, 0.040, z - 0.032 - foot), mats.heel, bevel=0.005)
    kit.box("stickm_joint", (x, y, z - 0.030), (0.047, 0.045, 0.012), mats.strip_grey, bevel=0.003)
    kit.cyl("stickm_collar", (x, y, z - 0.014), 0.0225, 0.017, mats.alu, rot=(0, 0, 0), verts=32)
    kit.cyl("stickm_collar_ring", (x, y, z - 0.021), 0.0240, 0.003, mats.alu, rot=(0, 0, 0), verts=32)
    kit.cyl("stickm_collar2", (x, y, z - 0.003), 0.0215, 0.008, mats.dial, rot=(0, 0, 0), verts=32)


def stick(mats):
    """The centre stick: a long column from a boot in the floor and the grip (eagle_grip); its parts stickm_* (joined
    into `side_stick`, tilted about its foot)."""
    sx, sy, sz = STICK_FOOT
    for i, (r, dz) in enumerate(((0.034, 0.062), (0.031, 0.072), (0.027, 0.082), (0.022, 0.092))):  # on its housing (stick_box)
        kit.cyl(f"stick_boot{i}", (sx, sy, sz + dz), r, 0.012, mats.boot, rot=(0, 0, 0), verts=24)
    base = (sx, sy + 0.003, sz + STICK_LEN - 0.175)  # (3 mm ahead: past the cushion's cut-out at full aft stick)
    stick_post(mats, sz + 0.085, base)
    eagle_grip(mats, base)


def tub(mats):
    """The ejection handles: yellow arches with dark webs at the cushion's front corners, as the Baz's photos of 2005 show the
    same seat (docs/f15i.md §4.1 "The seat and the footwell"), over the plainer ones of the shell's seat. The floor's outline, the
    walls and the seat's frame are FlightGear's (setup's cockpit_fg.glb); the cushion and the footwell over them: well()."""
    for s in (-1, 1):
        arch = [(math.cos(a), math.sin(a)) for a in np.linspace(0, math.pi, 17)]
        kit.sweep(f"ejectm_handle{s}", mats.yellow, kit.rounded_rect(0.026, 0.013, 0.004),
                  [(s * 0.2375, 0.4765 + 0.080 * u, -0.752 + 0.102 * v) for u, v in arch], ref=(1, 0, 0))
        kit.sweep(f"ejectm_web{s}", mats.knob, [(0.076 * u, 0.098 * v) for u, v in arch],
                  [(s * 0.2375 - 0.0095, 0.4765, -0.752), (s * 0.2375 + 0.0095, 0.4765, -0.752)], ref=(0, 1, 0))
    seat_lever(mats)


SEAT_LEVER = (-0.2355, 0.383, -0.7175)  # the safety lever's hinge, on the shell's hinge pin aft of the left handle
SEAT_LOCKED, SEAT_ARMED = 60.0, 175.4  # its angle up from straight ahead: leaning on the handle; flat on the seat's rail


def seat_lever(mats):
    """The ejection controls' safety lever just aft of the left handle (TO 1F-15A-1 / 1F-15E-1 "Ejection Controls Safety
    Lever", FO-8; the Baz's photos of 2005 and the USAF's 150817-F-IO108-010): up and forward it locks the handles and
    shows its yellow and black placard; aft and down they are armed and its other face shows the black and white one
    (its words and colours are the TO's, its layout the locked one's: inferred)."""
    node, (x, y, z) = "SEAT_SAFETY", SEAT_LEVER
    a = math.radians(SEAT_LOCKED)
    d, n = Vector((0, math.cos(a), math.sin(a))), Vector((0, -math.sin(a), math.cos(a)))
    frame = lambda up, out: Matrix(((1, 0, 0, x), (0, up.y, out.y, y), (0, up.z, out.z, z), (0, 0, 0, 1)))
    m = frame(d, n)  # x right, y along the lever, z off its locked face
    wide, y0, y1, low, top = 0.025, 0.012, 0.080, -0.004, 0.008
    mid, long, parts = (y0 + y1) / 2, y1 - y0, []
    f35.placed(m, lambda: parts.extend([
        kit.box(f"c_{node}_body", (0, mid, (low + top) / 2), (wide, long, top - low), mats.knob, bevel=0.0015),
        kit.box(f"c_{node}_stem", (0, y0 / 2 + 0.001, 0.002), (wide * 0.55, y0 + 0.004, 0.008), mats.knob, bevel=0.001),
        kit.box(f"c_{node}_edge", (wide / 2, mid, top - 0.0012), (0.0010, long - 0.004, 0.0012), mats.alu, bevel=0),
        kit.cyl(f"c_{node}_pin", (0, 0, 0), 0.0030, wide * 0.95, mats.alu, rot=(0, 90, 0), verts=12)]))
    for tag, face, pale, word in (("locked", m @ Matrix.Translation((0, mid, top)), mats.yellow, "LOCKED"),
                                  ("armed", frame(-d, -n) @ Matrix.Translation((0, -mid, -low)), mats.needle, "ARMED")):
        w, h = wide - 0.005, long - 0.008
        f35.placed(face, lambda: parts.extend([
            kit.box(f"c_{node}_{tag}", (0, 0, 0.0002), (w, h, 0.0006), pale, bevel=0),
            kit.box(f"c_{node}_{tag}_strip", (0, 0, 0.0004), (w * 0.32, h - 0.001, 0.0006), mats.bow_black, bevel=0)]))
        step = h / 9
        for s in (-1, 1):
            for k in range(9):
                c = (s * w * 0.33, (k - 4) * step)
                f35.prism(f"c_{node}_{tag}_{s}_{k}", [(c[0] + u * w * 0.16, c[1] + v * step * 0.46) for u, v in ((0, 1), (1, 0), (0, -1), (-1, 0))],
                          face, 0.0004, 0.0007, mats.bow_black)
                parts.append(bpy.data.objects[f"c_{node}_{tag}_{s}_{k}"])
        bpy.context.view_layer.update()
        parts.append(printed(lambda u, v, face=face: face @ Matrix.Translation((u, -v, 0.0007)), 0, 0, "EJECTION CONTROLS " + word,
                             0.0030, mats.needle, f"c_{node}_{tag}_print", rot=-90, off=0.0001, reach=0.004))
    f35.reg(node, [o.name for o in parts], (x, y, z),
            [{"centre": [0, 0, 0], "axis": [1.0, 0.0, 0.0], "factor": SEAT_ARMED - SEAT_LOCKED, "offset": 0.0}],
            {"prop": "f15/seat/armed", "mode": "cycle", "min": 0.0, "max": 1.0, "step": 1.0, "wrap": True, "modelled": 0.0})


def console_legends():
    """The consoles' drawn marks (dial figures, position marks, brackets): a copy of each panel's face (cpanel_, cwall_) LEGEND_D over it with the face's UVs,
    drawing console_legend.png (consoles.py: the face's white print, its cover as alpha) blended; the one material that
    glows at night (CONSOLE_GLOW). By day it draws what the face beneath shows."""
    import bmesh
    mat = kit.material("f15e_console_legend", (1, 1, 1), roughness=0.62,
                       image=bpy.data.images.load(CONSOLE_LEGEND))
    nt = mat.node_tree
    nt.links.new(nt.nodes.active.outputs["Alpha"], nt.nodes["Principled BSDF"].inputs["Alpha"])  # (glTF: BLEND)
    for o in list(kit.scene().objects):
        if o.type != 'MESH' or not o.name.startswith(("cpanel_", "cwall_")):
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        top = max((f for f in bm.faces if f.material_index == 0), key=lambda f: f.calc_area())
        nrm = top.normal.copy()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != 0 or f.normal.dot(nrm) < 0.999],
                         context='FACES')
        for v in bm.verts:
            v.co += nrm * LEGEND_D
        me = bpy.data.meshes.new(o.name.replace("c", "clegend_", 1))
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat)
        kit.scene().collection.objects.link(bpy.data.objects.new(me.name, me))


LEGEND_D = 0.0004  # the legend layer over its face (m)
CONSOLE_LEGEND = os.path.join(PANEL_DIR, "console_legend.png")


# --- the seat and the footwell: both F-15s' (tools/f15c/cockpit3d.py calls them with its own places and paint) ----------

HEEL = [(0.28, -0.956), (0.48, -0.956), (0.690, -0.932), (0.730, -0.928), (0.965, -0.928), (0.975, -0.905), (1.055, -0.848)]  # (y, z) along the floor
CUSHION_CUT = (0.085, 0.285)  # the cushion's cut-out (half width, back edge y): 1 cm clear of the stick over its whole travel
DAMPER = False  # the damper in the right footwell (the Baz's; the Ra'am's right knee panel is in its place)
WINGS = ()  # the panel's side plates down to the consoles' forward ends, the right one's outline (the Baz's: tools/f15c)
# The shell's faces the game leaves out, by their centres (boxes, x, y, z m about the eye, from .. to): its seat pan under
# the cushion, whose own cut-out ends 1 cm ahead of the stick's column; the pan's front edge stays. well() lines the opening.
# And its own still safety lever ("EJECTION CONTROLS ACTIVATED"), where seat_lever's moves.
LEVER_CUT = ((-0.254, 0.300, -0.7248), (-0.222, 0.3815, -0.700))
SHELL_CUT = (((-0.190, 0.130, -0.862), (0.190, 0.478, -0.740)), LEVER_CUT)
MODEL_K = Matrix.Translation(Vector((EYE_G[0], -EYE_G[2], EYE_G[1]))) @ Matrix.Scale(1.0 / PRESENT_SCALE, 4)


def side_view(x):
    """The upright plane at `x` seen from the right: its x ahead, its y up."""
    return Matrix.Translation((x, 0, 0)) @ Matrix(((0, 0, 1), (1, 0, 0), (0, 1, 0))).to_4x4()


def footwells(mats):
    """What closes the panel to the tub and stands in the footwells (the Baz's photo down between the consoles, 2005): dark
    side plates (WINGS), grey heel plates along the floor, the rudder pedals on their hangers and the right side's
    damper (DAMPER)."""
    for s in (-1, 1):
        if WINGS:
            f35.sheet(f"panel_wing{s}", [(s * x, y, z) for x, y, z in WINGS][::-s], mats.housing, 0.003)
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
    if not DAMPER:
        return
    kit.sweep("damper_body", mats.strip_grey, [(0.021 * math.cos(a), 0.021 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 16, endpoint=False)],
              [(0.232, 0.80, -0.640), (0.236, 0.77, -0.760)], ref=(0, 1, 0))
    kit.sweep("damper_rod", mats.alu, [(0.0065 * math.cos(a), 0.0065 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)],
              [(0.236, 0.77, -0.755), (0.240, 0.735, -0.900)], ref=(0, 1, 0))
    kit.sweep("damper_nut", mats.alu, [(0.011 * math.cos(a), 0.011 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 6, endpoint=False)],
              [(0.2385, 0.747, -0.850), (0.2392, 0.743, -0.868)], ref=(0, 1, 0))


def stick_box(mats):
    """The housing on the floor the stick comes out of."""
    sx, sy, sz = STICK_FOOT
    ring = lambda w, d, z: [(sx + i * w, sy + j * d, sz + z) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    f35.hull("stick_box", ring(0.062, 0.070, -0.030) + ring(0.060, 0.068, 0.000) + ring(0.036, 0.038, 0.060), mats.heel, bevel=0.004)
    kit.box("stick_box_flange", (sx, sy, sz - 0.028), (0.144, 0.160, 0.006), mats.heel, bevel=0.002)
    for k, (i, j) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        f35.pscrew(Matrix.Translation((sx + i * 0.066, sy + j * 0.074, sz - 0.025)), f"stick_box_s{k}", 0, 0, 0, mats, r=0.0032)


def cushion(mats):
    """The ACES II's padded cushion with its cut-out for the stick, on the shell's seat pan, its piping and seam, and the
    lap belts lying on it (the Baz's photos of 2005; docs/f15i.md §4.1 "The seat and the footwell")."""
    w, y0, y1, (cw, cy), z = 0.206, 0.045, 0.492, CUSHION_CUT, -0.752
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
        kit.box(f"seat_buckle{s}", (s * 0.167, 0.338, -0.685), (0.040, 0.030, 0.006), getattr(mats, "buckle", mats.strip_grey), bevel=0.0022)
        kit.box(f"seat_buckle_slot{s}", (s * 0.167, 0.342, -0.6817), (0.026, 0.008, 0.001), mats.dial, bevel=0)


def well(mats):
    """The seat's cushion and what closes the cockpit under the panel: the footwells, the floor between them, the stick's
    housing and the lining of the seat's opening for it."""
    cushion(mats)
    footwells(mats)
    stick_box(mats)
    cw, cy = CUSHION_CUT
    z0, z1, y1 = -0.990, -0.752, 0.488
    f35.sheet("well_back", [(-cw, cy, z0), (cw, cy, z0), (cw, cy, z1), (-cw, cy, z1)], mats.strip_grey, 0.003)
    f35.sheet("well_floor", [(-cw, cy, z0), (-cw, 1.02, z0), (cw, 1.02, z0), (cw, cy, z0)], mats.strip_grey, 0.003)
    f35.sheet("well_front", [(-cw, 1.02, -0.848), (cw, 1.02, -0.848), (cw, 1.02, z0), (-cw, 1.02, z0)], mats.strip_grey, 0.003)
    for s in (-1, 1):
        x = s * (cw + 0.002)
        f35.sheet(f"well_side{s}", [(x, cy, z0), (x, y1, z0), (x, y1, z1), (x, cy, z1)][::s], mats.strip_grey, 0.003)
        x = s * 0.075  # the heel plates' inner edges down to the floor
        f35.sheet(f"well_step{s}", [(x, y1, z0), (x, 1.02, z0), (x, 1.02, -0.876), (x, 0.965, -0.928), (x, 0.690, -0.932), (x, y1, -0.955)][::s], mats.heel, 0.002)


painted_metal = kit.painted_metal


# The side walls between the consoles and the sills, flat plates of ours by a few places measured in the shell (|x|, z m about
# the eye, abeam it; the left wall's), the right wall's 8 mm nearer; the shell's own frames stand through them.
WALL = ((0.5040, -0.395), (0.5115, -0.430), (0.5675, -0.525), (0.5980, -0.645))


def wall_lining(mats):
    """The side walls and the sills' tops in the atlas's worn black paint (P2: the tub and the sill black, scuffed), 2.5 mm in
    front of the shell's, which carry FlightGear's photo, without shade."""
    ahead = ((0.5260, -0.455, 0.018), (*WALL[2], 0.016), (*WALL[3], 0.007))  # past the canopy lower, and nearer toward the nose
    for s, near in ((-1, 0.0), (1, 0.008)):
        at = lambda x, z, y, dx=0.0: (s * (x - near + 0.007 * y - dx - 0.0025), y, z)
        for k, (p, q) in enumerate(zip(WALL, WALL[1:])):
            f35.sheet(f"lining{s}{k}", [at(*p, -0.62), at(*p, 0.42), at(*q, 0.42), at(*q, -0.62)][::s], mats.wall_black, 0.001)
        for k, (p, q) in enumerate(zip(ahead, ahead[1:])):
            f35.sheet(f"lining_ahead{s}{k}", [at(*p[:2], 0.42), at(*p[:2], 0.66, p[2]), at(*q[:2], 0.66, q[2]), at(*q[:2], 0.42)][::s],
                      mats.wall_black, 0.001)
        top = lambda y, d: (s * (0.463 - near + 0.045 * y + d), y, -0.368 - 0.074 * y + 0.35 * d)  # over the shut canopy's flange
        f35.sheet(f"sill_cap{s}", [top(-0.42, 0.0), top(0.42, 0.0), top(0.42, 0.043), top(-0.42, 0.043)][::-s], mats.wall_black, 0.001)


def bake_fill(objs):
    """The daylight through the canopy, baked (Cycles): the sky's light, brighter overhead than at the horizon and dim
    from the ground, on every face of `objs` inside the jet's own shell and seat, the edges' normals rounded so they
    catch it. Its product with the paint is the material's emission, the game's day fill (<out>.json `baked_fill`,
    cockpit3d.gd _setup_light): the hood's shade on the panel, the consoles' under the sills, the corners'."""
    sc = kit.scene()
    before = set(sc.objects)
    shell = next(d for d in (os.path.join(os.path.dirname(OUT_DIR.rstrip("/\\")), NAME),
                             os.path.join(HERE, "..", "..", "assets", "converted", "own", "planes", NAME))
                 if os.path.exists(os.path.join(d, SHELL)))
    bpy.ops.import_scene.gltf(filepath=os.path.join(shell, SHELL))
    ex, ey, ez = json.load(open(os.path.join(shell, "aircraft.json")))["eye"]
    k = Matrix.Translation(Vector((EYE_G[0], -EYE_G[2], EYE_G[1]))) @ Matrix.Scale(1.0 / PRESENT_SCALE, 4) @ Matrix.Translation(-Vector((ex, -ez, ey)))
    walls_ = [o for o in sc.objects if o not in before]
    for o in walls_:
        if o.parent is None:
            o.matrix_world = k @ o.matrix_world
    if SHELL_CUT:  # as the game leaves them out (cockpit3d.gd _cut_shell)
        bpy.context.view_layer.update()
        for o in (o for o in walls_ if o.type == "MESH"):
            to = MODEL_K.inverted() @ o.matrix_world
            bm = bmesh.new()
            bm.from_mesh(o.data)
            inside = [f for f in bm.faces if any(all(a <= v <= b for a, v, b in zip(lo, to @ f.calc_center_median(), hi)) for lo, hi in SHELL_CUT)]
            bmesh.ops.delete(bm, geom=inside, context='FACES')
            bm.to_mesh(o.data)
            bm.free()
    glasses = [o for o in sc.objects if o.type == "MESH" and ("glass" in o.name.lower() or o.name in ("HUD_glass",))]
    for o in glasses:
        o.hide_render = True
    kit.bake_canopy_fill(objs, f35.ATLAS_PX, PRESENT_SCALE)
    for o in glasses:
        o.hide_render = False
    for o in walls_:
        bpy.data.objects.remove(o)


# --- export -----------------------------------------------------------------------------------------------------

def build_all(mats):
    panel_import()
    front_legends(mats)
    main_panel(mats)
    canopy(mats)
    consoles(mats)
    console_legends()
    stick(mats)
    tub(mats)
    well(mats)
    wall_lining(mats)
    glasses(mats)
    # The legends' text meshes: their coplanar fill triangles dissolved into ngons (the export triangulates them
    # again with fewer): the letters keep their shape at about half the triangles.
    import bmesh
    for o in kit.scene().objects:
        if o.type == 'MESH' and o.name.startswith("lbl_"):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1.0), verts=bm.verts, edges=bm.edges)
            bm.to_mesh(o.data)
            bm.free()


def preview(path, mats):
    """A Cycles still from the eye (no export): PREVIEW_YAW / PREVIEW_PITCH / PREVIEW_FOV deg (or from PREVIEW_AT
    toward PREVIEW_LOOK), PREVIEW_SIZE px, NIGHT=1 the night world."""
    sc = kit.scene()
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    yaw, pitch = float(os.environ.get("PREVIEW_YAW", "0")), float(os.environ.get("PREVIEW_PITCH", "-14"))
    cam.rotation_euler = (math.radians(90 + pitch), 0, math.radians(-yaw))
    if os.environ.get("PREVIEW_AT"):  # a camera at x,y,z (m about the eye) looking at PREVIEW_LOOK x,y,z
        cam.location = Vector([float(v) for v in os.environ["PREVIEW_AT"].split(",")])
        look = Vector([float(v) for v in os.environ.get("PREVIEW_LOOK", "0,0.7,-0.35").split(",")])
        cam.rotation_euler = (look - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.angle = math.radians(float(os.environ.get("PREVIEW_FOV", "85")))
    cam.data.clip_start = 0.05
    sc.camera = cam
    night = bool(os.environ.get("NIGHT"))
    kit.panel_world(night=night)
    mats.night(night)
    size = os.environ.get("PREVIEW_SIZE", "1600x1000").split("x")
    sc.render.resolution_x, sc.render.resolution_y = int(size[0]), int(size[1])
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = int(os.environ.get("SAMPLES", "24"))
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


# The parts left nodes of their own: the stick's clearance is measured on the cushion (test_cockpit_view.gd).
OWN_NODES = ("seat_cushion",)
# The paint of each material in the atlas (kit.painted_metal, in its own colour): roughness, wear, how far its patches differ.
# The wear stays light and the greys the photo's (docs/f15i.md §4.1 "The finish").
_FACE, _HOOD, _DARK, _WALL = (0.60, 0.7, 0.25), (0.93, 0.25, 0.5), (0.55, 0.5, 0.4), (0.62, 0.9, 0.5)
WEAR = {"f15e_panel_face": _FACE, "f15e_console_face": _FACE, "f15e_panel_side": (0.55, 0.9, 0.4), "f15e_screen": _DARK, "f15e_ufc_bar": _DARK,
        "f15e_ufc_lip": _DARK, "f15e_mpd_top_lit": _HOOD, "f15e_hud_base": (0.80, 0.5, 0.4),
        "f15e_hud_lower_bars": (0.60, 0.7, 0.4), "f15e_hud_panel": _DARK, "sill_plate": _WALL, "sill_lip": _WALL, "sill_dark": _WALL, "wall_r": _WALL,
        "box_r": _WALL, "panel_grey": (0.62, 0.9, 0.5), "housing_grey": (0.55, 0.9, 0.5), "insert_grey": (0.55, 0.8, 0.5), "stick_boot": (0.92, 0.1, 0.5),
        "bezel": (0.42, 0.9, 0.5), "canopy_frame": (0.55, 0.9, 0.6), "canopy_seal": (0.85, 0.1, 0.5), "tub_floor_grey": (0.85, 0.8, 0.15),
        "rubber": (0.92, 0.2, 0.6), "grip": (0.50, 0.45, 0.4), "glareshield_dark": _HOOD} | {
            "f15e_glareshield" + n: _HOOD for n in ("", "_shade", "_lit", "_mid", "_lobe1", "_lobe1_l", "_lobe2", "_lobe4", "_lobe5", "_lobe_end", "_rim_lit")}
# Paint over a material's colour (a drawn face's texels): the panel's and consoles' mid grey of P1 under the baked shade, the
# grips and the housings near black (P2).
PAINT = {"f15e_panel_face": 0.42, "f15e_console_face": 0.34, "sill_plate": 2.2, "wall_r": 2.2, "sill_lip": 1.4, "box_r": 1.5, "grip": 0.16, "housing_grey": 0.2, "bezel": 0.6}


def unprinted(image):
    """The consoles' picture `image` with the ground's colour in place of its white print, which is drawn over the faces
    (console_legends): baked into the atlas as well it stood blurred round the sharp words."""
    w, h = image.size
    px, mark = (np.array(i.pixels[:], dtype=np.float32).reshape(h, w, 4) for i in (image, bpy.data.images.load(CONSOLE_LEGEND)))
    mark, ground = mark[:, :, 3] > 0.01, px[:, :, :3].copy()
    for axis in (0, 1):  # the darkest texel within 7: the ground round a stroke
        ground = np.min([np.roll(ground, d, axis) for d in range(-7, 8)], axis=0)
        mark = np.any([np.roll(mark, d, axis) for d in range(-2, 3)], axis=0)
    px[:, :, :3][mark] = ground[mark]
    out = bpy.data.images.new("console_plain", w, h)
    out.pixels.foreach_set(px.ravel())
    return out


def own_part(objs, name):
    """The faces of material `name` cut out of `objs` into parts of their own, which wear() leaves plain: the up-front
    control's top edge, open to the whole sky, glowed at night on the atlas."""
    before = set(kit.scene().objects)
    for o in objs:
        if len(o.data.materials) > 1 and any(m.name.split(".")[0] == name for m in o.data.materials):
            kit.deselect()
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.mesh.separate(type='MATERIAL')
    return [o for o in kit.scene().objects if o not in before]


def wear(objs):
    """The materials of WEAR on `objs` turned into worn paint; what the atlas takes: the painted materials and the well's. A
    part with a material of neither stays plain."""
    made = {}
    for o in objs:
        if not all(m.name.split(".")[0] in WEAR or m.name.startswith("well_") for m in o.data.materials):
            continue
        for i, m in enumerate(o.data.materials):
            name = m.name.split(".")[0]
            if name not in WEAR:
                continue
            if m not in made:
                b = m.node_tree.nodes["Principled BSDF"]
                image = next((n.image for n in m.node_tree.nodes if n.type == "TEX_IMAGE"), None)
                colour = tuple(PAINT.get(name, 1.0) * c for c in ((1, 1, 1) if image else b.inputs["Base Color"].default_value[:3]))
                if name == "f15e_console_face":
                    image = unprinted(image)
                rough, wear_, blotch = WEAR[name]
                made[m] = kit.painted_metal("worn_" + name, colour, rough, wear_, PRESENT_SCALE, blotch, image)
            o.data.materials[i] = made[m]
    return list(made.values()) + [m for m in bpy.data.materials if m.name.startswith("well_")]


def WORTH(o, island):
    """The drawn panel's share of the atlas over the grips' and the seat's, the plain consoles' and the bare walls'."""
    name = o.data.materials[island[0].material_index].name
    return 1.0 if name.startswith("worn_f15e_panel_face") else 0.4 if name.startswith(("worn_grip", "worn_f15e_console_face", "well_cushion")) else 0.25


def bake_joined(objs, baked):
    """The atlas baked on few objects (Cycles loads the scene anew for each): the parts that end in the body joined."""
    own = {p for rec in REG.values() for p in rec["parts"]} | {p.name for a in ANIMS.values() for p in a[0]}
    own |= set(OWN_NODES) | {o.name for o in [*SCREENS.values(), *PRINTS.values(), *(lamp[0] for lamp in LAMPS.values())]}
    still = [o for o in objs if o.name not in own and o.name not in HOTAS and o.name not in RIDES
             and not o.name.startswith(("stick", "throttle", "eject", "bow_", "compass_card", "HUD_glass"))]
    for o in still:  # what faces the nose is never seen (the HUD and the hood are, through the windscreen)
        if not o.name.startswith(("hud_", "hood_", "arch", "glareshield", "item4_")):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.y > 0.6], context='FACES')
            bm.to_mesh(o.data)
            bm.free()
    rest = [o for o in objs if o not in still]
    f35.AO_FLOOR = 0.6  # the fill has its own shade (bake_fill): the paint keeps most of its colour for the sun
    objs = rest + [kit.join(still, "body_baked")]
    f35.bake_atlas(objs, baked, lambda o: kit.spread(o, WORTH))
    bake_fill(objs)


FLAT = ("fastener", "label", "bow_print", "needle", "fg_photo", "fg_photo_dim", "gauge_glass", "f15e_console_legend")
TWO_SIDED = ("cockpit_baked", "dial", "label", "f15e_yellow")


def split_glb(out, flat, two_sided):
    """The glb's nodes and faces for cockpit3d.gd's light: the baked faces in nodes of their own (the light through the canopy
    leaves them out), the thin parts too (no shadow of theirs), and front faces only but for sheets and prints seen from
    behind too (1 ms on the Iris Xe)."""
    doc, blob = glb_ktx2.read_glb(out)
    kit.own_node(doc, ("cockpit_baked",), "_baked")
    kit.one_sided(doc, two_sided)
    kit.own_node(doc, flat, "_flat", "_body")
    glb_ktx2.write_glb(out, doc, [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in doc["bufferViews"]])


def export(out):
    flat = Mats(flat=True)
    mats = Mats()
    build_all(mats)
    objs = [o for o in kit.scene().objects if o.type == 'MESH']
    kit.deselect()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target='MESH')
    eye = Vector((EYE_G[0], -EYE_G[2], EYE_G[1]))  # Blender: Z up, +Y nose
    k = Matrix.Translation(eye) @ Matrix.Scale(1.0 / PRESENT_SCALE, 4)
    for o in objs:
        o.matrix_world = k @ o.matrix_world
    kit.bake_transforms(objs)
    baked = [mats.panel, mats.housing, mats.rubber, mats.hood, mats.bezel, mats.frame, mats.grip, mats.seal,
             mats.floor] + [getattr(mats, n) for n in BAKE_ALSO]
    if not os.environ.get("NO_BAKE"):
        screens = list(SCREENS.values())
        if WEAR:
            objs += own_part(objs, "f15e_ufc_top")
            baked = wear([o for o in objs if o not in screens])
        mine = [o for o in objs if o not in screens and o.data.materials and all(m in baked for m in o.data.materials)]
        bake_joined(mine, [m for m in baked if any(m in list(o.data.materials) for o in mine)])
    swap = {getattr(mats, a): getattr(flat, a) for a in vars(mats) if a != "lens"}
    swap.update({mats.lens[key]: flat.lens[key] for key in mats.lens})
    for o in [o for o in kit.scene().objects if o.type == 'MESH']:
        for i, m in enumerate(o.data.materials):
            o.data.materials[i] = swap.get(m, m)
    named = dict(SCREENS)
    named.update(PRINTS)
    named["HUD_glass"] = bpy.data.objects["HUD_glass"]
    for node, (o, key, colour) in LAMPS.items():
        if node != "lamp_gear_transit_0":
            named[node] = o
    pivots = {}
    for node, rec in REG.items():
        pivots[kit.join([bpy.data.objects[p] for p in rec["parts"]], node)] = k @ rec["pivot"]
    gear_lamp = LAMPS["lamp_gear_transit_0"][0]
    moving = []
    for node, (parts, pivot, recs) in ANIMS.items():
        parts = [p for p in parts if p is not gear_lamp]
        o = kit.join(parts, node)
        pivots[o] = k @ pivot
        moving.append(o)
    stick_o = kit.join([o for o in kit.scene().objects if o.name.startswith("stickm_")], "side_stick")
    throttle = kit.join([o for o in kit.scene().objects if o.name.startswith("throttlem_")], "throttle")
    throttle_l = kit.join([o for o in kit.scene().objects if o.name.startswith("throttlel_")], "throttle_l")
    eject = kit.join([o for o in kit.scene().objects if o.name.startswith("ejectm_")], "EJECT_HANDLE")
    # FO-3's bow items, one node: cockpit3d.gd hangs it on the shell's canopy_frame, so they rise with the canopy (P2,
    # the canopy up, shows the windscreen's arch bare).
    bow = kit.join([o for o in kit.scene().objects if o.type == 'MESH' and o.name.startswith("bow_")], "bow_items")
    card = bpy.data.objects["compass_card"]
    pivots.update({stick_o: k @ Vector(STICK_FOOT)})
    moving += [bpy.data.objects[n] for n in OWN_NODES]
    moving += [stick_o, throttle, throttle_l, eject, bow] + [o for o in pivots if o not in moving and o is not stick_o]
    moving = list(dict.fromkeys(moving))
    for o in list(named.values()) + moving:
        vs = [v.co for v in o.data.vertices]
        at = pivots.get(o, (Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2)
        o.data.transform(Matrix.Translation(-at))
        o.location = at
    for name, o in named.items():
        o.name = o.data.name = name
    root = bpy.data.objects.new(NAME + "_cockpit3d", None)
    kit.scene().collection.objects.link(root)
    keep = set(named.values()) | set(moving) | {gear_lamp}
    body = kit.join([o for o in kit.scene().objects if o.type == 'MESH' and o not in keep], NAME + "_cockpit3d_body")
    for o in [body] + moving + list(named.values()):
        o.parent = root
    # The grips' switches ride on their grip (their place kept), a light on the canopy's frame or its button.
    for node, grip_ in (HOTAS | RIDES).items():
        o, g = bpy.data.objects[node], bpy.data.objects[grip_]
        o.parent = g
        o.matrix_parent_inverse = Matrix.Translation(-g.location)
    card.parent = bow  # the compass's card turns in its case on the canopy's frame
    card.matrix_parent_inverse = Matrix.Translation(-bow.location)
    handle = bpy.data.objects["gear_handle"]
    vs = [v.co for v in gear_lamp.data.vertices]
    c = (Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2
    gear_lamp.data.transform(Matrix.Translation(-c))
    gear_lamp.location = c - handle.location
    gear_lamp.parent = handle
    gear_lamp.name = gear_lamp.data.name = "lamp_gear_transit_0"
    for o in kit.scene().objects:
        o.select_set(True)
    tmp = out + ".png.glb"
    bpy.ops.export_scene.gltf(filepath=tmp, export_format='GLB', export_yup=True, use_selection=True,
                              export_apply=True, export_lights=False, export_cameras=False, export_image_format='AUTO')
    doc, blob = glb_ktx2.read_glb(tmp)
    for m in doc["materials"]:
        if m["name"] == "cockpit_baked":
            m["pbrMetallicRoughness"]["baseColorFactor"] = [1 / f35.ATLAS_GAIN] * 3 + [1.0]
        if m["name"] == "f15e_console_legend":
            m["pbrMetallicRoughness"]["baseColorFactor"] = [FACE_FACTOR] * 3 + [1.0]
        if m["name"] == "f15e_arch":
            m["pbrMetallicRoughness"]["baseColorFactor"] = [arch.TEX_FACTOR] * 3 + [1.0]
        if m["name"] == "lever_grey":
            m["pbrMetallicRoughness"]["baseColorFactor"] = [LEVER_FACTOR] * 3 + [1.0]
    glb_ktx2.write_glb(tmp, doc, [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
                                  for v in doc["bufferViews"]])
    if os.environ.get("KEEP_PNG"):  # a research render's copy (Blender cannot read the KTX2 textures)
        import shutil
        shutil.copy(tmp, os.environ["KEEP_PNG"])
    if os.environ.get("NO_BAKE"):
        os.replace(tmp, out)
    else:
        glb_ktx2.convert(tmp, out, uastc_all=True,
                         keep_mats=KEEP_PNG)
        os.remove(tmp)

    def lens(key):
        return [round(c, 3) for c in
                flat.lens[key].node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value[:3]]
    meta = {"source": f"ours, tools/{NAME}/cockpit3d.py --glb", "eye": [round(v, 5) for v in EYE_G],
            "shell": SHELL, "shell_tint": SHELL_TINT,
            # Looking back (terrain_view.gd LOOK_BACK_LEAN): aside past the headrest (FlightGear's, its front 4 to 14 cm
            # behind the eye), up and forward, m.
            "lean_forward": [-0.10, -0.30], "look_back": [0.15, 0.1, -0.1], "scale": 1.0 / PRESENT_SCALE,
            "day_fill": DAY_FILL, "day_fills": DAY_FILLS, "canopy_light": CANOPY_LIGHT, "baked_fill": "cockpit_baked",
            "night_flood": [round(c * NIGHT_FLOOD, 3) for c in FLOOD_RGB],
            "night_atlas": f35.NIGHT_ATLAS,
            # the arch and the fuel selector as the plain colours beside them (at NIGHT_ATLAS they outshone them)
            "night_fills": {"f15e_arch": 1.2, "lever_grey": 1.2, "cockpit_baked": 2.2},
            "pixel_lit": ["cockpit_baked", "m0", "m1"],  # the large faces and the shell (its seat); the rest is lit per vertex
            "night_glow": {"label": [0.18, 0.6, 0.25], "f15e_console_legend": CONSOLE_GLOW},
            "lamps": {node: {"key": key, "hide": key == "hud_bit", "colour": lens(colour)}
                      for node, (o, key, colour) in LAMPS.items()},
            "animations": {
                "side_stick": [{"prop": "controls/flight/elevator", "centre": [0, 0, 0], "axis": [-1, 0, 0],
                                "factor": STICK_DEG, "offset": 0.0},
                               {"prop": "controls/flight/aileron", "centre": [0, 0, 0], "axis": [0, 0, -1],
                                "factor": STICK_DEG, "offset": 0.0}],
                # each lever its own: -0.3 at OFF, aft of IDLE (cockpit3d.gd _levers)
                **{node: [{"type": "translate", "prop": "f15i/throttle/" + side, "axis": [0, 0, -1],
                           "table": [[-0.3, -1.6 * THROTTLE_AFT / PRESENT_SCALE],
                                     [0.0, -THROTTLE_AFT / PRESENT_SCALE], [0.74, 0.0],
                                     [0.75, THROTTLE_AB * 0.4 / PRESENT_SCALE],
                                     [1.0, THROTTLE_AB / PRESENT_SCALE]]}]
                   for node, side in (("throttle", "r"), ("throttle_l", "l"))}}}
    if SHELL_CUT:
        ex, ey, ez = EYE_G  # the boxes in the shell's frame (glTF)
        meta["shell_cut"] = [[round(v, 4) for v in at] for (x0, y0, z0), (x1, y1, z1) in SHELL_CUT
                             for at in ((ex + x0, ey + z0, ez - y1), (ex + x1, ey + z1, ez - y0))]
    for node, (parts, pivot, recs) in ANIMS.items():
        meta["animations"][node] = recs
    # The grips' switches and the key commands that press them (keys.json `press`: [command] or [command, p1]); the
    # wheel turns by the sign of its command's p2 (cockpit3d.gd _hotas).
    meta["hotas"] = {node: {"prop": "f15i/hotas/" + node[6:], "held": HOTAS_KEYS[node[6:]],
                            "turn": node == "hotas_ant_elev"} for node in HOTAS}
    # The displays lit and blank (cockpit3d.gd _blank_screens): no F-15 format is built yet (the MPDs' and MPCD's,
    # phase 4a; the UFC's LCD pages, open; the engine monitor display's). Their glow: the CRTs' (MPDs) a faint green
    # black, the colour MPCD's neutral, the EMD backlit grey-green (inferred), the UFC P1's maroon.
    meta["blank"] = {"MPD_L": [0.06, 0.12, 0.07], "MPD_R": [0.06, 0.12, 0.07], "MPCD": [0.06, 0.06, 0.07],
                     "EMD": [0.09, 0.11, 0.09]}
    meta["readouts"] = READOUTS
    meta["emer_gen_lit"] = ["MPCD", "EMD"]  # all that stays lit on the emergency generator alone (docs/f15i.md)
    meta["blank_power"] = {n: f"f15i/power/{n.lower()}" for n in PLACES.get("power", {})}  # each lit by its rocker too
    meta["blank"]["UFC_LCD"] = [0.14, 0.05, 0.072]  # P1: the UFC's windows dark maroon, their floor ~35/11/16 of 255 under dim text, the bars ~38/28/28, glass and bars close in tone (review 28: [0.16, 0.072, 0.10] read as one red block at half size)
    # Dark glass (P1's unlit faces read dark grey-green, not black, not the sky's blue): a faint, blurred clear-coat
    # sheen and the glow brighter toward the edge (cockpit3d.gd _blank_screens); a low specular, as at 0.12 (and a
    # clear coat of 0.25, at 0.1 still 14/25/26) the sky's reflection made the MPDs blue-teal (RGB 20/34/42).
    meta["hud_glass"] = [0.0, 0.0, 0.0, 0.05]  # P1: the combiner about 5 % darker than the sky beside it, neutral
    meta["blank_glass"] = {"clearcoat": 0.0, "clearcoat_roughness": 0.5, "centre": 0.8, "edge": 1.5,
                           "specular": 0.03}
    meta["controls"] = {}
    for node, rec in REG.items():
        meta["animations"][node] = [dict({"prop": rec["control"]["prop"]} if rec["control"] else {}, **a)
                                    for a in rec["anim"]]
        if rec["control"]:
            meta["controls"][node] = rec["control"]
    # The master caution and fire push-lights pressed while held; the ejection handles pulled.
    into = f35.gltf((fo3(375, 609).to_3x3() @ Vector((0, 0, -1))).normalized())
    for node, prop in (("lamp_master_caution_0", "f15i/master-caution-push"), ("lamp_eng_fire_0", "f15i/fire-push-l"),
                       ("lamp_eng_fire_1", "f15i/fire-push-r"), ("lamp_amad_fire", "f15i/amad-push")):
        meta["animations"][node] = [{"type": "translate", "prop": prop, "axis": into,
                                     "factor": f35.PUSH_M / PRESENT_SCALE, "offset": 0.0}]
        meta["controls"][node] = {"prop": prop, "mode": "push", "press": 1.0, "rest": 0.0, "modelled": 0.0}
    meta["animations"]["EJECT_HANDLE"] = [{"type": "translate", "prop": "f15i/seat/eject", "axis": [0, 1, 0],
                                           "factor": f35.PULL_M / PRESENT_SCALE, "offset": 0.0}]
    meta["controls"]["EJECT_HANDLE"] = {"prop": "f15i/seat/eject", "mode": "push", "press": 1.0, "rest": 0.0,
                                        "modelled": 0.0}
    json.dump(meta, open(os.path.splitext(out)[0] + ".json", "w"), indent=1)
    if NAME == "f15i" and not os.environ.get("NO_BAKE"):
        split_glb(out, FLAT, TWO_SIDED)
    tris = sum(len(p.vertices) - 2 for o in kit.scene().objects if o.type == 'MESH' for p in o.data.polygons)
    print("COCKPIT3D", out, "triangles", tris, "bytes", os.path.getsize(out), "materials", len(body.data.materials))


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if PREVIEW:
        mats = Mats()
        build_all(mats)
        preview(PREVIEW, mats)
        return
    export(sys.argv[sys.argv.index("--glb") + 1])


if __name__ == "__main__":
    main()
