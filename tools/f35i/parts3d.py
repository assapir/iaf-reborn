# The F-35I's 3D cockpit's own parts and paints (docs/f35i.md §4.6), built by cockpit3d.py --glb over the forms it
# shares with the 2D panel art: the worn paints, the seat with its cushions and harness, the grips, the pedestal's
# foot, the bow's inner band and grab handles, the drilled canopy frame, the footwell with its rudder pedals.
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
    "floor": ((0.024, 0.0245, 0.0255), 0.78, 1.0, 0.4), "grip": ((0.0110, 0.0113, 0.0118), 0.56, 0.15, 0.25),
    "rubber": ((0.0110, 0.0112, 0.0118), 0.85, 0.2, 0.5), "pedal": ((0.150, 0.158, 0.168), 0.42, 0.8, 0.3), "heel": ((0.056, 0.060, 0.066), 0.55, 1.0, 0.5),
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
    return [m.plate, m.pedal, m.heel, m.leather, m.webbing, m.buckle, m.cloth]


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

# Both grips after the photos of modern-iaf/docs/research/f35-cockpit.md §2.9 (the maker's product views for the shape and
# the switches, the public-domain mock-up's and demonstrators' for the place and the tone), in metres about the grip's
# foot: x right, y ahead, z up. The scale is the user's simulator photo's: the stick's head 7 cm and the throttle's body
# 12 cm wide through its fitted camera (inferred).


def extent(o):
    """The corners of `o`'s box, in its own frame."""
    vs = [v.co for v in o.data.vertices]
    return tuple(map(min, *vs)), tuple(map(max, *vs))


def fused(name, parts, mat, voxel=0.0016, rounds=10, tris=5000):
    """The solids `parts` cast into one smooth body: a voxel remesh, its edges rounded off by `rounds` of smoothing
    and set back to their extent, thinned to about `tris` triangles."""
    o = kit.join(parts, name)
    size = extent(o)
    m = o.modifiers.new("cast", 'REMESH')
    m.mode, m.voxel_size, m.use_smooth_shade = 'VOXEL', voxel, True
    m = o.modifiers.new("round", 'SMOOTH')
    m.factor, m.iterations = 0.5, rounds
    kit.deselect()
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target='MESH')
    lo, hi = size
    a, b = extent(o)
    for v in o.data.vertices:
        v.co = [lo[i] + (v.co[i] - a[i]) * (hi[i] - lo[i]) / (b[i] - a[i]) for i in range(3)]
    m = o.modifiers.new("thin", 'DECIMATE')
    m.ratio = min(1.0, tris / sum(len(p.vertices) - 2 for p in o.data.polygons))
    bpy.ops.object.convert(target='MESH')
    o.data.materials.clear()
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth, p.material_index = True, 0
    return o


def smooth(rows, n=4):
    """`rows` of numbers with `n` steps from each to the next, on a smooth curve through them all."""
    p = np.array((rows[0],) + tuple(rows) + (rows[-1],), float)
    return [tuple((a + b * t + c2 * t * t + d * t ** 3) / 2) for k in range(1, len(p) - 2) for t in np.arange(n) / n
            for a, b, c2, d in [(2 * p[k], p[k + 1] - p[k - 1], 2 * p[k - 1] - 5 * p[k] + 4 * p[k + 1] - p[k + 2],
                                 3 * p[k] - p[k - 1] - 3 * p[k + 1] + p[k + 2])]] + [tuple(p[-1])]


def carve(o, tool):
    """`tool` cut out of `o`, and removed."""
    m = o.modifiers.new("carve", 'BOOLEAN')
    m.operation, m.object, m.solver = 'DIFFERENCE', tool, 'EXACT'
    kit.deselect()
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.convert(target='MESH')
    bpy.data.objects.remove(tool)


def ball(name, centre, radii, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.0, location=centre)
    o = bpy.context.active_object
    o.name, o.scale = name, radii
    bpy.ops.object.transform_apply(location=False, scale=True)
    o.data.materials.append(mat)
    return o


def seat_on(o, at, toward):
    """The frame (z out) on `o`'s surface where the ray from `at` toward `toward` meets it."""
    ok, p, n, _ = o.ray_cast(o.matrix_world.inverted() @ Vector(at), Vector(toward).normalized())
    if not ok:
        raise SystemExit(f"no surface for a switch at {at} -> {toward}")
    m = Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
    m.translation = o.matrix_world @ p
    return m


def switch(name, m, r, mats, kind="crown", colour=None, tall=None):
    """A grip's switch on frame `m`, `r` its cap's radius: `crown` a four-way hat with four raised corners, `ribbed` a
    trim hat, `push` a button in its ring, `dome` a ball, `disc` the thumb's dished slew control, `pin` a flanged pin.
    `tall`: its height, where not its kind's."""
    cap, h = colour or mats.bezel, {"crown": 0.0065, "ribbed": 0.0075, "push": 0.0050, "dome": 0.0, "disc": 0.0095,
                                   "pin": 0.0110}[kind]
    h = tall or h

    def rod(end, rr, z0, z1, mat, n=20):
        kit.cyl(name + end, (0, 0, (z0 + z1) / 2), rr, z1 - z0, mat, rot=(0, 0, 0), verts=n)

    def make():
        if kind != "pin":
            rod("_ring", r * 1.28, -0.004, 0.0009, mats.plate, 24)
            rod("_well", r * 1.10, -0.004, 0.0012, mats.seal, 24)
        if kind == "dome":
            ball(name, (0, 0, 0.001), (r * 0.95, r * 0.95, r * 0.85), cap)
        elif kind == "pin":
            rod("", r * 0.62, -0.004, h, cap, 14)
            rod("_end", r, h - 0.0022, h, cap, 16)
            rod("_foot", r * 1.25, -0.004, 0.0012, cap, 16)
        elif kind == "push":
            rod("", r * 0.86, -0.003, h, cap)
        elif kind == "disc":
            rod("", r * 0.42, -0.004, h, cap, 14)
            for k, (q, z) in enumerate(((1.0, 0.0016), (0.80, 0.0010), (0.60, 0.0004), (0.40, -0.0002))):
                bm = bmesh.new()
                lo, hi, ends = [], [], np.linspace(0, 2 * math.pi, 28, endpoint=False)
                for a in ends:
                    lo.append(bm.verts.new((r * (q - 0.19) * math.cos(a), r * (q - 0.19) * math.sin(a), h + z - 0.0006)))
                    hi.append(bm.verts.new((r * q * math.cos(a), r * q * math.sin(a), h + z)))
                for i in range(28):
                    bm.faces.new((lo[i], hi[i], hi[(i + 1) % 28], lo[(i + 1) % 28]))
                c._mesh(f"{name}_dish{k}", bm, cap)
            rod("_back", r, h - 0.0016, h - 0.0006, cap, 28)
        else:
            rod("_stem", r * 0.55, -0.004, h * 0.6, cap, 14)
            rod("", r * 0.86, h * 0.42, h, cap)
            for k in range(4 if kind == "crown" else 5):
                if kind == "crown":
                    a = math.radians(45 + 90 * k)
                    kit.box(f"{name}_c{k}", (r * 0.70 * math.cos(a), r * 0.70 * math.sin(a), h * 0.80), (r * 0.50, r * 0.74, h * 0.62),
                            cap, rot=(0, 0, 45 + 90 * k), bevel=r * 0.10)
                else:
                    kit.box(f"{name}_c{k}", (0, r * 0.36 * (k - 2), h), (r * 1.3, r * 0.16, 0.0016), cap, bevel=0.0003)
    c.placed(m, make)


# The stick's grip, traced from its maker's side and rear views (modern-iaf/docs/research/f35-cockpit.md §2.9) in their
# pixels, from the middle of the grip's foot: x right, y ahead, z up, GRIP_PX metres each. A section across the grip:
# its aft point (y, z), its forward point (y, z), its half widths left aft, left forward, right aft, right forward, and
# how square it is.
GRIP_PX = 0.000225
GRIP_FOOT = 0.014  # the grip's foot over the console's boot collar
GRIP = ((-109, 0, 110, 0, 104, 104, 105, 105, 2.2), (-105, 60, 110, 50, 103, 103, 104, 104, 2.2),
        (-93, 120, 114, 105, 100, 100, 100, 100, 2.2), (-72, 195, 124, 155, 94, 94, 95, 95, 2.2),
        (-46, 262, 140, 210, 88, 88, 90, 90, 2.2), (-20, 325, 162, 265, 82, 82, 85, 85, 2.2),
        (18, 397, 186, 320, 78, 78, 82, 82, 2.2), (60, 465, 212, 370, 76, 72, 82, 82, 2.3),
        (112, 528, 262, 417, 84, 72, 92, 92, 2.5), (170, 583, 335, 452, 120, 80, 125, 120, 2.8),
        (232, 625, 425, 462, 168, 98, 160, 150, 3.0), (320, 682, 492, 500, 180, 118, 172, 165, 3.0),
        (385, 720, 528, 560, 160, 122, 172, 165, 2.8), (438, 704, 518, 625, 118, 98, 145, 140, 2.4),
        (474, 682, 494, 650, 60, 50, 95, 90, 2.0))
# The head's flat with the switches: its corners (x, how far down it from its forward edge).
GRIP_FLAT = ((-72, 0.02), (-124, 0.10), (-170, 0.30), (-188, 0.55), (-172, 0.80), (-109, 1.0), (-60, 1.08), (70, 1.08),
             (138, 0.90), (165, 0.50), (168, 0.05), (123, -0.06), (12, -0.06))
# The left side for the thumb: one face that leans outward from under the head down to the ledge. Level sections, each
# its height, its forward and aft ends and how far out it stands.
GRIP_SIDE = ((525, 246, 128, 66), (498, 272, 92, 96), (466, 278, 66, 138), (434, 264, 44, 162), (400, 250, 24, 168),
             (368, 238, 10, 171), (342, 230, 2, 177), (322, 228, -4, 192), (300, 224, -10, 203), (272, 214, -12, 205),
             (250, 196, -8, 194), (232, 168, 4, 166), (212, 138, 18, 134), (184, 120, 30, 108), (150, 110, 40, 90))
PALM = ((-0.053, 0.028, 0), (-0.022, 0.054, 0), (0.036, 0.059, 0), (0.060, 0.032, 0), (0.054, -0.044, 0),
        (0.022, -0.060, 0), (-0.040, -0.057, 0), (-0.056, -0.036, 0), (-0.060, 0.030, 0.026), (-0.024, 0.060, 0.034),
        (0.038, 0.063, 0.040), (0.066, 0.034, 0.036), (0.059, -0.046, 0.028), (0.022, -0.064, 0.026),
        (-0.042, -0.061, 0.026), (-0.061, -0.038, 0.024), (-0.054, 0.020, 0.046), (-0.052, -0.032, 0.043),
        (-0.022, -0.052, 0.050), (0.034, -0.050, 0.052), (-0.024, 0.046, 0.066), (0.030, 0.052, 0.084),
        (0.052, 0.030, 0.082), (-0.022, 0.000, 0.071), (0.032, 0.000, 0.080), (-0.020, -0.030, 0.064), (0.032, -0.030, 0.067))
NECK = ((-0.004, 0.050, 0.058), (0.050, 0.050, 0.060), (0.057, 0.002, 0.060), (0.006, -0.014, 0.064),
        (0.016, 0.050, 0.098), (0.050, 0.046, 0.096), (0.050, 0.012, 0.096), (0.020, 0.016, 0.096))
HORN = ((0.010, 0.062, 0.115), (0.029, 0.079, 0.114), (0.057, 0.055, 0.113), (0.060, 0.020, 0.109), (0.041, 0.002, 0.105),
        (0.013, 0.026, 0.117), (0.030, 0.040, 0.126), (0.013, 0.063, 0.096), (0.034, 0.073, 0.093), (0.060, 0.050, 0.085),
        (0.058, 0.015, 0.083), (0.039, 0.004, 0.084), (0.016, 0.022, 0.088))
THROTTLE_FOOT = 0.036  # the throttle body's underside over the console's top


def about(at, pts):
    return [tuple(a + b for a, b in zip(at, p)) for p in pts]


def stick(mats):
    """The side-stick: a thick stem that bends forward into a wide head, the switches together on the head's upper flat
    toward the pilot, the thumb's hat in the hollow under its left side and the ledge below; the red trigger, the paddle
    on its bracket and the palm's shelf; round its foot a leather boot on a black plate flush in the console."""
    x, y = c.STICK
    stick_base(mats)
    o = Vector((x, y, c.CZ + 0.013 + GRIP_FOOT))

    def at(*p):
        return o + Vector(p) * GRIP_PX

    kit.cyl("stickm_collar", o + Vector((0, 0, -0.006)), 0.0190, 0.020, mats.bezel, rot=(0, 0, 0), verts=32)
    for k in range(4):
        kit.cyl(f"stickm_thread{k}", o + Vector((0, 0, -0.0115 + 0.003 * k)), 0.0198, 0.0014, mats.bezel, rot=(0, 0, 0), verts=32)

    def loft(name, rings):
        bm = bmesh.new()
        rings = [[bm.verts.new(p) for p in ring] for ring in rings]
        for r0, r1 in zip(rings, rings[1:]):
            for k in range(len(r0)):
                bm.faces.new((r0[k - 1], r0[k], r1[k], r1[k - 1]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return c._mesh(name, bm, mats.grip)

    def oval(square, turns=48):
        """A rounded box's outline, how square `square`: (across, along) in -1..1."""
        for a in np.linspace(0, 2 * math.pi, turns, endpoint=False):
            yield tuple(math.copysign(abs(v) ** (2 / square), v) for v in (math.sin(a), -math.cos(a)))

    stem = []
    for ay, az, fy, fz, la, lf, ra, rf, square in smooth(GRIP):
        ring = []
        for across, along in oval(square):
            t = (along + 1) / 2  # aft to forward
            w = ra + (rf - ra) * t if across > 0 else la + (lf - la) * t
            ring.append(at(across * w, ay + (fy - ay) * t, az + (fz - az) * t))
        stem.append(ring)
    loft("stickm_stem", stem)
    loft("stickm_side", [[at(-50 + across * (wide - 50 if across < 0 else 60), (fy + ay) / 2 + along * (fy - ay) / 2, z)
                          for across, along in oval(3.2)]
                         for z, fy, ay, wide in smooth(GRIP_SIDE)])
    out = Vector((0, -0.545, 0.838))  # square to the head's flat

    def on_flat(u, v, lift=0.0):
        return at(u, 394 - 187 * v, 728 - 121 * v) + out * lift * GRIP_PX

    rim = smooth(GRIP_FLAT[-2:] + GRIP_FLAT + GRIP_FLAT[:2])
    c.hull("stickm_flat", [tuple(on_flat(u, v)) for u, v in rim] + [tuple(on_flat(max(u * 0.74, -118), v, -92)) for u, v in rim],
           mats.grip)
    kit.box("stickm_cable", at(-116, -2, 60), [r * GRIP_PX for r in (44, 44, 150)], mats.grip, bevel=0.001)
    body = fused("stickm_grip", [bpy.data.objects["stickm_" + n] for n in ("stem", "flat", "side", "cable")],
                 mats.grip, voxel=0.0012, rounds=12, tris=60000)
    carve(body, ball("stickm_hollow", at(-330, 150, 424), [r * GRIP_PX for r in (194, 172, 190)], mats.grip))
    body = fused("stickm_grip", [body], mats.grip, voxel=0.0012, rounds=4, tris=9000)
    # The flat's face lies a step below its rim, the button's lobe a groove apart from the hats.
    c.hull("stickm_plate", [tuple(on_flat(u * 0.93, 0.5 + (v - 0.5) * 0.92, lift)) for u, v in rim for lift in (-5, 60)],
           mats.grip)
    carve(body, bpy.data.objects["stickm_plate"])
    c.hull("stickm_groove", [tuple(on_flat(u, v, lift)) for u in (-75, -70) for v in (-0.2, 1.02) for lift in (-9, 0)], mats.grip)
    carve(body, bpy.data.objects["stickm_groove"])
    # On the flat: weapon release (red) on its left lobe, the ribbed trim hat, the large hat, the hat below them.
    for name, u, v, r, kind, colour, tall in (("pickle", -127, 0.35, 0.0055, "push", mats.red, 0.0080),
                                              ("trim", -33, 0.17, 0.0080, "ribbed", None, 0.0135),
                                              ("tms", 98, 0.37, 0.0102, "crown", None, 0.0155),
                                              ("dms", 4, 0.76, 0.0092, "crown", None, 0.0110)):
        switch("stickm_" + name, seat_on(body, on_flat(u, v, 200), -out), r, mats, kind, colour, tall)
    for name, p, way, r, kind in (("mark", (400, 478, 625), (-1, 0, 0), 0.0084, "dome"),
                                  ("zoom", (400, 480, 520), (-1, 0, 0), 0.0082, "crown"),
                                  ("cms", (-400, 168, 428), (1, 0, 0), 0.0088, "crown"),
                                  ("pinkie", (-92, 600, 262), (0, -1, 0), 0.0052, "dome")):
        switch("stickm_" + name, seat_on(body, at(*p), way), r, mats, kind, tall=0.0135 if name == "cms" else None)
    kit.box("stickm_trigger_slot", at(12, 372, 462), [r * GRIP_PX for r in (86, 130, 34)], mats.seal, bevel=0.002)
    c.hull("stickm_trigger", [tuple(at(12 + u, a, b)) for u in (-33, 33) for a, b in (
        (318, 455), (426, 460), (402, 425), (386, 392), (374, 368), (362, 370), (336, 408))], mats.red, bevel=0.0012)
    # The paddle on its bracket ahead of the foot, and the palm's shelf, its knurled pivot beside it.
    kit.box("stickm_bracket", at(10, 148, 92), [r * GRIP_PX for r in (120, 124, 95)], mats.grip, bevel=0.003)
    kit.cyl("stickm_paddle_pin", at(10, 240, 14), 0.0040, 0.030, mats.knob, rot=(0, 90, 0), verts=14)
    kit.box("stickm_paddle_arm", at(10, 212, 32), [r * GRIP_PX for r in (90, 84, 30)], mats.grip, bevel=0.001)
    kit.sweep("stickm_paddle", mats.knob, kit.rounded_rect(0.0150, 0.0034, 0.0014), c.spline(
        [tuple(at(18, a, b)) for a, b in ((242, 10), (248, 72), (278, 144), (306, 194), (336, 236))], 14), ref=(0, 1, 0))
    kit.cyl("stickm_shelf_pin", at(138, 150, 80), 0.0080, 0.027, mats.knob, rot=(0, 90, 0), verts=20)
    for k in range(5):
        kit.cyl(f"stickm_shelf_rib{k}", at(108 + 20 * k, 150, 80), 0.0086, 0.0020, mats.knob, rot=(0, 90, 0), verts=20)
    shelf = c.spline([tuple(at(*p)) for p in ((140, 152, 80), (146, 110, 112), (150, 40, 150), (140, -45, 176),
                                              (112, -126, 182))], 18)
    kit.sweep("stickm_shelf", mats.grip, kit.rounded_rect(0.023, 0.0070, 0.0032), shelf)


def stick_base(mats):
    """The stick's black plate, flush in the console and screwed down, the square of its boot's frame in it, and the
    leather boot, a gathered ring falling in to the collar."""
    x, y = c.STICK
    z = c.CZ
    c.pbox(c.top_m(x, y + 0.045, z), "stick_base", 0, 0, 0.132, 0.225, -0.006, 0.0020, mats.plate, bevel=0.0012)
    c.pbox(c.top_m(x, y, z), "stick_seam", 0, 0, 0.127, 0.127, 0, 0.0024, mats.seal, bevel=0)
    c.pbox(c.top_m(x, y, z), "stick_plate", 0, 0, 0.123, 0.123, 0, 0.0034, mats.plate, bevel=0.0008)
    for i, (dx, dy) in enumerate(((-1, -1), (1, -1), (-1, 1), (1, 1))):
        c.pscrew(c.top_m(x, y, z), f"stick_base_scr{i}", dx * 0.054, dy * 0.054, 0.0034, mats, r=0.0026)
        c.pscrew(c.top_m(x, y + 0.045, z), f"stick_plate_scr{i}", dx * 0.058, 0.030 if dy < 0 else 0.104, 0.0020, mats, r=0.0024)
    turns, bm, rings = 48, bmesh.new(), []
    for r, h, fold in ((0.0560, 0.0030, 0.0), (0.0600, 0.0075, 0.5), (0.0585, 0.0130, 1.0), (0.0520, 0.0170, 1.0),
                       (0.0430, 0.0170, 0.9), (0.0350, 0.0135, 0.8), (0.0290, 0.0120, 0.6), (0.0245, 0.0150, 0.3),
                       (0.0215, 0.0200, 0.0), (0.0195, 0.0205, 0.0)):
        ring = []
        for a in np.linspace(0, 2 * math.pi, turns, endpoint=False):
            w = 0.0016 * fold * (math.sin(7 * a + 60 * r) + 0.6 * math.sin(12 * a + 1.3))
            ring.append(bm.verts.new((x + (r + w) * math.cos(a), y + (r + w) * math.sin(a), z + h + 0.7 * w)))
        rings.append(ring)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(turns):
            bm.faces.new((r0[k], r0[(k + 1) % turns], r1[(k + 1) % turns], r1[k])).smooth = True
    c._mesh("stick_boot", bm, mats.leather)


def throttle(mats):
    """The throttle: a broad low body under the whole palm, sloping down outboard, the thumb's angular horn standing on
    its forward inboard corner; the fingers' switches on its front, two on its outboard side, the dished slew control on the horn
    toward the thumb. It stands on a thick arm whose carriage fills the slot."""
    x, y = c.THROTTLE_XY
    o = Vector((x, y, c.CZ + THROTTLE_FOOT))
    for n, pts in (("palm", PALM), ("neck", NECK), ("horn", HORN)):
        c.hull("throttlem_" + n, about(o, pts), mats.grip)
    body = fused("throttlem_grip", [fused("throttlem_" + n, [bpy.data.objects["throttlem_" + n]], mats.grip, rounds=r)
                                    for n, r in (("palm", 160), ("neck", 5), ("horn", 28))], mats.grip, rounds=22, tris=6500)
    for name, at, way, r, kind in (
            ("pinkie", (-0.0465, 0.12, 0.020), (0, -1, 0), 0.0056, "push"),
            ("cursor", (-0.0270, 0.12, 0.026), (0, -1, 0), 0.0072, "crown"),
            ("comm", (0.0245, 0.12, 0.038), (0, -1, 0), 0.0080, "crown"),
            ("boat", (0.0420, 0.12, 0.058), (0, -1, 0), 0.0070, "dome"),
            ("rear", (0.12, 0.026, 0.052), (-1, 0, 0), 0.0060, "ribbed"),
            ("hat", (0.0340, 0.036, 0.20), (0, 0, -1), 0.0082, "crown"),
            ("prong", (0.0200, 0.14, 0.107), (0, -1, 0), 0.0066, "push"),
            ("slew", (0.12, 0.030, 0.099), (-1, 0, 0), 0.0120, "disc"),
            ("lights", (-0.12, 0.004, 0.028), (1, 0, 0), 0.0050, "pin"),
            ("apc", (-0.12, -0.026, 0.027), (1, 0, 0), 0.0084, "push")):
        switch("throttlem_" + name, seat_on(body, o + Vector(at), way), r, mats, kind)
    # The speed brake's ribbed slide in its long recess, between the fingers' switches.
    m = seat_on(body, o + Vector((-0.001, 0.12, 0.034)), (0, -1, 0)) @ Matrix.Rotation(math.radians(12), 4, 'Z')
    c.placed(m, lambda: (kit.box("throttlem_brake_well", (0, 0, -0.001), (0.0170, 0.0400, 0.0040), mats.plate, bevel=0.0019),
                         kit.box("throttlem_brake_bed", (0, 0, 0.0008), (0.0115, 0.0250, 0.0012), mats.seal, bevel=0.0004),
                         [kit.box(f"throttlem_brake{k}", (0, 0.0034 * (k - 1), 0.0024), (0.009, 0.0024, 0.0034), mats.knob, bevel=0.0006)
                          for k in range(3)]))
    # The arm: the carriage along the slot, a thick lever up into the body, a cheek plate with its two pivots.
    z = c.CZ
    kit.box("throttlem_carriage", (x, y, z + 0.0115), (0.032, 0.088, 0.011), mats.bezel, bevel=0.003)
    c.hull("throttlem_arm", [(x + s * w, y + b, z + h) for s in (-1, 1) for w, b, h in (
        (0.0125, -0.036, 0.012), (0.0125, 0.036, 0.012), (0.0125, -0.026, 0.046), (0.0125, 0.040, 0.046))], mats.plate, bevel=0.002)
    for s in (-1, 1):
        c.hull(f"throttlem_cheek{s}", [(x + s * w, y + b, z + h) for w in (0.0125, 0.0165) for b, h in (
            (-0.030, 0.013), (0.026, 0.013), (-0.018, 0.042), (0.034, 0.042))], mats.bezel, bevel=0.0012)
        for k, (b, h) in enumerate(((-0.014, 0.022), (0.018, 0.028))):
            kit.cyl(f"throttlem_pivot{s}{k}", (x + s * 0.0170, y + b, z + h), 0.0042, 0.0022, mats.alu, rot=(0, 90, 0), verts=14)


# --- the footwell -------------------------------------------------------------------------------------------------


def footwell(mats):
    """The scuffed heel plates under the feet, ribs along the footwell's walls and across its front, the knee wells' sides
    up to the display and the pedestal's flanks on ahead to the front wall; the pedals."""
    pedals(mats)
    y0, y1 = c.FACE_FOOT[0] - 0.01, c.FOOTWELL_Y
    for s in (-1, 1):
        c.hull(f"well_side{s}", [(s * x, y, z) for x in (c.CONSOLE_X[0] + 0.002, c.CONSOLE_X[0] + 0.03) for y, z in (
            (y0, -0.60), (y0, -0.460), (y0 + 0.07, -0.42), (y1, -0.42), (y1, -0.60))], mats.housing)  # (clear of the display; no face
        # in a neighbour's plane: the bake turns both black)
    kit.box("well_front", (0, y1 + 0.003, -0.46), (0.56, 0.02, 0.20), mats.panel, bevel=0.004)
    kit.box("pedestal_flank", (0, (y0 + y1) / 2 + 0.01, -0.53), (0.146, y1 - y0 - 0.02, 0.10), mats.housing, bevel=0.004)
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


def pedals(mats):
    """The rudder pedals, seen from the seat in the open knee wells under the display (research §2.10): each a grooved
    bar for the ball of the foot, on it a toe plate of four uprights and a top rail with three tall windows between them, in
    bare grey metal, on a shaft out of the pedestal's black carriage."""
    for s in (-1, 1):
        m = Matrix.Translation((s * 0.178, c.PEDAL_Y + 0.004, c.PEDAL_Z - 0.070)) @ Matrix.Rotation(math.radians(-14), 4, 'X')
        w, r = 0.066, 0.025  # half its width, the bar's radius
        teeth = 30  # the bar's grooves, all round but where the plate stands
        prof = [((r - (0.0018 if k % 2 else 0.0)) * math.cos(a), (r - (0.0018 if k % 2 else 0.0)) * math.sin(a))
                for k, a in enumerate(np.linspace(0, 2 * math.pi, 2 * teeth, endpoint=False))]
        c.placed(m, lambda: kit.sweep(f"pedal{s}", mats.pedal, prof, [(-w, 0, 0), (w, 0, 0)], smooth=False))
        for k, u in enumerate((-w + 0.005, -0.021, 0.021, w - 0.005)):  # the uprights, deep at the foot, slim at the top
            c.placed(m, lambda: c.hull(f"pedal_post{s}{k}", [(u + e * a, y, z) for e in (-1, 1) for a, y, z in (
                (0.0065, -0.012, 0.010), (0.0065, 0.036, 0.010), (0.0045, 0.004, 0.060), (0.0045, 0.030, 0.060),
                (0.0045, 0.010, 0.142), (0.0045, 0.020, 0.142))], mats.pedal, bevel=0.0012))
        c.placed(m, lambda: (
            kit.box(f"pedal_rail{s}", (0, 0.015, 0.142), (2 * w, 0.012, 0.016), mats.pedal, bevel=0.004),
            kit.box(f"pedal_sill{s}", (0, 0.004, 0.026), (2 * w, 0.024, 0.018), mats.pedal, bevel=0.005),
            kit.cyl(f"pedal_shaft{s}", (-s * (w + 0.022), 0, 0), 0.023, 0.048, mats.bezel, rot=(0, 90, 0), verts=20),
            kit.cyl(f"pedal_cap{s}", (s * (w + 0.001), 0, 0), 0.016, 0.004, mats.bezel, rot=(0, 90, 0), verts=20)))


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
