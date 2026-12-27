# The F-35I's 3D cockpit's own parts and paints (docs/f35i.md §4.6), built by cockpit3d.py --glb over the forms it
# shares with the 2D panel art: the worn paints, the seat with its cushions and harness, the grips, the pedestal's
# foot, the slats under the display, the bow's inner band and grab handles, the drilled canopy frame, the footwell.
# After the public-domain photos of docs/f35i.md §5 and the user's simulator photo; `c` is the calling builder
# (cockpit3d.py run as the script), set by its export_glb.
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import kit

c = None
# name: (colour, roughness, wear, blotch). The structure mid grey, the inserts, hood, bow and seat black (the photos).
PAINTS = {
    "housing": ((0.063, 0.0675, 0.071), 0.54, 0.45, 0.22), "panel": ((0.034, 0.038, 0.043), 0.60, 0.6, 0.4),
    "plate": ((0.0135, 0.0140, 0.0148), 0.48, 0.6, 0.5), "bezel": ((0.0131, 0.0136, 0.0143), 0.38, 0.9, 0.5),
    "frame": ((0.0125, 0.0129, 0.0135), 0.46, 0.8, 0.8), "hood": ((0.0165, 0.0185, 0.0205), 0.88, 0.25, 0.7),
    "floor": ((0.024, 0.0245, 0.0255), 0.78, 1.0, 0.4), "grip": ((0.0120, 0.0123, 0.0128), 0.42, 0.3, 0.4),
    "rubber": ((0.0110, 0.0112, 0.0118), 0.85, 0.2, 0.5), "heel": ((0.056, 0.060, 0.066), 0.55, 1.0, 0.5),
    "leather": ((0.0115, 0.0115, 0.0120), 0.40, 0.25, 0.5), "webbing": ((0.0170, 0.0172, 0.0175), 0.72, 0.15, 0.3),
    "buckle": ((0.150, 0.155, 0.160), 0.34, 0.5, 0.2)}
CLOTH = ((0.0085, 0.0085, 0.0088), (0.034, 0.033, 0.032))  # the seat's knit cloth: its holes, its threads
KNIT = 0.0055  # its mesh (m)


def materials(m, flat, k):
    """The paints on `m` (cockpit3d.Mats): `flat` plain colours, else worn for the bake of a model at 1 / `k` size."""
    for name, (colour, rough, wear, blotch) in PAINTS.items():
        setattr(m, name, kit.material(name, colour, roughness=rough) if flat else
                kit.painted_metal("adir_" + name, colour, rough, wear, k, blotch))
    m.cloth = kit.material("seat_cloth", CLOTH[1], roughness=0.92)
    if not flat:
        nt = m.cloth.node_tree
        geo, sep, up, flat2, vor, ramp, mix = (nt.nodes.new("ShaderNode" + t) for t in (
            "NewGeometry", "SeparateXYZ", "Math", "CombineXYZ", "TexVoronoi", "MapRange", "Mix"))
        vor.voronoi_dimensions = '2D'
        vor.inputs["Scale"].default_value, vor.inputs["Randomness"].default_value = k / KNIT, 0.12
        up.operation = 'SUBTRACT'  # along the pan, then up the back and the head pad
        ramp.inputs["From Min"].default_value, ramp.inputs["From Max"].default_value = 0.22, 0.48
        mix.data_type = 'RGBA'
        mix.inputs["A"].default_value, mix.inputs["B"].default_value = (*CLOTH[0], 1), (*CLOTH[1], 1)
        nt.links.new(geo.outputs["Position"], sep.inputs["Vector"])
        nt.links.new(sep.outputs["Z"], up.inputs[0])
        nt.links.new(sep.outputs["Y"], up.inputs[1])
        nt.links.new(sep.outputs["X"], flat2.inputs["X"])
        nt.links.new(up.outputs["Value"], flat2.inputs["Y"])
        nt.links.new(flat2.outputs["Vector"], vor.inputs["Vector"])
        nt.links.new(vor.outputs["Distance"], ramp.inputs["Value"])
        nt.links.new(ramp.outputs["Result"], mix.inputs["Factor"])
        nt.links.new(mix.outputs["Result"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    mk = kit.material
    m.alu = mk("fastener", (0.072, 0.074, 0.078), roughness=0.34)  # dull metal: as a mirror it took the sky's blue
    m.metal = mk("switch", (0.16, 0.16, 0.17), roughness=0.34)
    m.knob = mk("knob", (0.022, 0.023, 0.025), roughness=0.38)
    m.hub = mk("gear_hub", (0.150, 0.162, 0.175), roughness=0.42)  # the rotaries' and rockers' light grey
    m.wheel = mk("gear_knob", (0.0125, 0.0125, 0.0130), roughness=0.5)
    m.red = mk("guard_red", (0.36, 0.018, 0.014), roughness=0.45)
    m.pale = mk("handle_pale", (0.33, 0.345, 0.35), roughness=0.5)
    m.brass = mk("knob_brass", (0.16, 0.105, 0.055), metallic=0.6, roughness=0.35)
    m.danger = mk("placard_red", (0.36, 0.015, 0.02), roughness=0.5)


def baked(m):
    """The materials the atlas bakes, over cockpit3d.py's."""
    return [m.plate, m.heel, m.leather, m.webbing, m.buckle, m.cloth]


# --- the seat -----------------------------------------------------------------------------------------------------


def pad(name, m, line, h, mats, crown, soft=0.016, side=None, step=0.022):
    """A cushion in frame `m`: the outline `line` [(x, y)] `h` thick up to z 0, its top edge `soft` round, its top
    raised by `crown(x, y)`; cloth on top, leather round its sides, a piping along the seam."""
    bm = bmesh.new()
    low = bm.faces.new([bm.verts.new((x, y, -h)) for x, y in line])
    top = bmesh.ops.extrude_face_region(bm, geom=[low])["geom"]
    bmesh.ops.translate(bm, vec=(0, 0, h), verts=[v for v in top if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges if all(v.co.z > -1e-5 for v in e.verts)], offset=soft, segments=3,
                    profile=0.5, affect='EDGES')
    xs, ys = zip(*line)
    for axis, vals in ((0, xs), (1, ys)):
        for v in np.arange(min(vals) + step, max(vals), step):
            at, no = Vector((0, 0, 0)), Vector((0, 0, 0))
            at[axis], no[axis] = v, 1.0
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=no)
    for v in bm.verts:
        k = min(max((v.co.z + soft * 1.2) / (soft * 1.2), 0.0), 1.0)
        v.co.z += k * (crown(v.co.x, v.co.y) + 0.0010 * math.sin(61 * v.co.x + 23 * v.co.y) * math.sin(47 * v.co.y))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        f.smooth = True
        f.material_index = 0 if f.calc_center_median().z > -soft * 0.75 else 1
    o = c._mesh(name, bm, mats.cloth)
    o.data.materials.append(side or mats.leather)
    o.matrix_world = m
    bead = [(0.0024 * math.cos(t), 0.0024 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 6, endpoint=False)]
    c.placed(m, lambda: kit.sweep(name + "_piping", mats.leather, bead, [(x, y, -soft * 0.8) for x, y in line + line[:1]],
                                  ref=(0, 0, 1)))


def arc(x, y, r, a0, a1, n=7):
    return [(x + r * math.cos(a), y + r * math.sin(a)) for a in np.linspace(math.radians(a0), math.radians(a1), n)]


def strap(name, mats, pts, w=0.044, n=18, ref=(0, 0, 1)):
    """A webbing strap `w` wide along `pts`, its stitched edges a hair proud."""
    path = c.spline(pts, n)
    kit.sweep(name, mats.webbing, kit.rounded_rect(w, 0.0026, 0.0010), path, ref=ref)
    for s in (-1, 1):
        kit.sweep(f"{name}_edge{s}", mats.webbing, [(u + s * (w / 2 - 0.003), v) for u, v in
                                                    kit.rounded_rect(0.003, 0.0040, 0.0010)], path, ref=ref)


def buckle(name, m, mats, w=0.052, h=0.040):
    """A strap's fitting in frame `m`: a rounded grey plate with its dark slot and a roller bar."""
    c.pbox(m, name, 0, 0, w, h, 0, 0.005, mats.buckle, bevel=0.0022)
    c.pbox(m, name + "_slot", 0, h * 0.22, w * 0.72, h * 0.22, 0.0046, 0.0056, mats.seal, bevel=0)
    c.placed(m, lambda: kit.cyl(name + "_bar", (0, -h * 0.30, 0.006), 0.0035, w * 0.8, mats.buckle, rot=(0, 90, 0),
                                verts=12))


def cushion(mats):
    """The pan's cushion: two thigh bolsters either side of the cut-out where the firing handle stands (the user's
    simulator photo, the CF-1 and egress photos), and the lap straps lying on it."""
    y0, z0 = c.SRP
    pan = Matrix.Translation((0, y0, z0)) @ Matrix.Rotation(math.radians(c.PAN_DEG), 4, 'X')
    w, d = 0.229, c.SEAT_DEPTH
    line = (arc(w - 0.055, 0.055, 0.055, -90, 0) + arc(w - 0.030, d - 0.030, 0.030, 0, 90)
            + arc(0.092, d - 0.026, 0.026, 90, 150) + arc(0.0, d - 0.105, 0.040, -20, -160, 11)
            + arc(-0.092, d - 0.026, 0.026, 30, 90) + arc(-w + 0.030, d - 0.030, 0.030, 90, 180)
            + arc(-w + 0.055, 0.055, 0.055, 180, 270))

    def crown(x, y):
        thigh = 0.013 * math.exp(-((abs(x) - 0.125) / 0.062) ** 2) * min(y / 0.25, 1.0)
        seam = 0.004 * math.exp(-((y - 0.235) / 0.006) ** 2) * math.exp(-(x / 0.10) ** 6)
        return thigh + 0.006 * math.sin(math.pi * y / d) - seam
    pad("seat_cushion", pan, line, 0.058, mats, crown)
    for s in (-1, 1):
        c.placed(pan, lambda: strap(f"seat_lap{s}", mats, [(s * 0.224, -0.010, 0.030), (s * 0.206, 0.050, 0.024),
                                                          (s * 0.160, 0.130, 0.0165), (s * 0.120, 0.205, 0.0185),
                                                          (s * 0.092, 0.255, 0.0185)]))
        turn = math.degrees(math.atan2(s * 0.04, 0.075))
        buckle(f"seat_lap_buckle{s}", pan @ Matrix.Translation((s * 0.090, 0.262, 0.018)) @ Matrix.Rotation(
            math.radians(turn), 4, 'Z'), mats)


# The back from the pan's rear up to the head box, in the view over the shoulder: the head box stands back from its
# real place (bc.py SEAT_BACK: the camera stays at the eye when the head turns), and the back leans to meet it.
BACK_FOOT, BACK_TOP, HEAD_Y = (-0.135, -0.800), (-0.800, -0.265), -0.905


def back(mats):
    (ya, za), (yb, zb) = BACK_FOOT, BACK_TOP
    ln = math.hypot(yb - ya, zb - za)
    up, out = Vector((0, yb - ya, zb - za)) / ln, Vector((0, zb - za, ya - yb)) / ln  # up the back, out of it
    m = Matrix((up.cross(out), up, out)).transposed().to_4x4()
    m.translation = (0, ya, za)
    w, t = 0.200, 0.165
    line = (arc(w - 0.04, 0.04, 0.04, -90, 0) + arc(t - 0.05, ln - 0.05, 0.05, 0, 90)
            + arc(-t + 0.05, ln - 0.05, 0.05, 90, 180) + arc(-w + 0.04, 0.04, 0.04, 180, 270))
    m = m @ Matrix.Translation((0, 0, 0.055))
    pad("seat_backpad", m, line, 0.055, mats,
        lambda x, y: 0.012 * math.exp(-((abs(x) - 0.12) / 0.05) ** 2) + 0.008 * math.sin(math.pi * y / ln)
        - 0.005 * math.exp(-((y - ln * 0.62) / 0.007) ** 2))
    c.pbox(m, "seat_shell", 0, ln / 2, 0.45, ln + 0.04, -0.085, -0.052, mats.frame, bevel=0.012)
    for s in (-1, 1):  # the shell's raised sides, the shoulder straps and their fittings
        c.pbox(m, f"seat_shell_side{s}", s * 0.222, ln / 2, 0.018, ln + 0.02, -0.085, -0.005, mats.frame, bevel=0.008)
        c.placed(m, lambda: strap(f"seat_shoulder{s}", mats, [(s * 0.045, ln + 0.045, -0.01), (s * 0.050, ln - 0.03, 0.012),
                                                             (s * 0.075, ln * 0.70, 0.016), (s * 0.110, ln * 0.45, 0.024),
                                                             (s * 0.135, ln * 0.22, 0.020)], w=0.046))
        buckle(f"seat_shoulder_buckle{s}", m @ Matrix.Translation((s * 0.112, ln * 0.43, 0.025)) @ Matrix.Rotation(
            math.radians(s * 14), 4, 'Z'), mats, w=0.060, h=0.048)
    # The decks either side of the seat from the consoles' ends back to the aft deck (bc.py DECK), a screwed plate on
    # each (inferred: the photos show dark boxes there).
    for s in (-1, 1):
        kit.box(f"aft_side{s}", (s * 0.352, -0.63, -0.60), (0.215, 0.52, 0.30), mats.panel, bevel=0.008)
        c.insert(c.top_m(s * 0.352, -0.60, -0.45), f"aft_side_plate{s}", 0, 0, 0.150, 0.26, 0.0, mats, screws=6)
    # The head box: a black case tapering to its top, its big pad in the seat's cloth, the red DANGER placard and its
    # yellow and black stripes on each side, the canopy breakers on top, the guide rails behind.
    y = HEAD_Y
    pts = [(s * hw, yy, z) for s in (-1, 1) for hw, yy, z in ((0.150, y, -0.29), (0.150, y - 0.20, -0.29), (0.150, y, 0.10),
                                                              (0.150, y - 0.20, 0.10), (0.115, y, 0.205),
                                                              (0.115, y - 0.17, 0.205))]
    c.hull("seat_headbox", pts, mats.frame, bevel=0.012)
    hm = Matrix.Translation((0, y + 0.045, -0.02)) @ Matrix.Rotation(math.radians(90), 4, 'X') @ Matrix.Rotation(
        math.pi, 4, 'Y')
    half, top = 0.128, 0.165
    line = (arc(half - 0.05, -0.15 + 0.05, 0.05, -90, 0) + arc(half - 0.06, top - 0.06, 0.06, 0, 90)
            + arc(-half + 0.06, top - 0.06, 0.06, 90, 180) + arc(-half + 0.05, -0.15 + 0.05, 0.05, 180, 270))
    pad("seat_headpad", hm, line, 0.05, mats, lambda x, yy: 0.014 * math.exp(-((abs(x) - 0.075) / 0.035) ** 2)
        - 0.004 * math.exp(-((yy - 0.02) / 0.006) ** 2), soft=0.02)
    for s in (-1, 1):
        sm = Matrix(((0, 0, s, s * 0.1505), (s, 0, 0, y - 0.10), (0, 1, 0, -0.04), (0, 0, 0, 1)))
        c.pbox(sm, f"seat_danger{s}", 0, 0, 0.060, 0.130, 0, 0.0012, mats.danger, bevel=0)
        c.placed(sm @ Matrix.Translation((0, -0.022, 0.0012)), lambda: c.stripes(f"seat_danger_bars{s}", 0.040, mats))
        c.lab(sm @ Matrix.Translation((0, 0.030, 0.0012)), "DANGER", 0, 0, mats, size=0.0125)
        kit.cyl(f"seat_breaker{s}", (s * 0.06, y - 0.06, 0.225), 0.008, 0.055, mats.frame, rot=(-20, 0, 0), verts=12)
        kit.box(f"seat_rail{s}", (s * 0.168, y - 0.12, -0.25), (0.028, 0.06, 0.74), mats.frame, bevel=0.006)
        kit.cyl(f"seat_rail_rod{s}", (s * 0.192, y - 0.10, -0.25), 0.010, 0.70, mats.bezel, rot=(0, 0, 0), verts=14)


# --- the panels ---------------------------------------------------------------------------------------------------


def slats(mats):
    """Black fins under the display either side of the pedestal, and the ribbed bar across their feet (the user's
    simulator photo)."""
    for s in (-1, 1):
        for k in range(6):
            c.face_box(f"slat{s}_{k}", s * (0.118 + 0.022 * k), -0.405, 0.007, 0.104, -0.006, mats.plate, d0=-0.030,
                       bevel=0.0015)
        for k in range(3):
            c.face_box(f"slat_bar{s}_{k}", s * 0.174, -0.432 - 0.009 * k, 0.130, 0.006, -0.002, mats.plate, d0=-0.030,
                       bevel=0.0015)


def pedestal_foot(mats):
    """The pedestal under the radios: its screwed access plate, the foot tapering in under it with a turned knob and a
    round port (the photos; what they do is open); the PEDAL ADJ handle in its recess on the left (controls())."""
    z0 = -0.55
    m = c.pane(0, z0, c.PED_D)
    v = lambda z: (z - z0) * c.FZ  # noqa: E731
    half, foot = c.PED_W / 2, 0.056
    c.prism("pedestal_foot", [(-foot, v(-0.634)), (foot, v(-0.634)), (half, v(-0.576)), (half, v(-0.487)),
                              (-half, v(-0.487)), (-half, v(-0.576))], m, -0.09, -0.001, mats.housing, bevel=0.005)
    pu, pv = 0.013, v(-0.530)
    c.pbox(m, "pedestal_seam", pu, pv, 0.140, 0.076, -0.002, -0.0004, mats.seal, bevel=0)
    c.pbox(m, "pedestal_access", pu, pv, 0.137, 0.073, -0.002, 0.0012, mats.housing, bevel=0.001)
    for i, (a, b) in enumerate(((-1, -1), (0, -1), (1, -1), (-1, 1), (0, 1), (1, 1))):
        c.pscrew(m, f"pedestal_access_scr{i}", pu + a * 0.061, pv + b * 0.030, 0.0012, mats, r=0.0026)
    c.placed(c.pane(-0.046, -0.590, c.PED_D), lambda: (
        kit.cyl("pedestal_knob_ring", (0, 0, 0.001), 0.0125, 0.003, mats.bezel, rot=(0, 0, 0), verts=24),
        kit.cyl("pedestal_knob", (0, 0, 0.007), 0.0085, 0.012, mats.brass, rot=(0, 0, 0), verts=24)))
    c.placed(c.pane(0.012, -0.598, c.PED_D), lambda: (
        kit.box("pedestal_port", (0, 0, 0.001), (0.046, 0.046, 0.005), mats.housing, bevel=0.002),
        kit.cyl("pedestal_port_ring", (0, 0, 0.0045), 0.0185, 0.005, mats.buckle, rot=(0, 0, 0), verts=28),
        kit.cyl("pedestal_port_hole", (0, 0, 0.0065), 0.0145, 0.002, mats.seal, rot=(0, 0, 0), verts=28),
        kit.box("pedestal_port_bar", (0, 0, 0.0075), (0.026, 0.004, 0.002), mats.buckle, rot=(0, 0, 25), bevel=0)))


def pedal_adj(mats):
    """The PEDAL ADJ handle: a pale oval grip lettered up its length, in a dark recess on the pedestal's left edge (the
    mock-up's and the simulator's photos)."""
    m = c.pane(-0.083, -0.532, c.PED_D)
    c.pbox(m, "pedal_adj_recess", 0, 0, 0.026, 0.066, -0.004, -0.0002, mats.seal, bevel=0.001)
    oval = [(0.0098 * math.cos(a), 0.0275 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 28, endpoint=False)]
    c.prism("c_PEDAL_ADJ", oval, m, 0.005, 0.013, mats.pale, bevel=0.0018)
    c.pbox(m, "c_PEDAL_ADJ_stem", 0, 0, 0.008, 0.016, -0.004, 0.006, mats.knob, bevel=0.001)
    word = c.lab(m @ Matrix.Translation((0, 0, 0.013)) @ Matrix.Rotation(math.radians(90), 4, 'Z'), "PEDAL ADJ", 0, 0,
                 mats, size=0.0062)
    word.data.materials[0] = mats.knob
    c.put_push("PEDAL_ADJ", m, mats, "f35i/pedals/adjust", pull=True, travel=c.PULL_M,
               parts=["c_PEDAL_ADJ", "c_PEDAL_ADJ_stem", word.name])


def deck_screws(mats):
    """The consoles' decks screwed down along their edges, a seam across each (the mock-up's photo)."""
    for s in (-1, 1):
        for i, y in enumerate(np.arange(-0.34, 0.44, 0.078)):
            c.pscrew(c.top_m(s * 0.2635, y, c.CZ - 0.005), f"deck_scr{s}_{i}", 0, 0, 0, mats, r=0.0026)
        for y in (-0.262, 0.052, 0.352):
            c.pbox(c.top_m(s * 0.3625, y, c.CZ - 0.005), f"deck_seam{s}{y}", 0, 0, 0.212, 0.0014, -0.001, 0.0003, mats.seal,
                   bevel=0)


def hood_sensor(mats, y, z):
    """The low black case on the hood's deck, a stub beside it (the CF-1 and mock-up photos; its job is open)."""
    c.hull("hood_sensor", [(s * a, y + b, z + h) for s in (-1, 1) for a, b, h in (
        (0.050, -0.030, -0.002), (0.050, 0.030, -0.002), (0.036, -0.016, 0.011), (0.036, 0.022, 0.011))], mats.plate, bevel=0.002)
    kit.cyl("hood_stub", (0.072, y + 0.008, z + 0.005), 0.005, 0.014, mats.plate, rot=(0, 0, 0), verts=14)


def wall_plates(mats):
    """Screwed black plates on the side walls under the sill, between the controls there (the photos' walls; the
    plates' sizes inferred)."""
    for s, y, w in ((-1, 0.335, 0.150), (1, 0.300, 0.190), (1, 0.090, 0.150)):
        c.insert(c.wall_m(s * 0.4555, y, c.CZ + 0.078, s), f"wall_plate{s}{y}", 0, 0, w, 0.070, 0.0, mats, screws=6)


def bow(mats, path):
    """The canopy's bow: a heavy black arch, its thinner inner band toward the pilot, bolts along it, and a grab
    handle on each leg over the sill (S5; the simulator photos)."""
    kit.sweep("canopy_arch", mats.frame, c.ARCH_BAND, path, ref=(0, 1, 0))
    mid = sum((Vector(p) for p in path), Vector()) / len(path)
    # 2 mm into the arch, square to its line, its edge toward the pilot
    inner = []
    for i, p in enumerate(path):
        q = Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])
        into = Vector((-q.z, 0, q.x)).normalized()
        into = into if into.dot(Vector((p[0], 0, p[2] + 0.45))) < 0 else -into
        inner.append(tuple(Vector(p) + into * 0.0255 + Vector((0, -0.004, 0))))
    kit.sweep("canopy_arch_inner", mats.rubber, kit.rounded_rect(0.010, 0.040, 0.004), inner, ref=(0, 1, 0))
    n = len(path)
    for i in range(3, n - 3, 3):
        p, q = Vector(path[i]), (Vector(path[i + 1]) - Vector(path[i - 1])).normalized()
        face = q.cross(Vector((mid.x, p.y, -0.39)) - p).normalized()  # square to the arch's plane
        face = face if face.y < 0 else -face
        rot = [math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(face).to_euler()]
        c.screw_head(f"canopy_arch_bolt{i}", p + face * 0.0352, 0.0034, rot, mats.alu)
    for s in (-1, 1):
        leg = [Vector(p) for p in path if p[0] * s > 0 and -0.31 < p[2] < -0.15]
        leg.sort(key=lambda p: p.z)
        lift = lambda p, d: p + Vector((-s * d, -0.044, 0))  # noqa: E731
        pts = [leg[0] + Vector((0, -0.020, 0)), lift(leg[0], 0.024)] + [lift(p, 0.030) for p in leg[1:-1]] + [
            lift(leg[-1], 0.024), leg[-1] + Vector((0, -0.020, 0))]
        kit.sweep(f"canopy_arch_handle{s}", mats.rubber, kit.rounded_rect(0.011, 0.014, 0.005),
                  c.spline([tuple(p) for p in pts], 26), ref=(0, 1, 0))
        for k, p in enumerate((leg[0], leg[-1])):
            kit.box(f"canopy_arch_lug{s}{k}", p + Vector((-s * 0.004, -0.031, 0)), (0.018, 0.010, 0.022), mats.frame,
                    bevel=0.004)


def drilled(mats, s, rail):
    """The canopy's frame drilled between its bolts, and its latches' brackets (the CF-1 photo)."""
    for i, p in enumerate(rail[3:-6:3]):
        kit.cyl(f"canopy_rail_hole{s}_{i}", (p[0] - s * 0.0305, p[1], p[2] + 0.004), 0.0070, 0.0012, mats.boot,
                rot=(0, 90, 0), verts=16)
    for i, k in enumerate((14, 26, 38)):
        p = rail[k]
        kit.box(f"canopy_rail_latch{s}{i}", (p[0] - s * 0.034, p[1], p[2] - 0.022), (0.010, 0.050, 0.030), mats.frame,
                bevel=0.003)
        kit.cyl(f"canopy_rail_latch_pin{s}{i}", (p[0] - s * 0.041, p[1], p[2] - 0.022), 0.006, 0.006, mats.alu,
                rot=(0, 90, 0), verts=14)


# --- the grips ----------------------------------------------------------------------------------------------------

# cockpit3d.py's STICK_GRIP with the head as wide as the mock-up's, and the throttle's broad flat-sided body under the
# palm, its angular head inboard for the thumb (the mock-up's, the CF-1's and the simulator's photos).
STICK_WIDE = (1.0, 1.0, 1.02, 1.05, 1.08, 1.1, 1.1, 1.1, 1.12, 1.24, 1.34, 1.38, 1.38, 1.34, 1.3, 1.2)
THROTTLE_GRIP = ((0.000, 6, 0.0280, 0.040, 0.046, 0, 6.0), (0.006, 6, 0.0350, 0.049, 0.057, 0, 7.0),
                 (0.028, 8, 0.0385, 0.054, 0.062, 0, 7.0), (0.056, 10, 0.0400, 0.055, 0.063, 0, 7.0),
                 (0.080, 13, 0.0385, 0.050, 0.058, 0, 6.0), (0.096, 16, 0.0335, 0.039, 0.046, 0.002, 4.5),
                 (0.106, 20, 0.0260, 0.030, 0.030, 0.006, 3.0), (0.116, 24, 0.0230, 0.029, 0.022, 0.010, 3.4),
                 (0.128, 28, 0.0245, 0.032, 0.022, 0.013, 3.8), (0.138, 30, 0.0240, 0.031, 0.021, 0.014, 3.8),
                 (0.145, 31, 0.0190, 0.024, 0.016, 0.014, 3.2), (0.149, 31, 0.0080, 0.010, 0.007, 0.014),
                 (0.1495, 31, 0.0020, 0.0025, 0.002, 0.014))


def stick_buttons(top):
    """The stick's buttons (hotas()) on the head's face toward the pilot (the simulator's and mock-up's photos): name,
    section, angle (270 toward the pilot), radius, tilt, four-way."""
    return (("pickle", top - 0.9, 222, 0.0052, 0.9, False), ("tms", top - 1.9, 262, 0.0052, 0.5, True),
            ("dms", top - 3.2, 200, 0.0042, 0.2, True), ("cms", top - 1.0, 305, 0.0050, 0.6, True))


def stick_grip():
    return tuple((s, lean, rx * k, *rest) for (s, lean, rx, *rest), k in zip(c.STICK_GRIP, STICK_WIDE))


def stick_base(mats):
    """The side-stick's black case, its sides sloping, and the rubber gaiter gathered under the grip."""
    x, y = c.STICK
    z = c.CZ
    c.hull("stick_base", [(x + sx * a, y + b, z + h) for sx in (-1, 1) for a, b, h in (
        (0.066, -0.060, -0.004), (0.066, 0.150, -0.004), (0.056, -0.056, 0.030), (0.056, 0.134, 0.030))], mats.plate, bevel=0.004)
    c.pbox(c.top_m(x, y + 0.004, z + 0.030), "stick_plate", 0, 0, 0.096, 0.100, 0, 0.0014, mats.bezel, bevel=0.0006)
    for i, (dx, dy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        c.pscrew(c.top_m(x, y + 0.004, z + 0.030), f"stick_base_scr{i}", dx * 0.042, dy * 0.044, 0.0014, mats, r=0.0024)
    turns = 24
    bm = bmesh.new()
    rings = []
    for r, h in ((0.040, 0.0305), (0.039, 0.0350), (0.033, 0.0345), (0.032, 0.0400), (0.0255, 0.0395), (0.0245, 0.0450),
                 (0.0175, 0.0450), (0.0150, 0.0500)):
        rings.append([bm.verts.new((x + (r + 0.0012 * math.sin(5 * a + 90 * r)) * math.cos(a),
                                    y + (r + 0.0012 * math.sin(5 * a + 90 * r)) * math.sin(a), z + h))
                      for a in np.linspace(0, 2 * math.pi, turns, endpoint=False)])
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(turns):
            f = bm.faces.new((r0[k], r0[(k + 1) % turns], r1[(k + 1) % turns], r1[k]))
            f.smooth = True
    c._mesh("stick_gaiter", bm, mats.rubber)


def throttle_arm(mats):
    """The throttle's arm from its slot: the carriage, two cheeks and their pivot (the mock-up's photo)."""
    x, y = c.THROTTLE_XY
    z = c.CZ
    kit.box("throttlem_carriage", (x, y - 0.004, z + 0.016), (0.034, 0.070, 0.020), mats.bezel, bevel=0.005)
    for s in (-1, 1):
        kit.box(f"throttlem_cheek{s}", (x + s * 0.017, y + 0.002, z + 0.034), (0.007, 0.044, 0.034), mats.plate, bevel=0.003)
    kit.box("throttlem_post", (x, y, z + 0.036), (0.026, 0.030, 0.026), mats.knob, bevel=0.003)
    kit.cyl("throttlem_pivot", (x, y + 0.002, z + 0.030), 0.006, 0.046, mats.alu, rot=(0, 90, 0), verts=16)


# --- the footwell -------------------------------------------------------------------------------------------------


def footwell(mats):
    """The scuffed heel plates under the feet, ribs along the footwell's walls and across its front, and the pedals'
    foot bars (their shape is inferred: no open photo shows the pedals)."""
    for s in (-1, 1):
        kit.box(f"heel_plate{s}", (s * 0.155, 0.66, c.FLOOR_Z + 0.007), (0.170, 0.40, 0.006), mats.heel, rot=(1.5, 0, 0),
                bevel=0.002)
        for k in range(5):
            kit.box(f"heel_rib{s}_{k}", (s * 0.155, 0.54 + 0.055 * k, c.FLOOR_Z + 0.0105 + 0.0014 * k),
                    (0.150, 0.006, 0.003), mats.heel, bevel=0.001)
        for i, (dx, dy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
            c.screw_head(f"heel_scr{s}{i}", (s * 0.155 + dx * 0.077, 0.66 + dy * 0.19, c.FLOOR_Z + 0.0105 + dy * 0.005),
                         0.0035, (0, 0, 0), mats.alu)
        for k, z in enumerate((-0.80, -0.70)):
            kit.box(f"knee_rib{s}_{k}", (s * (c.CONSOLE_X[0] - 0.003), 0.80, z), (0.010, 0.40, 0.012), mats.panel, bevel=0.003)
        kit.box(f"front_rib{s}", (s * 0.17, c.FOOTWELL_Y - 0.014, -0.68), (0.17, 0.010, 0.014), mats.panel, bevel=0.003)
        t = math.radians(c.PEDAL_DEG)
        kit.cyl(f"pedal_bar{s}", (s * c.PEDAL_X, c.PEDAL_Y - 0.004 + 0.092 * math.sin(t), c.PEDAL_Z + 0.092 * math.cos(t)),
                0.008, 0.112, mats.buckle, rot=(0, 90, 0), verts=14)
        for e in (-1, 1):
            kit.box(f"pedal_cheek{s}{e}", (s * c.PEDAL_X + e * 0.050, c.PEDAL_Y + 0.006, c.PEDAL_Z + 0.005),
                    (0.007, 0.030, 0.190), mats.bezel, rot=(-c.PEDAL_DEG, 0, 0), bevel=0.002)


def bake(objs, mats, own, shade, eye_y):
    """cockpit3d.bake_atlas on `objs`, those that end in the body joined (Cycles loads the scene anew for each) and what
    faces the nose ahead of the eye (`eye_y`) left out of them; `own`: the names that stay nodes; `shade`: the glTF
    that shades it beside the scene (the airframe behind the eye). Then the daylight through the canopy with its shade (kit.bake_canopy_fill)."""
    groups = [("stickm_",), ("throttlem_",), ("canopy_rail", "canopy_seal", "rail_bolt", "canopy_arch"), ("canopy_tip",)]
    moving = [[o for o in objs if o.name.startswith(g)] for g in groups]
    still = [o for o in objs if o.name not in own and not o.name.startswith("gear_")
             and not any(o in m for m in moving)]
    for o in still:
        if not o.name.startswith(("glareshield", "hood_", "glare_")):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, context='FACES', geom=[
                f for f in bm.faces if f.normal.y > 0.6 and f.calc_center_median().y > eye_y])
            bm.to_mesh(o.data)
            bm.free()
    rest = [o for o in objs if o not in still and not any(o in m for m in moving)]
    objs = rest + [kit.join(still, "body_baked")] + [kit.join(m, g[-1] + "_baked") for g, m in zip(groups, moving) if m]
    print("BAKE objects", len(objs), [o.name for o in rest], flush=True)
    c.bake_atlas(objs, mats, kit.spread)
    before = set(kit.scene().objects)
    bpy.ops.import_scene.gltf(filepath=shade)
    walls = [o for o in kit.scene().objects if o not in before]
    for o in walls:
        o.hide_render = o.name.startswith("f35i_bc_frame")
    kit.bake_canopy_fill(objs, c.ATLAS_PX, c.PRESENT_SCALE)
    for o in walls:
        bpy.data.objects.remove(o)


FLAT = ("fastener", "label")  # too thin to shade anything
TWO_SIDED = ("cockpit_baked", "label", "stripe_yellow")


def finish(doc):
    """The glb's nodes for cockpit3d.gd's light: the baked faces apart from the plain ones, the flat ones apart."""
    kit.own_node(doc, ("cockpit_baked",), "_baked")
    kit.one_sided(doc, TWO_SIDED)
    kit.own_node(doc, FLAT, "_flat", "_body")
