# The top of the F-15I's front cockpit (docs/f15i.md §4.1), ours, for cockpit3d.py: the windscreen's aft arch (`arch_*`:
# fixed, the canopy's sealing face) and the canopy's front frame with the parts that hang from it (`bow_*`: they rise
# with the canopy). In metres about the eye (x right, +y ahead, z up).
#
# Every section is placed as the photo from the seat (P1) sees it: `r` is the radius about (0, Z0) where the ray from
# P1's camera crosses the plane PLANE_Y ahead of the eye, `a` the angle from the top (deg, + right). There P1's inner
# edge and the inner edge of setup's FlightGear arch are one curve within 2-3 mm (INNER); the widths are P1's.
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

import kit

ORG = np.array((-0.0125, -0.0287, 0.009))  # P1's camera (docs/f15i.md §4.1)
PLANE_Y, Z0 = 0.56, -0.28
_A = np.arange(0, 103, 6) / 90.0
# the inner edge's r every 6 deg from the top (setup's arch; P1's traced edges, 30-60 deg, lie on it)
INNER = np.polyfit(_A ** 2, (0.4484, 0.4493, 0.4513, 0.4540, 0.4577, 0.4623, 0.4677, 0.4742, 0.4820, 0.4912, 0.5021,
                             0.5147, 0.5293, 0.5460, 0.5651, 0.5867, 0.6111, 0.6384), 5)
# the y of setup's arch's aft face, every 6 deg: ours stands FACE_D aft of it, over it
FACE_Y = np.polyfit(_A ** 2, (0.5752, 0.5746, 0.5726, 0.5691, 0.5641, 0.5579, 0.5504, 0.5418, 0.5319, 0.5210, 0.5094,
                              0.4968, 0.4837, 0.4700, 0.4558, 0.4412, 0.4264, 0.4115), 5)
FACE_D = 0.008
LIP, FACE, RIM = 0.019, 0.068, 0.079  # P1's dark lip, mid grey face and dark rim end at these widths over INNER (r)
A_END = 113.0  # both end in the sills, over the foot of setup's arch
STEPS = 104

TEX_W, TEX_H = 2048, 256  # the strip: along the arch, its upper half the arch's section, its lower the frame's
TEX_FACTOR = 0.125  # the material's base colour factor: the texels are stored lighter by it (dark ones band as BC1)


def width(a):
    """The arch's width over INNER at `a`: P1's 79 mm at the top, 85 mm from 50 deg down."""
    return 1.0 + 0.076 * min(abs(a) / 50.0, 1.0)


def at(a, p, d):
    """The point at angle `a`, `p` out from the inner edge (r, at the top's width) and `d` aft of the arch's face."""
    x = (a / 90.0) ** 2
    r = np.polyval(INNER, x) + p * width(a)
    t = np.array((r * math.sin(math.radians(a)), PLANE_Y, Z0 + r * math.cos(math.radians(a)))) - ORG
    y = np.polyval(FACE_Y, x) - FACE_D - d
    return Vector(ORG + t * ((y - ORG[1]) / t[1]))


def frame(a, p, d):
    """The local frame there: x along the frame to the right, y out from the window's middle, z toward the pilot."""
    o = at(a, p, d)
    x = (at(a + 0.5, p, d) - at(a - 0.5, p, d)).normalized()
    y = (at(a, p + 0.01, d) - o)
    y = (y - x * y.dot(x)).normalized()
    return Matrix.Translation(o) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()


# --- the two sections: (p, d) from the window side round to the outside, as drawn from the seat ---------------------
# The arch: its inner wall (P1's dark lip, 33 mm deep: P2 shows it), a rounded edge, the flat sealing face, the rim.
ARCH = [(-0.0065, -0.034), (LIP - 0.003, -0.002), (LIP - 0.001, -0.0005), (LIP + 0.002, 0.0), (0.030, 0.0),
        (0.045, 0.0), (FACE - 0.003, 0.0), (FACE, -0.001), (FACE + 0.002, -0.004), (RIM, -0.006), (RIM + 0.001, -0.020)]
# The canopy's front frame, shut on the arch's face: its front (the seal's side), inner wall, bead, the flange with its
# bolts and the edge at the canopy's glass; it covers the arch's face and rim, no more of the view than they do.
BOW = [(RIM + 0.0005, 0.004), (0.050, 0.004), (0.010, 0.004), (0.008, 0.006), (0.0215, 0.034), (0.024, 0.037),
       (0.028, 0.038), (0.031, 0.036), (0.033, 0.034), (0.050, 0.034), (0.067, 0.034), (0.069, 0.036), (0.073, 0.0375),
       (0.077, 0.036), (RIM + 0.0015, 0.030), (RIM + 0.0005, 0.004)]
SEAL = [(0.054, 0.004), (0.055, 0.001), (0.052, -0.0005), (0.046, -0.0005), (0.043, 0.001), (0.044, 0.004)]


# The canopy frame's paint: (its section's point, linear colour); the metal showing at its worn edges (0: none).
_BLACK, _WALL = (0.016, 0.016, 0.017), (0.011, 0.011, 0.012)
BOW_PAINT = [(0, _BLACK), (3, _WALL), (4, _BLACK), (5, (0.032, 0.032, 0.033)), (6, (0.036, 0.036, 0.037)),
             (7.6, _WALL), (9, _BLACK), (10.6, _WALL), (11.6, (0.022, 0.016, 0.013)), (12, (0.030, 0.018, 0.013)),
             (13, (0.022, 0.014, 0.011)), (15, _WALL)]
BOW_WEAR = 0.0


def _along(section):
    """Each section point's share of its length, 0..1."""
    s = np.cumsum([0.0] + [math.dist(p, q) for p, q in zip(section, section[1:])])
    return s / s[-1]


def strip(name, section, mat, v0, v1, caps=False):
    """`section` swept along the arch, smooth, its UVs: along the arch, and v0..v1 across it (the strip's image)."""
    angles, v = np.linspace(-A_END, A_END, STEPS + 1), v0 + (v1 - v0) * _along(section)
    n = len(section)
    faces = [(i * n + k, (i + 1) * n + k, (i + 1) * n + k + 1, i * n + k + 1)
             for i in range(STEPS) for k in range(n - 1)]
    if caps:
        faces += [tuple(range(n - 1)), tuple(STEPS * n + k for k in reversed(range(n - 1)))]
    me = bpy.data.meshes.new(name)
    me.from_pydata([at(a, p, d) for a in angles for p, d in section], [], faces)
    uv = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        i, k = divmod(lp.vertex_index, n)
        uv.data[lp.index].uv = (i / STEPS, v[k])
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    kit.scene().collection.objects.link(o)
    return o


# --- the paint ----------------------------------------------------------------------------------------------------

def _noise(rng, w, h, nx, ny):
    """Smooth noise -1..1, w x h texels, from nx x ny random values (the image's ends do not meet)."""
    g = rng.uniform(-1, 1, (ny + 1, nx + 1))
    x, y = np.linspace(0, nx, w, endpoint=False), np.linspace(0, ny, h, endpoint=False)
    i, j = x.astype(int), y.astype(int)
    fx, fy = (t * t * (3 - 2 * t) for t in (x - i, y - j))
    top = g[j][:, i] * (1 - fx) + g[j][:, i + 1] * fx
    return (top.T * (1 - fy) + (g[j + 1][:, i] * (1 - fx) + g[j + 1][:, i + 1] * fx).T * fy).T


def _screws(img, row, pitch, r, light):
    """Countersunk heads every `pitch` texels along `row`: a dark ring round a head `light` times the paint."""
    y, x = np.mgrid[0:img.shape[0], 0:img.shape[1]]
    q = np.hypot((x + pitch / 2) % pitch - pitch / 2, y - row)
    ring, head = np.clip(1.3 - np.abs(q - r), 0, 1), np.clip(r - 0.3 - q, 0, 1)
    slot = np.clip(1.0 - np.abs(y - row), 0, 1) * head
    img *= (1 - 0.65 * ring + (light - 1) * head - 0.5 * slot)[..., None]


def paint():
    """The strip's image, linear colours: the arch's dark lip, blue-grey face (P1: 98 / 107 / 120 of 255) and dark rim,
    its face rubbed along the arch by the seal (the F-15D photo's streaks) and screwed (P2); the canopy frame's
    near black with its bolts and a brown sealant line at the glass (the photo in flight)."""
    rng = np.random.default_rng(15)
    h = TEX_H // 2
    v = (np.arange(h) + 0.5) / h
    streaks = 0.6 * _noise(rng, TEX_W, h, 12, 48) + 0.4 * _noise(rng, TEX_W, h, 40, 100)
    blotch = _noise(rng, TEX_W, h, 60, 5)

    def bands(section, stops):  # (section index, colour) stops, blended between
        s = _along(section)
        xs = [s[int(k)] + (k % 1) * (s[min(int(k) + 1, len(s) - 1)] - s[int(k)]) for k, _ in stops]
        return np.stack([np.interp(v, xs, [c[i] for _, c in stops]) for i in range(3)], 1)

    lip, face, rim = (0.024, 0.023, 0.019), (0.060, 0.070, 0.086), (0.018, 0.018, 0.013)
    dim = tuple(0.8 * c for c in face)
    a = bands(ARCH, [(0, (0.010, 0.010, 0.009)), (0.9, lip), (1.6, lip), (3, dim), (4, face), (5.3, face), (6, dim),
                     (7.5, rim), (10, rim)])[:, None, :].repeat(TEX_W, 1)
    s = _along(ARCH)
    on_face = np.interp(v, (s[2], s[3], s[6], s[7]), (0, 1, 1, 0))[:, None]
    a *= (1 + on_face * (0.13 * streaks + 0.07 * blotch) + (1 - on_face) * 0.10 * blotch)[..., None]
    # the paint rubbed off the face's inner corner, here and there
    corner = np.exp(-((v - s[2]) * h / 1.1) ** 2)[:, None] * np.clip(_noise(rng, TEX_W, h, 90, 1) - 0.1, 0, 1)
    a += (corner * 0.05)[..., None]
    _screws(a, s[5] * h + 8, TEX_W / 34, 2.6, 1.25)
    b = bands(BOW, BOW_PAINT)[:, None, :].repeat(TEX_W, 1)
    b *= (1 + 0.14 * streaks + 0.12 * blotch)[..., None]
    if BOW_WEAR:  # rubbed to the metal here and there along the frame's two edges
        s = _along(BOW)
        for k in (5, 12):
            edge = np.exp(-((v - s[k]) * h / 1.6) ** 2)[:, None]
            b += (BOW_WEAR * edge * np.clip(_noise(rng, TEX_W, h, 160, 2) + 0.1, 0, 1))[..., None]
    _screws(b, _along(BOW)[9] * h, TEX_W / 40, 2.8, 2.2)
    lin = np.clip(np.concatenate([b, a]) / TEX_FACTOR, 0, 1)  # row 0 is v = 0: the frame's half
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)


def paint_material():
    """The strip's material (one for both sections; cockpit3d.py sets its base colour factor at the export)."""
    if "f15e_arch" in bpy.data.materials:
        return bpy.data.materials["f15e_arch"]
    im = bpy.data.images.new("f15e_arch", TEX_W, TEX_H)
    im.pixels = np.dstack([paint(), np.ones((TEX_H, TEX_W))]).astype(np.float32).ravel()
    im.pack()
    return kit.material("f15e_arch", (1, 1, 1), roughness=0.55, image=im)


MIRROR_R, MIRROR_BEND = 0.8, 0.9  # the glass's convex radius and the radius its outline bends at along the frame (m)


def mirror_sheet(length, height, back, grow=0.0):
    """A mirror's face as a grid of points: long, its outline bent along the frame with round corners (P7's
    silhouette), bulging toward the pilot (+z; P4's edge view). `back` behind the glass, `grow` outside its edge."""
    w, h, r = length / 2 + grow, height / 2 + grow, 0.010 + grow
    e = np.sin(np.linspace(0, math.pi / 2, 6)) * r  # the round corners' columns
    us = np.concatenate([-(w - r) - e[::-1], np.linspace(-(w - r), w - r, 23)[1:-1], w - r + e])
    grid = []
    for u in us:
        d = max(abs(u) - (w - r), 0.0)
        top = max(h - r + math.sqrt(max(r * r - d * d, 0.0)), 0.0)
        for v in np.linspace(-top, top, 9):
            grid.append((u, v - u * u / (2 * MIRROR_BEND), -(u * u + v * v) / (2 * MIRROR_R) - back))
    faces = [(i * 9 + k, (i + 1) * 9 + k, (i + 1) * 9 + k + 1, i * 9 + k + 1)
             for i in range(len(us) - 1) for k in range(8)]
    return grid, faces


def mirror_part(name, length, height, mats):
    """The glass (shared/cockpit/bow_mirror.gdshader draws what it reflects) on its thin black back plate."""
    def add(part, pts, faces, mat, smooth):
        me = bpy.data.meshes.new(f"bow_mirror_{name}_{part}")
        me.from_pydata(pts, [], faces)
        me.uv_layers.new(name="UVMap")
        me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
        me.materials.append(mat)
        kit.scene().collection.objects.link(bpy.data.objects.new(me.name, me))
    pts, faces = mirror_sheet(length, height, 0.0)
    add("glass", pts, faces, mats.bow_mirror, True)
    front, faces = mirror_sheet(length, height, 0.0006, 0.0016)
    rear, _ = mirror_sheet(length, height, 0.0050, 0.0016)
    n, m = len(front), len(front) // 9
    ring = [i * 9 for i in range(m)] + [(m - 1) * 9 + k for k in range(1, 9)]
    ring += [i * 9 + 8 for i in range(m - 2, -1, -1)] + [k for k in range(7, 0, -1)]
    solid = faces + [tuple(n + i for i in reversed(f)) for f in faces]
    solid += [(a, n + a, n + b, b) for a, b in zip(ring, ring[1:] + ring[:1])]
    add("back", front + rear, solid, mats.bow_black, False)


# --- the parts on the canopy's frame -------------------------------------------------------------------------------

LOCK_SHOOT = (("l", -0.291), ("r", 0.291))  # the lateral places (m)
MIRRORS = (("c", 0.0, 0.200, (0.0, -1.0, 0.05)), ("l", -58.5, 0.185, (-0.22, -1.0, 0.0)),
           ("r", 58.5, 0.185, (0.22, -1.0, 0.0)))  # name, angle, length, what it shows
MIRROR_AT = (-0.010, 0.034)  # (p, d) of a mirror's middle
GRIP = (74.0, 87.0)  # a hand grip's ends (deg)
FO3_M = 0.00085  # FO-3's page pixel (m), its bow items' centre line at x 565 (docs/f15i.md §4.1)


def _hung(x, drop, d):
    """The upright frame of a part whose middle is `drop` inside the frame's inner edge at the lateral place `x`."""
    a = min(np.linspace(-90, 90, 721), key=lambda q: abs(at(q, 0.02 - drop, d).x - x))
    return frame(a, 0.02 - drop, d), a


def parts(mats, placed, anim, gltf, lamp):
    """The canopy frame's parts. FO-3 (its items 1-3) gives the lights', the ready light's and the compass's places,
    sizes and faces, the photo of the raised canopy (P4) their black housings, the three mirrors on their posts, the
    chart light and the hand grips, in their order along the frame. `lamp(node, object, key, colour)` takes each light's
    lit part: the LOCK / SHOOT lights' plain lenses (FO-3 draws them without a legend) and READY's letters."""
    box, cyl = kit.box, kit.cyl
    FLAT = (0, 0, 0)

    def light(name, x, w, h, lens, lit=None):  # a push light's housing on its foot, the lens in a bezel
        m, _ = _hung(x, 0.030, 0.030)

        def build():
            box(name, (0, 0, 0), (w, h, 0.026), mats.bow_black, bevel=0.003)
            box(name + "_foot", (0, h / 2 + 0.004, -0.004), (w * 0.55, 0.016, 0.014), mats.bow_black, bevel=0.002)
            box(name + "_bezel", (0, 0, 0.0135), (lens[0] + 0.006, lens[1] + 0.006, 0.003), mats.bow_black, bevel=0.001)
            o = box((lit or name) + "_lens", (0, 0, 0.0150), (*lens, 0.002),
                    mats.lens["caution_dark"] if lit else mats.dial, bevel=0.0006)
            if lit:
                lamp(lit, o, "lock_shoot", "caution_dark")
        placed(m, build)
        return m

    for s, x in LOCK_SHOOT:
        light("bow_lock_shoot_" + s, x, 0.054, 0.044, (0.026, 0.026), "lamp_lock_shoot_" + s)
    m = light("bow_ar_ready", -0.191, 0.049, 0.030, (0.034, 0.018))
    lamp("lamp_ar_ready", kit.text_decal("lamp_ar_ready_text", "READY", mats.lens["ar_ready"], m @ Vector((0, 0, 0.05)),
                                         tuple(-(m.to_3x3().col[2])), 0.0065, tuple(m.to_3x3().col[0]), off=0.0008),
         "ar_rdy", "ar_ready")

    # The standby compass: a wedge housing under the frame, its case with the card's window and the lubber line.
    m, _ = _hung(0.190, 0.052, 0.028)
    m = Matrix.Translation(m.translation)
    aft = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0))).to_4x4()  # upright, facing aft: x right, y up, z aft
    m = m @ aft

    def compass():
        kit.sweep("bow_compass_housing", mats.bow_black,
                  [(-0.036, -0.044), (0.036, -0.044), (0.036, 0.046), (-0.036, 0.022)], [(0, 0, -0.024), (0, 0, 0.012)],
                  bevel=0.003, smooth=False, ref=(0, 1, 0))
        ring = [(0.0325 * math.cos(t), 0.0325 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 33)]
        kit.sweep("bow_compass_ring", mats.bow_black, kit.rounded_rect(0.005, 0.012, 0.0015),
                  [(u, w - 0.011, 0.017) for u, w in ring], ref=(0, 0, 1))
        for e in (1, -1):  # the face over and under the card's window
            seg = [(0.031 * math.cos(t), e * 0.031 * math.sin(t) - 0.011) for t in np.linspace(0.31, math.pi - 0.31, 17)]
            kit.sweep("bow_compass_face", mats.dial, seg, [(0, 0, 0.011), (0, 0, 0.0205)], smooth=False, ref=(0, 1, 0))
        box("bow_compass_lubber", (0, -0.011, 0.0208), (0.0012, 0.020, 0.0008), mats.bow_print, bevel=0)
    placed(m, compass)
    drum = m @ Vector((0, -0.011, -0.0035))
    card = []

    def build_card():
        card.append(cyl("bowcard_drum", (0, 0, 0), 0.0235, 0.018, mats.dial, rot=FLAT, verts=36))
        for k in range(36):  # 10 deg marks; seen from aft the headings grow to the left
            t = math.radians(-90 - k * 10)
            c, s = math.cos(t), math.sin(t)
            tall = 0.0055 if k % 3 == 0 else 0.0035
            card.append(box("bowcard_mark", (0.0236 * c, 0.0236 * s, -0.0085 + tall / 2), (0.0005, 0.0008, tall),
                            mats.bow_print, rot=(0, 0, math.degrees(t)), bevel=0))
            if k % 3 == 0:
                name = {0: "N", 9: "E", 18: "S", 27: "W"}.get(k, str(k))
                card.append(kit.text_decal("bowcard_text", name, mats.bow_print, Vector((0.05 * c, 0.05 * s, 0.0030)),
                                           (-c, -s, 0), 0.0075, (-s, c, 0), off=0.0004))
    placed(Matrix.Translation(drum), build_card)
    anim("compass_card", card, drum, [{"prop": "instrumentation/magnetic-compass/indicated-heading-deg",
                                           "centre": [0, 0, 0], "axis": gltf(Vector((0, 0, 1))), "factor": 1.0,
                                           "offset": 0.0}])

    # Three convex mirrors, each on two posts (P4, P7), turned so the pilot's eye sees what `to` points at: straight
    # aft over the seat in the middle one, aft and a little outboard in the side ones (inferred).
    for name, a, length, to in MIRRORS:
        m = frame(a, *MIRROR_AT)
        o = m.translation
        n = ((-o).normalized() + Vector(to).normalized()).normalized()
        x = m.to_3x3().col[0]
        x = (x - n * x.dot(n)).normalized()
        face = Matrix.Translation(o) @ Matrix((x, n.cross(x), n)).transposed().to_4x4()
        placed(face, lambda: mirror_part(name, length, 0.042, mats))
        for s in (-1, 1):
            foot = frame(a + s * math.degrees(length * 0.30 / 0.47), 0.022, 0.026).translation
            kit.sweep(f"bow_mirror_{name}_post{s}", mats.bow_black, kit.rounded_rect(0.004, 0.004, 0.001),
                      [face @ Vector((s * length * 0.30, 0.002, -0.0085)), foot], ref=(0, 1, 0))

    # The chart light on its joint, turned up out of the view, between the centre mirror and the ready light.
    m = frame(-17.6, 0.016, 0.040)

    def chart():
        cyl("bow_chart_joint", (0, 0, 0.004), 0.008, 0.012, mats.bow_black, rot=FLAT, verts=16)
        kit.sweep("bow_chart_arm", mats.bow_black, kit.rounded_rect(0.006, 0.006, 0.002),
                  [(0, 0, 0.010), (0, -0.016, 0.016)], ref=(1, 0, 0))
        cyl("bow_chart_lamp", (0.010, -0.018, 0.018), 0.0075, 0.040, mats.bow_black, rot=(0, 90, 0), verts=16)
        cyl("bow_chart_lens", (0.0305, -0.018, 0.018), 0.006, 0.002, mats.bow_black, rot=(0, 90, 0), verts=16)
    placed(m, chart)

    # A hand grip each side, low on the frame.
    for s in (-1, 1):
        ends = [frame(s * a, 0.020, 0.028) for a in GRIP]
        p, q = (e.translation for e in ends)
        inward = -(ends[0].to_3x3().col[1] + ends[1].to_3x3().col[1]).normalized() * 0.040
        path = [p + inward * math.sin(t) ** 0.4 + (q - p) * (0.5 - 0.5 * math.copysign(abs(math.cos(t)) ** 0.4, math.cos(t)))
                for t in np.linspace(0, math.pi, 21)]
        kit.sweep(f"bow_grip{s}", mats.bow_black, [(0.0055 * math.cos(t), 0.0055 * math.sin(t))
                                             for t in np.linspace(0, 2 * math.pi, 10, endpoint=False)],
                  [tuple(v) for v in path], ref=(0, 1, 0))


def build(mats, placed, anim, gltf, lamp):
    """The arch (fixed) and the canopy's front frame with its parts."""
    paint_m = mats.arch_paint
    strip("arch_face", ARCH, paint_m, 0.5, 1.0)
    # P2: a small dark fitting on the lip at the arch's top
    placed(frame(0.0, LIP - 0.004, 0.001), lambda: kit.box("arch_fitting", (0, 0, 0), (0.060, 0.014, 0.006),
                                                           mats.bow_black, bevel=0.002))
    strip("bow_frame", BOW, paint_m, 0.0, 0.5, caps=True)
    strip("bow_seal", SEAL, mats.bow_seal, 0.0, 0.5)
    parts(mats, placed, anim, gltf, lamp)
