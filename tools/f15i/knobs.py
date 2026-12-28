"""The F-15's switches, knobs and handles (docs/f15i.md §4.1 "The handles, levers and switch types"): the shapes the F-15E's
and F-15C's front cockpit photos and the TO's figures show, for the Ra'am's and the Baz's builders. cockpit3d.py puts
toggle() and rotary_knob() in place of the F-35I's (f35.put_toggle, f35.put_rotary call them), each control's shape by
its node's name. Metres, each part about its own frame: x right, y up the panel, z out of it."""
import math

import bmesh
import bpy
import kit
from mathutils import Matrix, Vector

# Each toggle's lever, by its node (the F-15E's console pages FO-2 and the right console's; the engine panel's, the brake
# hold's and the oxygen regulator's from a photo of a front cockpit): LOCK a lever-lock's thick sleeve, pulled out to
# move it; PADDLE a flat plate; SLOT a flat lever in a slot, its colour; HOOK the arresting hook's. The rest are bats.
LOCK = {"CAS_YAW", "CAS_ROLL", "CAS_PITCH", "ANTI_SKID", "RAMP_L", "RAMP_R", "FUEL_DUMP", "SLIPWAY", "TF_RADAR", "RDR_ALT",
        "NAV_FLIR", "RIC_CRYPTO", "IFF_MODE4", "IFF_MASTER", "IFF_ANT_SEL", "ARMT_SAFETY_ORIDE", "ENG_CONTR_L",
        "ENG_CONTR_R", "EXT_PWR", "ANTI_ICE_WSHLD", "GEN_L", "GEN_R", "FIRE_EXT"}
PADDLE = {"FLAP", "LAND_TAXI", "EMER_GEN"}
SLOT = {"OXY_EMERG": "red_cap_bright", "OXY_100": "hud_mount", "OXY_SUPPLY": "regulator_green"}
HOOK = {"HOOK"}
LENGTH = {"bat": 0.0115, "lock": 0.0130, "paddle": 0.0120}  # (no longer: the legends behind them stay in sight)
# Each knob's shape: BAR a bar handle across a round base; FLUTED a scalloped rim; RING a numbered ring dial with a
# centre knob; CAP a plug or a connector's cap, no pointer. The rest are round with a chamfered top.
BAR = {"RADAR", "INS", "JTIDS", "AIR_SOURCE", "COMPASS_SLAVE", "LT_CONSOLE", "LT_INST"}
FLUTED = {"LT_UFC", "LT_CHART", "LT_WARN_CAUT", "LT_FLOOD", "TEWS_LAUNCH_VOL", "RIC_WPN", "RIC_TACAN"}
RING = {"COMPASS_LAT"}
CAP = {"OXY_COMM_OXY", "OXY_COMM_COMM", "AERP_KNOB"}


def loft(name, rings, mat, sharp=35.0):
    """The skin over `rings` (each the same number of points, counter-clockwise seen from the last ring), both ends
    capped; edges over `sharp` degrees stay sharp."""
    bm = bmesh.new()
    rows = [[bm.verts.new(p) for p in ring] for ring in rings]
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a)):
            bm.faces.new((a[i - 1], a[i], b[i], b[i - 1]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.loops.layers.uv.new("UVMap")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    me.shade_smooth()
    me.set_sharp_from_angle(angle=math.radians(sharp))
    return o


def turned(name, profile, mat, n=14, m=None, flutes=0, depth=0.0):
    """A turned part: `profile` [(radius, z)] about z (moved by `m`); `flutes` hollows `depth` m deep round it."""
    m = m or Matrix()
    a = [2 * math.pi * k / n for k in range(n)]
    cut = [depth * (0.5 - 0.5 * math.cos(flutes * t)) for t in a]
    return loft(name, [[m @ Vector(((r - c * (r > depth * 3)) * math.cos(t), (r - c * (r > depth * 3)) * math.sin(t), z))
                        for t, c in zip(a, cut)] for r, z in profile], mat)


def kind(node):
    for k, s in (("lock", LOCK), ("paddle", PADDLE), ("slot", SLOT), ("hook", HOOK)):
        if node in s:
            return k
    return "bat"


def toggle(name, x, y, mats, guard=None, z0=0.0, bat=None, lean=20, length=0.014, nut=0.0045, tip=0.0023):
    """A toggle switch: its hexagonal nut and threaded bushing, its lever by kind() leaning `lean` degrees up the panel
    (the parts `name`_bat and _tip move); `guard`: a cover over it in that colour, hinged at its foot."""
    k = kind(name[2:])
    at = Matrix.Translation((x, y, z0))
    lever = at @ Matrix.Translation((0, 0, 0.0036)) @ Matrix.Rotation(math.radians(-lean), 4, "X")
    metal = bat or mats.metal
    if k == "slot":  # a flat lever standing out of its slot
        kit.box(name + "_nut", (x, y, z0 + 0.0006), (0.0085, 0.028, 0.0012), mats.seal, bevel=0)
        m = getattr(mats, SLOT[name[2:]])
        s = kit.rounded_rect(0.0060, 0.0030, 0.0008, 2)
        loft(name + "_bat", [[lever @ Vector((u, v, z)) for u, v in s] for z in (-0.003, 0.0105)], m)
        s = kit.rounded_rect(0.0076, 0.0046, 0.0016, 2)
        loft(name + "_tip", [[lever @ Vector((u * f, v * f, z)) for u, v in s]
                             for z, f in ((0.0100, 0.85), (0.0110, 1.0), (0.0155, 1.0), (0.0165, 0.8))], m)
        return
    r = 0.0056 if nut >= 0.004 else nut * 1.2
    turned(name + "_nut", [(r, 0.0), (r, 0.0020), (r * 0.9, 0.0026)], mats.alu, 6, at)
    turned(name + "_bush", [(r * 0.62, 0.002), (r * 0.62, 0.0042), (r * 0.5, 0.0046)], mats.alu, 12, at)
    if nut < 0.004 or guard:  # a small panel's, or under its cover
        ln = min(length, 0.0075 if guard else 0.0105)
    else:
        ln = max(LENGTH.get(k, 0.0115), length)
    if k == "hook":  # a hooked grip, red-brown
        turned(name + "_bat", [(0.0018, -0.001), (0.0018, 0.006)], metal, 10, lever)
        arc = [(0.0, -0.006 * math.sin(t) + 0.001, 0.0135 - 0.0080 * math.cos(t)) for t in
               [math.radians(a) for a in range(0, 211, 30)]]
        o = kit.sweep(name + "_tip", mats.hook_brown, kit.rounded_rect(0.0070, 0.0042, 0.0018, 2), arc, ref=(1, 0, 0))
        o.data.transform(lever)
    elif k == "lock":  # a slim stem, its sleeve wide to a cone's shoulder
        turned(name + "_bat", [(0.0021, -0.001), (0.0021, ln * 0.35)], metal, 10, lever)
        turned(name + "_tip", [(0.0030, ln * 0.22), (0.0033, ln * 0.26), (0.0037, ln * 0.70), (0.0040, ln * 0.74),
                               (0.0038, ln * 0.80), (0.0020, ln), (0.0011, ln * 1.03)], metal, 14, lever)
    elif k == "paddle":  # a stem in a flat plate
        turned(name + "_bat", [(0.0018, -0.001), (0.0018, ln * 0.45)], metal, 10, lever)
        s = kit.rounded_rect(0.0100, 0.0034, 0.0012, 2)
        loft(name + "_tip", [[lever @ Vector((u * f, v * f, z)) for u, v in s]
                             for z, f in ((ln * 0.30, 0.6), (ln * 0.42, 1.0), (ln * 1.0, 1.0), (ln * 1.06, 0.86))], metal)
    else:  # a bat: a stem widening to its round end
        w = 0.0028 if nut >= 0.004 else 0.0021
        turned(name + "_bat", [(0.0012, -0.001), (0.0014, ln * 0.35), (w * 0.86, ln * 0.80)], metal, 10, lever)
        turned(name + "_tip", [(w * 0.86, ln * 0.80), (w, ln * 0.90), (w * 0.93, ln * 0.99), (w * 0.66, ln * 1.06),
                               (w * 0.25, ln * 1.09)], metal, 10, lever)
    if guard:
        for s in (-1, 1):
            kit.box(f"{name}_guard{s}", (x + s * 0.0076, y - 0.001, z0 + 0.0058), (0.0014, 0.022, 0.0116), guard, bevel=0.0005)
        # the cover's top, bent down over its free end, open round the lever's tip
        loft(name + "_guardbar", [[(x + u, y + v, z0 + z) for v, z in
                                   ((-0.012, 0.0107), (0.0082, 0.0107), (0.0082, 0.004), (0.0104, 0.004),
                                    (0.0104, 0.0120), (-0.012, 0.0120))] for u in (0.0082, -0.0082)], guard)


def pointer(name, mats, y0, y1, z, w=0.0011):
    """A white line in its black inlay on a knob's top (the line glows at night with the legends)."""
    kit.box(name + "_inlay", (0, (y0 + y1) / 2, z), (w * 2.4, y1 - y0 + 0.0006, 0.0006), mats.dial, bevel=0)
    kit.box(name + "_index", (0, (y0 + y1) / 2, z + 0.0003), (w, y1 - y0, 0.0005), mats.label, bevel=0)
    return [name + "_inlay", name + "_index"]


def rotary_knob(name, mats, r, h, mat, pointer=True, ribs=0, skirt=True):
    """A rotary's knob on its skirt (returns the parts that turn), shaped by its node (BAR ... CAP): on the consoles a
    square-ribbed one of the drawing's large knobs (`ribs` 8) that no table names is a bar handle."""
    node = name[2:]
    line = globals()["pointer"]
    if skirt:
        turned(name + "_skirt", [(r * 1.25, 0.0), (r * 1.25, 0.0014), (r * 1.1, 0.0022)], mats.bezel, 24)
    if node in CAP:
        turned(name, [(r * 0.95, 0.0), (r * 0.95, h * 0.35), (r * 1.15, h * 0.36), (r * 1.15, h * 0.8), (r, h * 0.95),
                      (r * 0.5, h)], mats.alu, 24, flutes=12, depth=0.0005)
        return [name]
    if node in RING:  # the ring's marks are the panel's print
        turned(name, [(r * 1.35, 0.0), (r * 1.35, 0.0030), (r * 1.2, 0.0040), (r * 0.72, 0.0042), (r * 0.70, h), (r * 0.6, h * 1.08)],
               mat, 32, flutes=16, depth=0.0006)
        return [name] + line(name, mats, r * 0.1, r * 0.62, h * 1.08)
    if node in BAR or (ribs == 8 and node not in FLUTED):
        turned(name, [(r * 1.08, 0.0014), (r * 1.08, h * 0.30), (r * 0.98, h * 0.42)], mat, 24)
        w, front, back, c = r * 0.40, r * 1.22, -r * 1.05, r * 0.22
        out = [(w, back + c), (w, front - r * 0.42), (r * 0.10, front), (-r * 0.10, front), (-w, front - r * 0.42), (-w, back + c),
               (-w + c * 0.8, back), (w - c * 0.8, back)]
        loft(name + "_bar", [[(x * f, y * f, z) for x, y in out]
                             for z, f in ((h * 0.30, 1.05), (h * 1.12, 1.0), (h * 1.25, 0.90))], mat)
        return [name, name + "_bar"] + line(name, mats, r * 0.02, r * 0.98, h * 1.25)
    fl = {"flutes": 10, "depth": r * 0.10} if node in FLUTED or ribs else {}
    turned(name, [(r, 0.0012), (r * 0.97, h * 0.86), (r * 0.86, h)], mat, 40 if fl else 24, **fl)
    return [name] + (line(name, mats, r * 0.12, r * 0.82, h) if pointer else [])


def oval(w, h, n=28, p=2.3):
    """A superellipse's outline [(x, y)], `w` by `h`."""
    return [(math.copysign(abs(math.cos(t)) ** (2 / p), math.cos(t)) * w / 2,
             math.copysign(abs(math.sin(t)) ** (2 / p), math.sin(t)) * h / 2) for t in (2 * math.pi * k / n for k in range(n))]


def pull_handle(name, mats, w, h, mat, stem=0.020, thick=0.008, p=2.3):
    """An emergency pull handle: an oval plate `w` by `h` on a round stem through its hexagonal nut (static). Returns the
    parts that move: `name` the plate, `name`_stem."""
    turned(name + "_nut", [(0.0105, 0.0), (0.0105, 0.0045), (0.0095, 0.0055)], mats.alu, 6)
    turned(name + "_stem", [(0.0048, 0.001), (0.0048, stem), (0.0075, stem + 0.0005), (0.0075, stem + 0.002)], mats.alu, 14)
    out = oval(w, h, p=p)
    loft(name, [[(x * f, y * f, stem + z * thick) for x, y in out]
                for z, f in ((0.0, 0.82), (0.12, 0.93), (0.35, 1.0), (0.65, 1.0), (0.88, 0.95), (1.0, 0.86))], mat, sharp=50)
    return [name, name + "_stem"]
