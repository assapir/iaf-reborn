# The Epic Fury campaign's strike targets as textured models (modern-iaf/docs/campaign-plan.md §16.10): the Emad's
# launcher (an Iveco Trakker tractor and the erector semi-trailer with the missile), the Matla-ul-Fajr radar (the same
# tractor in olive and its antenna semi-trailer), a command post and a production plant, each after one real Iranian
# type or site.
#
# - The vehicles are each baked into one material per part (a 1024 px colour atlas and a normal atlas, the ambient
#   occlusion baked into the colour): their parts are built here with the CC0 ambientCG textures setup downloads
#   (assets/thirdparty/ambientcg: Metal016, Rubber004, Concrete034, Plaster003, CorrugatedSteel005) and decals drawn
#   here (panels, doors, hinges, louvres, the wheels' faces), then Cycles bakes them onto the part's own UV atlas.
# - The tractor is "2007 Iveco Trakker 420 6x4" by tonielpro520 (Sketchfab, CC BY 4.0;
#   assets/source/campaign_models/, the user's own download of 9 December 2026): its 115,000 triangles baked (colour
#   from its vertex colours, the red cab repainted, the rims picked out; normals and occlusion) onto a decimated copy.
# - The missile is the game's Emad model (shared/extra/models/emad, CC BY 4.0), its own material.
# - The buildings keep their OpenStreetMap outlines (© OpenStreetMap contributors, ODbL; Isfahan's plant has none and is
#   laid out as the imagery shows its neighbour) and have tiling materials (walls with windows or corrugated sheet,
#   roofs, metal fittings, a chain-link fence); their heights, roofs' shapes, windows, vents, berms and fences are
#   inferred (satellite imagery looked at only).
#
# Front along -Z (glTF), on the ground at the footprint's middle (the shelter's own, ORIGIN). Blender's frame here:
# x right, y forward, z up, metres. Run once by hand, then committed (it reads assets/, which the repository does
# not hold):
#
#   blender -b --factory-startup -P tools/enemy_models/targets.py -- shared/extra/models [name ...]
import math
import os
import sys
import tempfile
import zipfile

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "plane"))
from glb_ktx2 import read_glb, write_glb  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
ACG = os.path.join(ROOT, "assets", "thirdparty", "ambientcg")
ACG_ZIPS = os.path.join(ROOT, "assets", "source", "ambientcg")
EMAD = os.path.join(ROOT, "shared", "extra", "models", "emad", "emad.glb")
TRAKKER = os.path.join(ROOT, "assets", "source", "campaign_models", "2007_iveco_trakker_420_6x4.zip")
T = 512  # the source textures' side (px)
ATLAS = 1024  # a baked part's atlas side (px)

# sRGB paints, read off the reference photographs (inferred).
TAN = (0.80, 0.68, 0.47)
OLIVE = (0.47, 0.50, 0.38)
GREY_GREEN = (0.50, 0.53, 0.45)
RADAR_OLIVE = (0.55, 0.60, 0.45)
WHITE = (0.86, 0.86, 0.84)
DARK = (0.10, 0.10, 0.095)
STEEL = (0.55, 0.56, 0.56)
GLASS = (0.06, 0.08, 0.10)


# ---------------------------------------------------------------------------------------------------------------
# Textures: numpy arrays (rows from the bottom, as Blender's pixels), values 0..1; normals OpenGL-encoded.

_acg = {}


def acg(mid, kind):
    """An ambientCG map (Color, NormalGL) at T px wide."""
    k = (mid, kind)
    if k not in _acg:
        name = "%s_2K-JPG_%s.jpg" % (mid, kind)
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(ACG, mid, name)
            if not os.path.exists(p):  # setup keeps the zip and deletes its pictures
                with zipfile.ZipFile(os.path.join(ACG_ZIPS, "%s_2K-JPG.zip" % mid)) as z:
                    p = z.extract(name, d)
            im = bpy.data.images.load(p)
            w, h = im.size  # reads the file before the folder goes
            im.scale(T, max(1, T * h // w))
        a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(a)
        _acg[k] = a.reshape(im.size[1], im.size[0], 4)[:, :, :3].copy()
        bpy.data.images.remove(im)
    return _acg[k]


def tile(a, w, h, px_per_repeat):
    """Texture `a` repeated over w x h px, one repeat every px_per_repeat px."""
    ih, iw = a.shape[:2]
    ys = (np.arange(h) * ih / px_per_repeat).astype(int) % ih
    xs = (np.arange(w) * iw / px_per_repeat).astype(int) % iw
    return a[np.ix_(ys, xs)]


def tint(mid, rgb, contrast):
    """A material's colour map as a paint: its brightness about the mean, `contrast` of it, times the colour."""
    c = acg(mid, "Color")
    lum = c.mean(2)
    m = 1.0 + contrast * (lum / lum.mean() - 1.0)
    return np.clip(np.array(rgb, np.float32)[None, None, :] * m[:, :, None], 0, 1)


def dec(n):
    return n * 2.0 - 1.0


def enc(v):
    v = v / np.linalg.norm(v, axis=2, keepdims=True)
    return v * 0.5 + 0.5


def soften(n, s):
    v = dec(n)
    v[:, :, :2] *= s
    return enc(v)


def h2n(h, k):
    """A height field (rows from the bottom) as a normal map, `k` its strength."""
    gy, gx = np.gradient(h)
    return enc(np.dstack([-gx * k, -gy * k, np.ones_like(h)]))


def blend(a, b):
    """Two normal maps added (the detail on the base)."""
    va, vb = dec(a), dec(b)
    return enc(np.dstack([va[:, :, 0] + vb[:, :, 0], va[:, :, 1] + vb[:, :, 1], va[:, :, 2]]))


def to_image(name, a, data=False, alpha=None):
    h, w = a.shape[:2]
    im = bpy.data.images.new(name, w, h, alpha=alpha is not None)
    if data:
        im.colorspace_settings.name = "Non-Color"
    px = np.ones((h, w, 4), np.float32)
    px[:, :, :3] = np.clip(a, 0, 1)
    if alpha is not None:
        px[:, :, 3] = alpha
    im.pixels.foreach_set(px.ravel())
    im.pack()
    return im


class Canvas:
    """A decal drawn in metres: `w` x `h` m at `ppm` px a metre over a paint (`mid`'s colour map tinted, a repeat every
    `rep` m) with its normal map; rectangles, seams and circles change its colour and its height."""

    def __init__(self, w, h, ppm, rgb, mid="Metal016", contrast=0.25, rep=1.5, nsoft=0.5):
        self.ppm = ppm
        self.W, self.H = max(4, int(w * ppm)), max(4, int(h * ppm))
        self.c = tile(tint(mid, rgb, contrast), self.W, self.H, rep * ppm).copy()
        self.n = tile(soften(acg(mid, "NormalGL"), nsoft), self.W, self.H, rep * ppm)
        self.h = np.zeros((self.H, self.W), np.float32)
        yy, xx = np.mgrid[0:self.H, 0:self.W]
        self.x, self.y = (xx + 0.5) / ppm, (yy + 0.5) / ppm

    def _sl(self, x0, y0, x1, y1):
        p = self.ppm
        return (slice(max(0, int(round(min(y0, y1) * p))), max(0, int(round(max(y0, y1) * p)))),
                slice(max(0, int(round(min(x0, x1) * p))), max(0, int(round(max(x0, x1) * p)))))

    def rect(self, x0, y0, x1, y1, rgb=None, mul=None, dh=0.0):
        s = self._sl(x0, y0, x1, y1)
        if rgb is not None:
            self.c[s] = rgb
        if mul is not None:
            self.c[s] *= mul
        self.h[s] += dh

    def seam(self, x0, y0, x1, y1, w=0.012, mul=0.6, dh=-1.0):
        """A rectangle's outline as a groove (a panel's or door's edge)."""
        for a in ((x0, y0, x1, y0 + w), (x0, y1 - w, x1, y1), (x0, y0, x0 + w, y1), (x1 - w, y0, x1, y1)):
            self.rect(*a, mul=mul, dh=dh)

    def circle(self, cx, cy, r, rgb=None, mul=None, dh=0.0, ring=None):
        d = np.hypot(self.x - cx, self.y - cy)
        m = (d < r) if ring is None else ((d < r) & (d > r - ring))
        if rgb is not None:
            self.c[m] = rgb
        if mul is not None:
            self.c[m] *= mul
        self.h[m] += dh

    def louvres(self, x0, y0, x1, y1, pitch=0.05):
        """Horizontal slats: dark gaps under lit lips."""
        self.rect(x0, y0, x1, y1, mul=0.8)
        y = y0
        while y < y1 - pitch * 0.5:
            self.rect(x0, y, x1, y + pitch * 0.45, mul=0.35, dh=-1.0)
            self.rect(x0, y + pitch * 0.45, x1, y + pitch * 0.6, mul=1.15, dh=0.5)
            y += pitch
        self.seam(x0, y0, x1, y1)

    def normal(self, k=2.0):
        return blend(self.n, h2n(self.h, k))


# ---------------------------------------------------------------------------------------------------------------
# Source materials: each a colour and a normal image on the "src" UVs. A tiling one has its metres per repeat (faces
# get planar UVs in metres); a decal has none (its faces' UVs are given, 0..1 over the decal).

SRC = {}


def source(name, col, nrm, size=None, rough=0.6, metal=0.0, alpha=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "src"
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = to_image(name + "_c", col, alpha=alpha)
    nt.links.new(uv.outputs[0], tc.inputs[0])
    nt.links.new(tc.outputs["Color"], b.inputs["Base Color"])
    if alpha is not None:  # cut out at one half (glTF's alphaMode MASK)
        gt = nt.nodes.new("ShaderNodeMath")
        gt.operation = "GREATER_THAN"
        gt.inputs[1].default_value = 0.5
        nt.links.new(tc.outputs["Alpha"], gt.inputs[0])
        nt.links.new(gt.outputs[0], b.inputs["Alpha"])
    m.use_backface_culling = alpha is None
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = to_image(name + "_n", nrm, data=True)
    nt.links.new(uv.outputs[0], tn.inputs[0])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "src"
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    SRC[name] = (m, size)
    return m


def paint(name, rgb, mid="Metal016", contrast=0.25, size=1.5, nsoft=0.5, rough=0.6):
    """A tiling paint: `mid`'s colour map tinted `rgb`, its normal map softened."""
    source(name, tint(mid, rgb, contrast), soften(acg(mid, "NormalGL"), nsoft), size, rough)


def decal(name, cv, k=2.0, rough=0.6):
    source(name, cv.c, cv.normal(k), None, rough)


def flat(name, rgb, rough=0.4):
    source(name, np.full((8, 8, 3), rgb, np.float32), np.full((8, 8, 3), (0.5, 0.5, 1.0), np.float32), 1.0, rough)


# ---------------------------------------------------------------------------------------------------------------
# A part: one mesh of source-material faces.


def _faces_since(bm, before):
    """The faces not in the set `before` (a piece just built, bevelled or not)."""
    return [f for f in bm.faces if f not in before]


class Kit:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("src")
        self.mats = []

    def mi(self, s):
        if s not in self.mats:
            self.mats.append(s)
        return self.mats.index(s)

    def _planar(self, f, size):
        f.normal_update()
        n = f.normal
        a = max(range(3), key=lambda i: abs(n[i]))
        ax = {0: (1, 2), 1: (0, 2), 2: (0, 1)}[a]
        for lp in f.loops:
            lp[self.uv].uv = (lp.vert.co[ax[0]] / size, lp.vert.co[ax[1]] / size)

    def face(self, pts, src, uvs=None):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        f.material_index = self.mi(src)
        if uvs is None:
            self._planar(f, SRC[src][1] or 1.0)
        else:
            for lp, uv in zip(f.loops, uvs):
                lp[self.uv].uv = uv
        return f

    def box(self, lo, hi, src, bevel=0.0, sides=None, skip=()):
        """An axis-aligned box from corner `lo` to `hi`, its edges chamfered `bevel` m; `sides` {"+x": decal, ...}: that
        side's rectangle carries the decal (u along y for ±x, along x for ±y, v up; for ±z u = x, v = y), mirrored on
        the -x and +y sides so the decal reads from outside; `skip`: sides left out."""
        bm = self.bm
        before = set(bm.faces)
        lo, hi = Vector(lo), Vector(hi)
        v = [bm.verts.new((hi.x if i & 1 else lo.x, hi.y if i & 2 else lo.y, hi.z if i & 4 else lo.z))
             for i in range(8)]
        quads = {"-x": (0, 4, 6, 2), "+x": (1, 3, 7, 5), "-y": (0, 1, 5, 4), "+y": (2, 6, 7, 3),
                 "-z": (0, 2, 3, 1), "+z": (4, 5, 7, 6)}
        for k, q in quads.items():
            if k not in skip:
                bm.faces.new([v[i] for i in q])
        new = _faces_since(bm, before)
        if bevel > 0:
            edges = {e for f in new for e in f.edges if len(e.link_faces) == 2}
            bmesh.ops.bevel(bm, geom=list(edges), offset=bevel, segments=1, affect="EDGES", profile=0.5,
                            clamp_overlap=True)
            new = _faces_since(bm, before)
        self.paint_faces(new, lo, hi, src, sides or {})

    def paint_faces(self, faces, lo, hi, src, sides):
        size = hi - lo
        for f in faces:
            f.normal_update()
            n = f.normal
            a = max(range(3), key=lambda i: abs(n[i]))
            key = ("+" if n[a] > 0 else "-") + "xyz"[a]
            d = sides.get(key) if abs(n[a]) > 0.95 else None
            if d is None:
                f.material_index = self.mi(src)
                self._planar(f, SRC[src][1] or 1.0)
                continue
            f.material_index = self.mi(d)
            hx, vx = {0: (1, 2), 1: (0, 2), 2: (0, 1)}[a]
            flip = key in ("-x", "+y")
            for lp in f.loops:
                u = (lp.vert.co[hx] - lo[hx]) / size[hx]
                lp[self.uv].uv = (1 - u if flip else u, (lp.vert.co[vx] - lo[vx]) / size[vx])

    def rings(self, o, d, prof, n, srcs, phase=0.5, uvf=None):
        """A closed body of revolution about the axis through `o` along `d`: `prof` [(t, r)] along it (r = 0 closes
        an end); band k painted srcs[k]; `uvf(point, k, i)` gives a band's UVs (None: planar)."""
        bm = self.bm
        o, d = Vector(o), Vector(d).normalized()
        u = d.cross(Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))).normalized()
        w = d.cross(u)
        ring = []
        for t, r in prof:
            if r == 0:
                ring.append([bm.verts.new(o + d * t)])
            else:
                ring.append([bm.verts.new(o + d * t + (u * math.cos(2 * math.pi * (i + phase) / n) +
                                                        w * math.sin(2 * math.pi * (i + phase) / n)) * r)
                             for i in range(n)])
        made = []
        for k in range(len(prof) - 1):
            a, b = ring[k], ring[k + 1]
            if len(a) == 1 and len(b) == 1:
                continue
            for i in range(n):
                j = (i + 1) % n
                if len(a) == 1:
                    vs = [a[0], b[j], b[i]]
                elif len(b) == 1:
                    vs = [a[i], a[j], b[0]]
                else:
                    vs = [a[i], a[j], b[j], b[i]]
                f = bm.faces.new(vs)
                f.material_index = self.mi(srcs[k])
                made.append((f, k, i))
        bmesh.ops.recalc_face_normals(bm, faces=[f for f, _, _ in made])
        for f, k, i in made:
            if uvf is None or uvf(None, k, i) is None:
                self._planar(f, SRC[srcs[k]][1] or 1.0)
            else:
                for lp in f.loops:
                    lp[self.uv].uv = uvf(lp.vert.co, k, i)
        return made

    def cyl(self, a, b, r, src, n=10):
        """A capped cylinder from point a to point b."""
        a, b = Vector(a), Vector(b)
        L = (b - a).length
        self.rings(a, b - a, [(0, 0), (0, r), (L, r), (L, 0)], n, [src] * 3)

    def rod(self, a, b, t, src, n=4):
        """A thin rod (an n-sided prism, capped) from a to b, `t` m across."""
        self.cyl(a, b, t / 2, src, n)

    def wheel(self, x, y, r, w, face, outward, n=16, z=None):
        """A tyre with its rim: its axle along x at (x, y), r up (or `z`); `outward` +1 or -1 (the side its face, the
        decal `face`, looks to); the tread "tread", the inner side rubber."""
        zc = r if z is None else z
        t0 = -w / 2
        prof = [(t0, 0), (t0, 0.6 * r), (t0 + 0.03 * w, 0.93 * r), (t0 + 0.12 * w, r), (w / 2 - 0.12 * w, r),
                (w / 2 - 0.03 * w, 0.93 * r), (w / 2, 0.63 * r), (w / 2 - 0.03, 0.58 * r), (w / 2 - 0.1, 0.5 * r),
                (w / 2 - 0.1, 0.17 * r), (w / 2 - 0.05, 0.12 * r), (w / 2 - 0.05, 0)]
        srcs = ["rubber", "rubber", "rubber", "tread", "rubber"] + [face] * 6

        def uvf(p, k, i):
            if k == 3:
                if p is None:
                    return 1
                a = (math.atan2(p.z - zc, p.y - y) / (2 * math.pi)) % 1.0
                return (a * 6.0, ((p.x - x) * outward - t0) / w)
            if k >= 5:
                if p is None:
                    return 1
                return (0.5 + (p.y - y) / (2 * r) * outward, 0.5 + (p.z - zc) / (2 * r))
            return None

        made = self.rings((x, y, zc), (outward, 0, 0), prof, n, srcs, uvf=uvf)
        for f, k, i in made:  # the tread's wrap: a face across u = 6 -> 0 continues past 6
            if k == 3:
                us = [lp[self.uv].uv[0] for lp in f.loops]
                if max(us) - min(us) > 3.0:
                    for lp in f.loops:
                        if lp[self.uv].uv[0] < 3.0:
                            lp[self.uv].uv[0] += 6.0

    def obj(self, name):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for s in self.mats:
            me.materials.append(SRC[s][0])
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def common_sources():
    """The wheels' and fittings' sources every model shares."""
    source("rubber", tint("Rubber004", (0.09, 0.09, 0.085), 0.5), soften(acg("Rubber004", "NormalGL"), 0.8), 0.5, 0.9)
    tr = Canvas(1.0, 1.0, 256, (0.08, 0.08, 0.075), "Rubber004", 0.5, 0.5, 0.8)
    for k in range(6):  # tread blocks: two rows of lugs, a groove between
        y = k / 6
        tr.rect(0.0, y, 0.42, y + 0.1, mul=1.3, dh=1.0)
        tr.rect(0.58, y + 0.08, 1.0, y + 0.18, mul=1.3, dh=1.0)
    decal("tread", tr, 3.0, 0.9)
    paint("dark", DARK, contrast=0.3, size=1.0, nsoft=0.6)
    paint("steel", STEEL, contrast=0.35, size=1.0, nsoft=0.4, rough=0.45)
    flat("glass", GLASS, 0.1)
    flat("red_lamp", (0.55, 0.05, 0.04), 0.2)


def wheel_face(name, rim_rgb, bolts=10, holes=8):
    """A wheel's outer face (the tyre's sidewall and the rim, 1 x 1 over the wheel's diameter)."""
    cv = Canvas(1.0, 1.0, 256, (0.085, 0.085, 0.08), "Rubber004", 0.4, 0.5, 0.6)
    c = 0.5
    cv.circle(c, c, 0.47, mul=1.15, ring=0.01, dh=0.5)  # the sidewall's moulded ring
    cv.circle(c, c, 0.31, rgb=rim_rgb, dh=0.0)
    cv.circle(c, c, 0.31, mul=0.55, ring=0.012, dh=-1.0)  # the rim's edge
    cv.circle(c, c, 0.27, mul=0.8, ring=0.01, dh=-0.5)
    for k in range(holes):  # the disc's hand holes
        a = 2 * math.pi * (k + 0.5) / holes
        cv.circle(c + 0.2 * math.cos(a), c + 0.2 * math.sin(a), 0.035, rgb=(0.04, 0.04, 0.04), dh=-1.0)
    cv.circle(c, c, 0.12, mul=0.85, dh=0.5)  # the hub
    for k in range(bolts):
        a = 2 * math.pi * k / bolts
        cv.circle(c + 0.095 * math.cos(a), c + 0.095 * math.sin(a), 0.011, mul=0.5, dh=1.0)
    cv.circle(c, c, 0.05, mul=0.6, dh=1.0)
    decal(name, cv, 2.5, 0.5)


# ---------------------------------------------------------------------------------------------------------------
# Baking: a part's own UV atlas ("bake"), its sources' colour, normal and occlusion baked to it; then one material.


def _select(objs, active):
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active


def unwrap(o, margin=0.003):
    me = o.data
    uv = me.uv_layers.new(name="bake")
    me.uv_layers.active = uv
    uv.active_render = True
    _select([o], o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=margin, area_weight=0.0,
                             scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=margin, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def _img_pixels(im):
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(a)
    return a.reshape(im.size[1], im.size[0], 4)


def bake(o, name, high=None, ao_k=0.7, size=ATLAS):
    """Bakes part `o` (unwrapped here) into its colour and normal atlases (from `high`'s surface when given, else its
    own sources) and gives it one material. Every other object in the scene (and a ground plane) shades the
    occlusion."""
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 6
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    sc.world.light_settings.distance = 0.8  # the occlusion's reach (m): creases and contacts, not the whole sky
    unwrap(o)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    ground = bpy.context.object
    imgs = {}
    for kind in ("c", "ao", "n"):
        im = bpy.data.images.new("%s_%s" % (name, kind), size, size, alpha=False)
        if kind != "c":
            im.colorspace_settings.name = "Non-Color"
        imgs[kind] = im
    for m in o.data.materials:
        node = m.node_tree.nodes.get("bake_target") or m.node_tree.nodes.new("ShaderNodeTexImage")
        node.name = "bake_target"
    sel = [o] if high is None else [high, o]

    def run(kind, btype, samples, **kw):
        for m in o.data.materials:
            n = m.node_tree.nodes["bake_target"]
            n.image = imgs[kind]
            m.node_tree.nodes.active = n
        sc.cycles.samples = samples
        _select(sel if btype != "AO" else [o], o)
        if high is not None and btype != "AO":
            kw.update(use_selected_to_active=True, cage_extrusion=0.1, max_ray_distance=0.3)
        bpy.ops.object.bake(type=btype, margin=6, **kw)

    run("c", "DIFFUSE", 4, pass_filter={"COLOR"})
    if high is not None:
        high.hide_render = True  # the low part's own occlusion (the high copy would cover it)
    run("ao", "AO", 48)
    if high is not None:
        high.hide_render = False
    run("n", "NORMAL", 4, normal_space="TANGENT")
    bpy.data.objects.remove(ground)
    c, ao = _img_pixels(imgs["c"]), _img_pixels(imgs["ao"])
    out = c.copy()
    out[:, :, :3] *= (1.0 - ao_k + ao_k * ao[:, :, :1])
    final_c = bpy.data.images.new(name + "_colour", size, size, alpha=False)
    final_c.pixels.foreach_set(out.ravel())
    final_c.pack()
    imgs["n"].pack()
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexImage")
    tc.image = final_c
    nt.links.new(tc.outputs["Color"], b.inputs["Base Color"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = imgs["n"]
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = 0.7
    b.inputs["Metallic"].default_value = 0.0
    m.use_backface_culling = True
    me = o.data
    me.materials.clear()
    me.materials.append(m)
    for p in me.polygons:
        p.material_index = 0
    if "src" in me.uv_layers:
        me.uv_layers.remove(me.uv_layers["src"])
    return o


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# ---------------------------------------------------------------------------------------------------------------
# The Iveco Trakker 420 6x4 tractor (tonielpro520, CC BY 4.0): its axles at y -2.40, -1.07 (the tandem) and 2.30 in
# the source, its middle at x 0.345 (read off the source's ground contacts).

TRAKKER_TANDEM = -1.735
TRAKKER_AXLES = (-2.40, -1.07, 2.30)
TRAKKER_X = 0.345


def trakker_cage(kit):
    """Our low-poly Trakker, the source's surfaces baked onto it (the source's 115,000 triangles do not decimate
    cleanly: its panels are separate shells). Measured off the source's side, front and top views in its own frame
    (x about its middle, the front axle at y 2.30, the tandem at -1.07 and -2.40)."""
    # the cab: its side profile (y, z) across x ±1.23, its edges chamfered
    prof = [(3.72, 0.75), (3.72, 1.3), (3.69, 1.32), (3.69, 2.13), (3.62, 2.15), (3.48, 2.92), (3.44, 3.12),
            (1.5, 3.12), (1.5, 1.35), (1.72, 1.35), (1.75, 1.2), (1.85, 1.42), (2.3, 1.55), (2.75, 1.42),
            (2.88, 1.2), (2.95, 0.75)]
    bm = kit.bm
    before = set(bm.faces)
    L = [bm.verts.new((-1.23, y, z)) for y, z in prof]
    R = [bm.verts.new((1.23, y, z)) for y, z in prof]
    n = len(prof)
    bm.faces.new(L[::-1])
    bm.faces.new(R)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([L[i], L[j], R[j], R[i]])
    new = _faces_since(bm, before)
    bmesh.ops.recalc_face_normals(bm, faces=new)
    edges = [e for e in {e for f in new for e in f.edges} if abs(e.verts[0].co.x - e.verts[1].co.x) > 1.0]
    bmesh.ops.bevel(bm, geom=edges, offset=0.07, segments=2, affect="EDGES", profile=0.5, clamp_overlap=True)
    for f in _faces_since(bm, before):
        f.material_index = kit.mi("dark")
        kit._planar(f, 1.0)
    for s in (-1, 1):  # the mirrors on their arms
        kit.box((s * 1.36 - 0.09, 3.3, 2.15), (s * 1.36 + 0.09, 3.4, 2.65), "dark")
        kit.rod((s * 1.2, 3.4, 2.6), (s * 1.36, 3.35, 2.6), 0.04, "dark")
        kit.rod((s * 1.2, 3.4, 2.2), (s * 1.36, 3.35, 2.2), 0.04, "dark")
    # the chassis: rails, cross members, the fifth wheel, the tanks and boxes, the exhaust and the air intake
    for s in (-1, 1):
        x0, x1 = _xs(s, 0.38, 0.47)
        kit.box((x0, -3.35, 0.92), (x1, 3.0, 1.18), "dark")
    for y in (-3.2, -1.7, 0.0, 1.4):
        kit.box((-0.38, y - 0.08, 0.95), (0.38, y + 0.08, 1.15), "dark")
    kit.box((-0.5, -1.85, 1.18), (0.5, -1.14, 1.32), "dark", 0.03)
    kit.box((0.52, 0.07, 0.42), (1.23, 1.44, 0.8), "dark", 0.08)
    kit.box((-1.14, 0.32, 0.45), (-0.6, 1.07, 0.85), "dark", 0.03)
    for x in (-0.65, -0.92):
        kit.cyl((x, -0.35, 0.85), (x, 0.23, 0.85), 0.13, "dark", 10)
    kit.cyl((1.0, 1.05, 1.3), (1.0, 1.05, 2.75), 0.13, "dark", 10)
    kit.cyl((1.0, 1.05, 2.75), (1.0, 1.05, 3.7), 0.06, "dark", 8)
    kit.box((-1.1, 1.2, 1.6), (-0.85, 1.45, 3.0), "dark")
    # the running gear: the front singles, the rear duals, the axles, the rear wings
    for s in (-1, 1):
        kit.wheel(s * 1.13, 2.30, 0.54, 0.34, "dark", s, n=18)
        for y in (-1.07, -2.40):
            kit.wheel(s * 1.14, y, 0.54, 0.32, "dark", s, n=18)
            kit.wheel(s * 0.78, y, 0.54, 0.32, "dark", -s, n=14)
    for y in (2.30, -1.07, -2.40):
        kit.cyl((-0.95, y, 0.54), (0.95, y, 0.54), 0.1, "dark", 8)
    for s in (-1, 1):
        x0, x1 = _xs(s, 0.55, 1.32)
        for y0, y1 in ((-1.6, -0.39), (-3.1, -1.85)):
            kit.box((x0, y0, 1.12), (x1, y1, 1.2), "dark")
        kit.box((x0, -3.15, 0.45), (x1, -3.1, 1.12), "dark")


def trakker(cab_rgb, rim_rgb, at_y, name):
    """The tractor, its tandem's middle at y = at_y, its cab painted `cab_rgb` (the source's red) and its rims
    `rim_rgb`; returns the source (high) and our cage to bake it onto."""
    before = set(bpy.context.scene.objects)
    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(TRAKKER) as z:
            z.extractall(tmp)
        bpy.ops.import_scene.gltf(filepath=os.path.join(tmp, "scene.gltf"))
    new = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in meshes:
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    # the bumper's lower strip dark grey, the windows glass (both black in the source)
    for o in meshes:
        mats = [m.name for m in o.data.materials]
        if "material_1" in mats or "material_2" in mats:
            col = (0.16, 0.16, 0.16) if "material_1" in mats else (0.05, 0.065, 0.08)
            a = o.data.color_attributes["Color"]
            a.data.foreach_set("color", np.tile(np.array([*col, 1.0], np.float32), len(a.data)))
    _select(meshes, meshes[0])
    bpy.ops.object.join()
    hi = bpy.context.object
    hi.name = name + "_high"
    me = hi.data
    dy = at_y - TRAKKER_TANDEM
    me.transform(Matrix.Translation((-TRAKKER_X, dy, 0)))
    a = me.color_attributes["Color"]
    n = len(a.data)
    col = np.empty(n * 4, np.float32)
    a.data.foreach_get("color", col)
    col = col.reshape(n, 4)
    vi = np.empty(n, np.int32)
    me.attributes[".corner_vert"].data.foreach_get("value", vi)
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)[vi]
    red = (col[:, 0] > 0.3) & (col[:, 1] < 0.15)
    col[red, :3] = np.array(cab_rgb, np.float32) * (0.75 + 0.25 * np.minimum(col[red, :1] / 0.9, 1.0))
    for ay in TRAKKER_AXLES:
        d = np.hypot(co[:, 1] - (ay + dy), co[:, 2] - 0.53)
        rim = (d < 0.29) & (np.abs(co[:, 0]) > 0.75) & (col[:, 0] < 0.25)
        col[rim, :3] = rim_rgb
    a.data.foreach_set("color", col.ravel())
    # the source's material: its vertex colours, a fine metal grain over them
    m = bpy.data.materials.new(name + "_src")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    at = nt.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Color"
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = to_image(name + "_grain", tint("Metal016", (1, 1, 1), 0.12))
    tx.projection = "BOX"
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.7, 0.7, 0.7)
    nt.links.new(tc.outputs["Object"], mp.inputs[0])
    nt.links.new(mp.outputs[0], tx.inputs[0])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(at.outputs["Color"], mul.inputs[6])
    nt.links.new(tx.outputs["Color"], mul.inputs[7])
    nt.links.new(mul.outputs[2], b.inputs["Base Color"])
    me.materials.clear()
    me.materials.append(m)
    kit = Kit()
    trakker_cage(kit)
    lo = kit.obj(name)
    lo.data.transform(Matrix.Translation((0, dy, 0)))
    return hi, lo


# ---------------------------------------------------------------------------------------------------------------
# The Emad's erector semi-trailer, read off the 2019 parade's side and oblique photographs and the 2016 parade's view
# from above (the Ghadr's, the same trailer; refs in campaign-plan.md §16.10), scaled by the missile's 15.86 m and the
# trailer's 2.5 m width (inferred). y from the tail (0) forward: three axles at the rear, the tan housing 1.0-12.4,
# the erector on it with the missile, the gooseneck 12.4-17.6 on the tractor (the kingpin at y 16.6). The erector, the
# missile and the launch stand turn on one hinge at the tail (PIVOT): the stand, folded up behind the missile's tail,
# comes down under it as the erector raises the missile upright, its base 2.04 m up, as the 2015 test's photograph
# from behind shows; the erector then lowers back empty (campaign-plan.md §16.10).

KINGPIN = 16.6
PIVOT = (0.0, 0.05, 1.35)


def emad_sources():
    paint("tan", TAN, contrast=0.22, size=1.5)
    paint("olive", OLIVE, contrast=0.25, size=1.5)
    paint("grey_green", GREY_GREEN, contrast=0.25, size=1.5)
    wheel_face("wheel_olive", (0.33, 0.36, 0.27))
    # the housing's long sides (11.4 x 1.8 m, u from the tail): the rear lockers, the middle doors, the front door
    # with its porthole, the hinges; the left side the same (mirrored, inferred)
    cv = Canvas(11.4, 1.8, 90, TAN, contrast=0.22, rep=1.5)
    x = 0.15
    for w in (1.25, 1.25, 1.25, 1.25):  # the rear lockers: low doors with their handles
        cv.seam(x, 0.12, x + w - 0.05, 1.3)
        cv.rect(x + w - 0.25, 0.7, x + w - 0.15, 0.78, mul=0.5, dh=1.0)
        cv.rect(x, 1.3, x + w - 0.05, 1.34, mul=1.2, dh=1.0)
        x += w
    cv.seam(5.15, 0.05, 6.85, 1.72)  # the middle door (where the banner hangs at the parades)
    cv.seam(6.9, 0.05, 7.6, 1.72)
    cv.rect(7.0, 0.1, 7.5, 1.62, mul=0.45, dh=-1.0)  # the open bay with its grille
    for k in range(9):
        cv.rect(7.05 + k * 0.05, 0.15, 7.07 + k * 0.05, 1.57, mul=1.6, dh=1.0)
    cv.seam(7.65, 0.05, 9.25, 1.72)  # the front door: the porthole, its hinges
    cv.circle(8.9, 1.35, 0.11, rgb=(0.12, 0.13, 0.14), dh=-1.0)
    cv.circle(8.9, 1.35, 0.13, mul=0.7, ring=0.02, dh=1.0)
    for z in (0.3, 1.45):
        cv.rect(7.68, z, 7.75, z + 0.12, mul=0.6, dh=1.0)
    cv.seam(9.3, 0.05, 10.4, 0.9)  # the small hatch low ahead of it
    cv.seam(10.45, 0.05, 11.3, 1.72)
    for k in range(16):  # the housing's panel seams along its top
        cv.rect(0.1 + k * 0.7, 1.72, 0.12 + k * 0.7, 1.8, mul=0.7, dh=-0.5)
    cv.rect(0, 0, 11.4, 0.04, mul=0.6, dh=-1.0)
    cv.rect(0, 1.76, 11.4, 1.8, mul=1.15, dh=0.5)
    decal("housing_side", cv, 2.5)
    # its front (2.5 x 1.8 m): a door each side
    cv = Canvas(2.5, 1.8, 90, TAN, contrast=0.22)
    cv.seam(0.2, 0.05, 1.3, 1.72)
    cv.rect(1.18, 0.8, 1.25, 0.92, mul=0.5, dh=1.0)
    cv.seam(1.4, 0.05, 2.35, 1.72)
    decal("housing_front", cv)
    # the erector's sides (10.5 x 0.7 m): the row of oval lightening holes, a flange top and bottom
    cv = Canvas(10.5, 0.7, 90, GREY_GREEN, contrast=0.25)
    cv.rect(0, 0.6, 10.5, 0.7, mul=1.15, dh=1.0)
    cv.rect(0, 0, 10.5, 0.07, mul=1.1, dh=1.0)
    for k in range(26):
        cx = 0.35 + k * 0.38
        e = ((cv.x - cx) / 0.13) ** 2 + ((cv.y - 0.36) / 0.17) ** 2
        cv.c[e < 1] *= 0.18
        cv.h[e < 1] -= 1.0
        ring = (e >= 1) & (e < 1.35)
        cv.c[ring] *= 1.2
        cv.h[ring] += 0.5
    decal("erector_side", cv, 3.0)
    # the gooseneck's equipment box (1.6 x 1.1 m sides): louvres, a door
    cv = Canvas(1.6, 1.1, 90, OLIVE)
    cv.louvres(0.1, 0.55, 0.75, 1.0)
    cv.seam(0.85, 0.05, 1.5, 1.05)
    cv.rect(1.38, 0.5, 1.44, 0.6, mul=0.5, dh=1.0)
    decal("olive_box", cv)
    # the locker band under the deck (7.6 x 0.45 m): lockers with latches
    cv = Canvas(7.6, 0.45, 90, OLIVE)
    for k in range(7):
        cv.seam(0.05 + k * 1.08, 0.04, 1.08 + k * 1.08, 0.42)
        cv.rect(0.9 + k * 1.08, 0.2, 0.98 + k * 1.08, 0.26, mul=0.5, dh=1.0)
    decal("lockers", cv)
    # the louvred box at the housing's front-left
    cv = Canvas(0.9, 0.85, 120, TAN)
    cv.louvres(0.08, 0.08, 0.82, 0.78, 0.045)
    decal("tan_louvre", cv)


def _xs(s, a, b):
    """The span between |a| and |b| on side s (-1 left, +1 right), low to high."""
    return min(s * a, s * b), max(s * a, s * b)


def emad_trailer(kit, er, st, legs_down):
    """The semi-trailer's parts into `kit`, its erector's into `er`, its launch stand's into `st`; `legs_down`: standing
    on its landing legs (no tractor under it)."""
    # the running gear: three axles of single wide tyres, the axle beams, the mud flaps
    for y in (1.55, 2.91, 4.27):
        for s in (-1, 1):
            kit.wheel(s * 1.04, y, 0.54, 0.42, "wheel_olive", s)
        kit.cyl((-0.85, y, 0.54), (0.85, y, 0.54), 0.09, "dark", 8)
        kit.box((-0.5, y - 0.35, 0.62), (0.5, y + 0.35, 0.82), "dark")
    for s in (-1, 1):
        x0, x1 = _xs(s, 0.85, 1.24)
        kit.box((x0, 0.6, 0.3), (x1, 0.64, 1.0), "rubber")
    # the frame: the outer rails as the olive band under the housing, the centre beams, the locker band
    kit.box((-1.25, 0.25, 0.95), (1.25, 12.6, 1.35), "olive", 0.03)
    kit.box((-0.55, 0.5, 0.72), (0.55, 13.0, 1.0), "dark", skip=("+z",))
    for s in (-1, 1):
        x0, x1 = _xs(s, 0.6, 1.2)
        kit.box((x0, 5.0, 0.55), (x1, 12.6, 1.0), "olive", 0.02, sides={"-x" if s < 0 else "+x": "lockers"})
    # the rear: the underride bar, lamps, the frame's black end
    kit.box((-1.1, 0.05, 0.5), (1.1, 0.2, 0.68), "dark", 0.02)
    for s in (-1, 1):
        kit.box((s * 0.6 - 0.06, 0.12, 0.68), (s * 0.6 + 0.06, 0.24, 1.0), "dark")
        kit.box((s * 1.05 - 0.12, 0.2, 1.08), (s * 1.05 + 0.12, 0.26, 1.2), "red_lamp")
    kit.box((-1.0, 0.2, 1.35), (1.0, 0.95, 3.15), "dark", 0.04)
    # the launch stand folded up behind the missile's tail: its table (the ring the tail stands on) and its frame,
    # reaching 1.35 m past the tail (the parade's side view) and down to the ground once unfolded about PIVOT
    st.rings((0, 0.44, 3.6), (0, 1, 0), [(0, 0), (0, 0.95), (0.3, 0.95), (0.3, 0.55), (0.25, 0.5), (0.25, 0)], 18,
             ["dark"] * 5)
    st.box((-1.0, -1.3, 2.6), (1.0, 0.44, 4.6), "dark", 0.04)
    # the housing, its louvred box and the ladder at its front-left
    kit.box((-1.25, 1.0, 1.35), (1.25, 12.4, 3.15), "tan", 0.03,
            sides={"+x": "housing_side", "-x": "housing_side", "+y": "housing_front"})
    kit.box((-1.15, 12.4, 2.05), (-0.25, 12.75, 2.95), "tan", 0.02, sides={"+y": "tan_louvre"})
    for y in (12.05, 12.38):
        kit.rod((-1.3, y, 1.0), (-1.3, y, 3.15), 0.05, "tan")
    for k in range(7):
        kit.rod((-1.3, 12.05, 1.25 + k * 0.3), (-1.3, 12.38, 1.25 + k * 0.3), 0.035, "tan")
    # the erector: two box beams beside the missile, the cradle's saddles and clamps, the nose's clamp arms
    for s in (-1, 1):
        x0, x1 = _xs(s, 0.72, 1.05)
        er.box((x0, 1.0, 3.15), (x1, 11.5, 3.85), "grey_green", 0.03,
               sides={"+x": "erector_side", "-x": "erector_side"})
        er.box((x0, 11.5, 3.15), (x1, 12.4, 3.45), "grey_green", 0.03)
    for y in (2.5, 6.0, 9.5):
        er.box((-0.75, y - 0.2, 3.15), (0.75, y + 0.2, 3.3), "grey_green")
        pts = [(math.cos(math.radians(a)) * 0.72, y, 3.6 + math.sin(math.radians(a)) * 0.72)
               for a in range(0, 181, 30)]
        for a, b in zip(pts, pts[1:]):
            er.rod(a, b, 0.1, "grey_green")
    for s in (-1, 1):
        kit.rod((s * 0.85, 12.3, 3.15), (s * 0.55, 12.6, 4.3), 0.12, "grey_green")
    kit.rod((-0.55, 12.6, 4.3), (0.55, 12.6, 4.3), 0.12, "grey_green")
    er.box((-0.08, 8.0, 3.85), (0.08, 8.15, 4.5), "dark")  # the umbilical mast
    # the gooseneck: the drop, the deck over the tractor, the equipment box, the erector's rams
    kit.box((-1.2, 12.4, 1.0), (1.2, 13.3, 1.75), "olive", 0.03)
    kit.box((-1.2, 13.3, 1.32), (1.2, 17.6, 1.75), "olive", 0.03)
    for s in (-1, 1):
        x0, x1 = _xs(s, 1.12, 1.2)
        kit.box((x0, 13.3, 1.75), (x1, 17.6, 1.9), "olive")
    kit.box((-1.15, 15.9, 1.75), (1.15, 17.5, 2.85), "olive", 0.04, sides={"+x": "olive_box", "-x": "olive_box"})
    kit.cyl((0, KINGPIN, 1.32), (0, KINGPIN, 1.2), 0.08, "steel", 8)
    for s in (-1, 1):
        kit.rod((s * 0.75, 15.6, 1.75), (s * 0.75, 12.7, 3.3), 0.26, "olive", 6)
    kit.cyl((0, 15.3, 1.85), (0, 12.6, 3.4), 0.16, "steel", 10)
    kit.cyl((0, 15.0, 1.95), (0, 13.6, 2.55), 0.22, "olive", 10)
    # the landing legs behind the kingpin: down to the ground without a tractor, raised over it
    foot = 0.0 if legs_down else 0.45
    for s in (-1, 1):
        kit.box((s * 0.9 - 0.09, 14.9, foot + 0.1), (s * 0.9 + 0.09, 15.08, 1.32), "olive")
        kit.box((s * 0.9 - 0.2, 14.79, foot), (s * 0.9 + 0.2, 15.19, foot + 0.1), "dark")
    kit.rod((-0.9, 15.0, 0.9), (0.9, 15.0, 0.9), 0.08, "olive")


def _import(path, at):
    """A glb's meshes joined, moved by `at`."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.context.scene.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in meshes:
        o.data.transform(o.matrix_world)
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(Matrix.Translation(at))
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    _select(meshes, meshes[0])
    bpy.ops.object.join()
    return bpy.context.object


def sand(o, rgb):
    """The parade's sand paint on a model: its red parts painted `rgb`, the rest multiplied by it (the game's Emad is
    white with a red nose, as at its 2015 test; the parades' missiles are sand all over)."""
    done = set()
    for m in o.data.materials:
        b = m.node_tree.nodes.get("Principled BSDF")
        if b is None:
            continue
        inp = b.inputs["Base Color"]
        if inp.is_linked:
            for n in m.node_tree.nodes:
                if (n.type == "TEX_IMAGE" and n.image and n.image.name not in done
                        and n.image.colorspace_settings.name != "Non-Color"):
                    done.add(n.image.name)
                    px = _img_pixels(n.image).copy()
                    red = px[:, :, 0] > 1.6 * np.maximum(px[:, :, 1], 0.05)
                    px[:, :, :3] *= np.array(rgb, np.float32)
                    px[red, :3] = np.array(rgb, np.float32) * 0.9
                    n.image.pixels.foreach_set(px.ravel())
                    n.image.pack()
        else:
            c = inp.default_value
            lin = [x ** 2.2 for x in rgb]
            red = c[0] > 1.6 * max(c[1], 0.01)
            inp.default_value = [(lin[i] * 0.8 if red else c[i] * lin[i]) if i < 3 else c[i] for i in range(4)]


def emad_tel():
    """The Emad's launcher as at the 2019 parade: the white Trakker under the trailer's gooseneck, the missile on the
    erector nose forward over the tractor (its 15.86 m from y 16.6 back, its axis 3.6 m up). The erector
    (`emad_erector`), the stand (`emad_stand`) and the missile (`emad`) are parts of their own, each with its origin on
    PIVOT, in their travel place: the game turns them up about their x axis (flight/range.gd `pose_tel`)."""
    common_sources()
    emad_sources()
    kit, er, st = Kit(), Kit(), Kit()
    emad_trailer(kit, er, st, legs_down=False)
    tr, erector, stand = kit.obj("emad_trailer"), er.obj("emad_erector"), st.obj("emad_stand")
    missile = _import(EMAD, (0, 16.6 - 7.93, 3.6))
    missile.name = "emad"
    sand(missile, (0.86, 0.78, 0.6))
    hi, tractor = trakker(WHITE, (0.6, 0.6, 0.58), KINGPIN - 0.3, "emad_tractor")
    bake(tractor, "emad_tractor", high=hi)
    bpy.data.objects.remove(hi)
    bake(tr, "emad_trailer")
    bake(erector, "emad_erector", size=512)
    bake(stand, "emad_stand", size=256)
    for o in (erector, stand, missile):
        o["pivot"] = PIVOT
    return [tr, erector, stand, tractor, missile]


# ---------------------------------------------------------------------------------------------------------------
# The Matla-ul-Fajr VHF early-warning radar set up, as at the 2023 Kermanshah exhibition and the 2020 Tehran one (both
# photographs show the same set: an olive semi-trailer behind a cab-over tractor, its gooseneck carrying two
# equipment shelters, a ribbed shelter body, the telescopic mast at its tail with two booms, each with eight posts
# carrying a Yagi at either end). Sizes inferred from the photographs against the trailer's 2.5 m width: the booms
# 14 m long at 8.5 and 14 m up, each post 3.8 m. y from the tail (0) forward, the kingpin at y 12.2.

RADAR_KINGPIN = 12.2


def radar_sources():
    paint("olive_r", RADAR_OLIVE, contrast=0.22, size=1.5)
    paint("mast_grey", (0.62, 0.63, 0.6), contrast=0.25, size=1.0, rough=0.45)
    wheel_face("wheel_olive_r", (0.4, 0.43, 0.32))
    # the ribbed shelter body's sides (7.4 x 2.4 m): vertical ribs, a door
    cv = Canvas(7.4, 2.4, 80, RADAR_OLIVE, contrast=0.22)
    x = 0.05
    while x < 7.35:
        cv.rect(x, 0.12, x + 0.05, 2.3, mul=1.18, dh=1.0)
        cv.rect(x + 0.05, 0.12, x + 0.08, 2.3, mul=0.7, dh=-0.5)
        x += 0.16
    cv.rect(0, 0, 7.4, 0.12, mul=0.9, dh=1.0)
    cv.rect(0, 2.3, 7.4, 2.4, mul=1.1, dh=1.0)
    cv.rect(5.6, 0.15, 6.5, 2.1, rgb=RADAR_OLIVE)
    cv.seam(5.6, 0.15, 6.5, 2.1)
    cv.rect(6.3, 1.0, 6.36, 1.12, mul=0.5, dh=1.0)
    decal("ribbed", cv, 3.0)
    # an equipment shelter's sides (1.6-1.75 x 2.5 m): a door, louvres
    cv = Canvas(1.7, 2.5, 90, RADAR_OLIVE, contrast=0.22)
    cv.seam(0.08, 0.1, 0.95, 2.35)
    cv.rect(0.82, 1.1, 0.88, 1.25, mul=0.5, dh=1.0)
    cv.louvres(1.05, 1.2, 1.62, 2.3)
    cv.seam(1.02, 0.1, 1.65, 1.0)
    decal("shelter_side", cv)


def yagi(kit, x, y, z):
    """A Yagi pointing to the left (-x) at the top or bottom of a post: its 2 m boom and ten level elements."""
    kit.rod((x + 0.2, y, z), (x - 1.8, y, z), 0.05, "mast_grey", 3)
    for e in range(10):
        h = 0.45 - 0.012 * e
        xx = x + 0.1 - 0.19 * e
        kit.rod((xx, y - h, z), (xx, y + h, z), 0.035, "mast_grey", 3)


def radar_trailer(kit):
    o = "olive_r"
    # two axles at the middle-rear, the frame
    for y in (3.3, 4.65):
        for s in (-1, 1):
            kit.wheel(s * 1.02, y, 0.52, 0.42, "wheel_olive_r", s)
        kit.cyl((-0.85, y, 0.52), (0.85, y, 0.52), 0.09, "dark", 8)
    kit.box((-1.25, 0.0, 0.95), (1.25, 9.0, 1.3), o, 0.03)
    kit.box((-0.5, 0.3, 0.7), (0.5, 9.0, 0.95), "dark", skip=("+z",))
    # the ribbed shelter body, its roof rails
    kit.box((-1.25, 1.4, 1.3), (1.25, 8.8, 3.7), o, 0.04, sides={"+x": "ribbed", "-x": "ribbed"})
    for s in (-1, 1):
        kit.rod((s * 1.15, 1.5, 4.5), (s * 1.15, 8.7, 4.5), 0.05, o)
        for k in range(7):
            kit.rod((s * 1.15, 1.5 + k * 1.2, 3.7), (s * 1.15, 1.5 + k * 1.2, 4.5), 0.04, o)
    # the gooseneck with its two shelters
    kit.box((-1.25, 8.8, 0.9), (1.25, 9.6, 1.6), o, 0.03)
    kit.box((-1.25, 9.6, 1.25), (1.25, 13.4, 1.6), o, 0.03)
    for s in (-1, 1):
        x0, x1 = _xs(s, 1.15, 1.25)
        kit.box((x0, 9.6, 1.6), (x1, 13.4, 2.1), o)
    kit.box((-1.15, 9.7, 1.6), (1.15, 11.3, 4.1), o, 0.04, sides={"+x": "shelter_side", "-x": "shelter_side"})
    kit.box((-1.15, 11.45, 1.6), (1.15, 13.2, 4.1), o, 0.04, sides={"+x": "shelter_side", "-x": "shelter_side"})
    kit.cyl((0, RADAR_KINGPIN, 1.25), (0, RADAR_KINGPIN, 1.13), 0.08, "steel", 8)
    # the outriggers' jacks, down at the four corners
    for y in (0.5, 9.2):
        for s in (-1, 1):
            x0, x1 = _xs(s, 1.25, 2.0)
            kit.box((x0, y - 0.1, 0.95), (x1, y + 0.1, 1.15), o)
            kit.cyl((s * 1.9, y, 1.1), (s * 1.9, y, 0.08), 0.08, "steel", 8)
            kit.box((s * 1.9 - 0.25, y - 0.25, 0.0), (s * 1.9 + 0.25, y + 0.25, 0.08), "dark")
    # the mast at the tail: its base box, the telescopic sections, the head, the two booms
    kit.box((-0.9, 0.0, 1.3), (0.9, 1.3, 2.2), o, 0.04)
    for z0, z1, r in ((1.3, 5.5, 0.24), (5.5, 10.0, 0.19), (10.0, 14.0, 0.15)):
        kit.cyl((0, 0.65, z0), (0, 0.65, z1 + 0.15), r, "mast_grey", 12)
        kit.cyl((0, 0.65, z1 - 0.05), (0, 0.65, z1 + 0.12), r + 0.05, "mast_grey", 12)
    kit.cyl((0, 0.65, 14.0), (0, 0.65, 14.5), 0.2, o, 10)
    for zb in (8.5, 14.0):  # the booms along the trailer (as parked at the exhibitions), the Yagis to the left
        kit.box((-0.2, 0.15, zb - 0.25), (0.2, 1.15, zb + 0.25), o, 0.02)
        kit.box((-0.07, 0.65 - 7.0, zb - 0.07), (0.07, 0.65 + 7.0, zb + 0.07), o)
        for k in range(8):
            y = 0.65 + (k - 3.5) * 1.85
            lean = 0.15 * (1 if k % 2 else -1)
            top, bot = (0.0, y + lean, zb + 1.9), (0.0, y - lean, zb - 1.9)
            kit.rod(bot, top, 0.07, "mast_grey")
            for p, sgn in ((top, 1), (bot, -1)):
                yagi(kit, *p)
                kit.rod((0.0, y, zb + sgn * 0.5), (-0.75, p[1], p[2]), 0.035, "mast_grey", 3)
        kit.rod((0.12, 0.65 - 7.0, zb - 0.12), (0.12, 0.65 + 7.0, zb - 0.12), 0.04, "dark")  # the cables
    kit.box((-0.15, -0.6, 12.9), (0.15, 1.9, 13.05), o)  # the plate under the upper boom


def matla_ul_fajr():
    common_sources()
    radar_sources()
    kit = Kit()
    radar_trailer(kit)
    tr = kit.obj("matla_trailer")
    hi, tractor = trakker(RADAR_OLIVE, (0.36, 0.38, 0.3), RADAR_KINGPIN - 0.3, "matla_tractor")
    bake(tractor, "matla_tractor", high=hi)
    bpy.data.objects.remove(hi)
    bake(tr, "matla_trailer")
    return [tr, tractor]


# ---------------------------------------------------------------------------------------------------------------
# The buildings: OpenStreetMap outlines, tiling materials (glTF repeats them), walls 8 m below the ground for a slope.


def _ccw(outline):
    a = sum(outline[i][0] * outline[(i + 1) % len(outline)][1] - outline[(i + 1) % len(outline)][0] * outline[i][1]
            for i in range(len(outline)))
    return outline if a > 0 else outline[::-1]


def _area(o):
    return abs(sum(o[i][0] * o[(i + 1) % len(o)][1] - o[(i + 1) % len(o)][0] * o[i][1] for i in range(len(o)))) / 2


def _inset(outline, d):
    """An anticlockwise outline moved `d` m inwards (each corner along its bisector)."""
    n = len(outline)
    out = []
    for i in range(n):
        p0, p1, p2 = Vector(outline[i - 1]), Vector(outline[i]), Vector(outline[(i + 1) % n])
        e0, e1 = (p1 - p0).normalized(), (p2 - p1).normalized()
        n0, n1 = Vector((-e0.y, e0.x)), Vector((-e1.y, e1.x))
        b = (n0 + n1).normalized()
        out.append(tuple(p1 + b * d / max(0.3, b.dot(n0))))
    return out


def _fill(kit, outline, z, src):
    """A flat polygon (any outline, triangulated) at height z facing up."""
    bm = kit.bm
    vs = [bm.verts.new((x, y, z)) for x, y in outline]
    es = [bm.edges.new((vs[i], vs[(i + 1) % len(vs)])) for i in range(len(vs))]
    r = bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=es)
    for f in r["geom"]:
        if isinstance(f, bmesh.types.BMFace):
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            f.material_index = kit.mi(src)
            kit._planar(f, SRC[src][1] or 1.0)


def _wall(kit, a, b, z0, z1, src, u0=0.0, ulen=None, v0=0.0, vlen=None):
    """A wall quad from outline point a to b (outward on the right of a->b for an anticlockwise outline), z0..z1; its
    UVs u along it (metres / ulen from u0), v up (metres / vlen from v0), or planar."""
    (x0, y0), (x1, y1) = a, b
    pts = [(x0, y0, z0), (x1, y1, z0), (x1, y1, z1), (x0, y0, z1)]
    if ulen is None:
        return kit.face(pts, src)
    L = math.hypot(x1 - x0, y1 - y0)
    uvs = [(u0, (z0 - v0) / vlen), (u0 + L / ulen, (z0 - v0) / vlen), (u0 + L / ulen, (z1 - v0) / vlen),
           (u0, (z1 - v0) / vlen)]
    return kit.face(pts, src, uvs)


def fence(kit, outline, h=2.4, gate=None):
    """A chain-link fence on an outline (posts every 3 m drawn in its texture), down 3 m into the ground for a slope;
    `gate`: an edge index left open (the gate)."""
    n = len(outline)
    for i in range(n):
        if i == gate:
            continue
        a, b = outline[i], outline[(i + 1) % n]
        reps = max(1, round(math.hypot(b[0] - a[0], b[1] - a[1]) / 3.0))
        pts = [(a[0], a[1], -3.0), (b[0], b[1], -3.0), (b[0], b[1], h), (a[0], a[1], h)]
        kit.face(pts, "fence", [(0, -3.0 / h), (reps, -3.0 / h), (reps, 1), (0, 1)])


def building_sources():
    # the fence (3 m between posts, 2.4 m high): a post, rails, the chain-link diamonds, barbed wire on top
    W, H = 128, 104
    yy, xx = np.mgrid[0:H, 0:W]
    a = (((xx + yy) % 6 == 0) | ((xx - yy) % 6 == 0)).astype(np.float32) * 0.85
    a[:, :3] = 1
    a[H - 3:, :] = 1
    a[H - 10:H - 9, :] = 1
    a[:2, :] = 1
    col = np.full((H, W, 3), (0.5, 0.52, 0.5), np.float32)
    source("fence", col, np.full((H, W, 3), (0.5, 0.5, 1.0), np.float32), None, 0.5, 0.6, alpha=a)
    paint("roof_metal", (0.6, 0.61, 0.6), contrast=0.3, size=1.0, rough=0.5)


def hq_sources():
    # the façade: 8 m wide (two bays), 14.5 m from z -1: the concrete plinth to 1 m, three storeys of 3.5 m with a
    # window a bay each (2.2 x 1.6 m, its sill 0.9 m up), the parapet 11.5-13 m with its coping; cream plaster
    ppm = 40
    cv = Canvas(8.0, 14.5, ppm, (0.84, 0.78, 0.66), "Plaster003", 0.35, 2.0, 0.6)
    cv.c[: int(2.0 * ppm)] = tile(tint("Concrete034", (0.62, 0.62, 0.6), 0.5), cv.W, int(2.0 * ppm), 2.0 * ppm)
    cv.rect(0, 1.95, 8, 2.05, mul=0.7, dh=-1.0)
    for s in range(3):
        z = 2.0 + s * 3.5
        cv.rect(0, z - 0.06, 8, z, mul=0.88, dh=-0.5)  # the storey's band
        for b in range(2):
            x = 0.9 + b * 4.0
            zz = z + 0.9
            cv.rect(x - 0.08, zz - 0.12, x + 2.28, zz, rgb=(0.78, 0.76, 0.72), dh=1.0)  # the sill
            cv.rect(x, zz, x + 2.2, zz + 1.6, rgb=(0.16, 0.2, 0.24), dh=-2.0)
            m = (cv.x >= x) & (cv.x < x + 2.2) & (cv.y >= zz) & (cv.y < zz + 1.6)
            cv.c[m] += (np.clip((cv.y[m] - zz) / 1.6, 0, 1) * 0.12)[:, None]  # the sky's reflection
            cv.rect(x + 1.07, zz, x + 1.13, zz + 1.6, rgb=(0.7, 0.7, 0.68), dh=-1.0)  # the mullion
            cv.rect(x, zz + 1.6, x + 2.2, zz + 1.75, mul=0.8, dh=-0.5)  # the lintel's shadow
    cv.rect(0, 13.85, 8, 14.0, mul=1.12, dh=1.0)  # the coping
    decal("facade", cv, 2.0, 0.8)
    paint("hq_roof", (0.8, 0.79, 0.76), "Concrete034", 0.45, 3.0, 0.5, 0.85)
    paint("hq_plaster", (0.84, 0.78, 0.66), "Plaster003", 0.35, 2.0, 0.6, 0.85)
    paint("atrium", (0.38, 0.42, 0.45), "Metal016", 0.2, 2.0, 0.3, 0.3)


# The Thar-Allah headquarters' building, north Tehran: OSM way 954882643 (military=office), x east and y north (m)
# about its middle.
HQ = [(34.7, -21.0), (25.4, 34.3), (14.9, 32.4), (14.1, 39.4), (-23.7, 33.5), (-23.7, 28.5), (-34.7, 26.4),
      (-30.6, -2.0), (-30.2, -4.8), (-28.6, -15.1), (-24.9, -36.1), (-13.7, -34.3), (-13.1, -37.1), (-2.6, -34.8),
      (-2.2, -39.4), (19.3, -36.0), (20.2, -30.8), (29.9, -29.3), (29.7, -27.0)]
HQ_H = 13.0
ATRIUM = ((-2.0, -3.0), 24.0)  # middle, side: the grey roof in the middle


def _flat_block(kit, out, h, facade, reach, plaster, roof):
    """A flat-roofed block on an anticlockwise outline: walls 8 m down for a slope and up to `h` in the decal `facade`
    (8 m wide, `reach` m high from z -1), a parapet round the roof 1.2 m below its top."""
    n = len(out)
    u = 0.0
    for i in range(n):
        a, b = out[i], out[(i + 1) % n]
        _wall(kit, a, b, -8.0, 0.0, facade, u, 8.0, -1.0, 1e6)  # below ground: the plinth's colour, stretched
        _wall(kit, a, b, 0.0, h, facade, u, 8.0, -1.0, reach)
        u += math.hypot(b[0] - a[0], b[1] - a[1]) / 8.0
    # the parapet's inner face and its top; the roof 1.2 m below the top
    inner = _inset(out, 0.35)
    for i in range(n):
        j = (i + 1) % n
        _wall(kit, inner[j], inner[i], h - 1.4, h, plaster)
        kit.face([(out[i][0], out[i][1], h), (out[j][0], out[j][1], h), (inner[j][0], inner[j][1], h),
                  (inner[i][0], inner[i][1], h)], plaster)
    _fill(kit, inner, h - 1.2, roof)


def thar_allah_hq():
    """The IRGC's Thar-Allah headquarters (the IDF struck it on 1 March 2026): cream plaster walls with three rows of
    windows on a concrete plinth, a flat roof behind a parapet with its plant, a glazed atrium roof, a fence round it
    (inferred)."""
    common_sources()
    building_sources()
    hq_sources()
    kit = Kit()
    _flat_block(kit, _ccw(HQ), HQ_H, "facade", 14.5, "hq_plaster", "hq_roof")
    # the atrium: a raised glazed roof on its upstand
    (cx, cy), s = ATRIUM
    kit.box((cx - s / 2, cy - s / 2, HQ_H - 1.3), (cx + s / 2, cy + s / 2, HQ_H + 0.9), "hq_plaster", 0.1,
            skip=("-z",))
    kit.box((cx - s / 2 + 0.6, cy - s / 2 + 0.6, HQ_H + 0.9), (cx + s / 2 - 0.6, cy + s / 2 - 0.6, HQ_H + 1.6),
            "atrium", 0.3, skip=("-z",))
    # the roof's plant: stair and lift towers, air-handling units with their fans, vents (inferred)
    for lo, hi in (((-20.0, 18.0), (-14.0, 24.0)), ((16.0, -24.0), (21.0, -19.0))):
        kit.box((lo[0], lo[1], HQ_H - 1.3), (hi[0], hi[1], HQ_H + 2.6), "hq_plaster", 0.05, skip=("-z",))
    for x, y in ((-22.0, -8.0), (-20.0, 2.0), (18.0, 8.0), (22.0, 18.0), (6.0, 24.0), (-8.0, -26.0)):
        kit.box((x - 1.6, y - 1.0, HQ_H - 1.3), (x + 1.6, y + 1.0, HQ_H + 0.4), "roof_metal", 0.05, skip=("-z",))
        kit.cyl((x + 0.6, y, HQ_H + 0.4), (x + 0.6, y, HQ_H + 0.5), 0.55, "dark", 10)
    for x, y in ((-12.0, 10.0), (10.0, -14.0), (12.0, 14.0), (-14.0, -18.0)):
        kit.cyl((x, y, HQ_H - 1.3), (x, y, HQ_H + 0.3), 0.25, "roof_metal", 8)
    # the fence 14 m out from a box round the building
    xs, ys = [p[0] for p in HQ], [p[1] for p in HQ]
    m = 14.0
    fence(kit, [(min(xs) - m, min(ys) - m), (max(xs) + m, min(ys) - m), (max(xs) + m, max(ys) + m),
                (min(xs) - m, max(ys) + m)], gate=0)
    return [kit.obj("thar_allah_hq")]


# Qods Aviation Industries' production halls, Tehransar (west Tehran): the core block of the OSM outlines inside the
# site's way 1416759582, x east and y north (m) about the block's middle; each (way, height m). Heights inferred: a
# hall over 1,500 m² 10 m at the eaves, the rest 7 m.
PLANT = [
    (1467105983, [(-46.7, 12.8), (-46.8, -28.9), (34.6, -29.0), (34.7, 12.7)]),
    (1467105982, [(-48.1, 45.8), (-48.1, 33.2), (-46.5, 33.2), (-46.7, 12.8), (34.7, 12.7), (34.6, 45.8)]),
    (1467105981, [(-76.6, 33.5), (-48.1, 33.2), (-46.5, 33.2), (-46.7, 12.8), (-46.8, -28.9), (-47.1, -33.4),
                  (-77.2, -33.0)]),
    (1467105985, [(-47.9, -38.5), (34.9, -39.2), (34.6, -62.7), (-48.1, -62.0)]),
    (1467105986, [(-39.6, -71.5), (35.4, -71.8), (35.2, -97.2), (-39.8, -96.8)]),
    (1467106147, [(50.2, 16.9), (80.0, 20.2), (86.2, -33.9), (56.4, -37.2)]),
    (1467108856, [(33.4, 103.2), (83.9, 103.0), (83.8, 87.2), (63.4, 87.3), (63.4, 83.5), (81.8, 83.5), (81.6, 71.7),
                  (34.1, 71.8), (34.1, 83.0), (51.4, 83.0), (51.5, 89.2), (33.4, 89.2)]),
    (1467105984, [(-82.4, -37.0), (-82.6, -52.0), (-86.1, -51.8), (-86.2, -70.7), (-83.1, -70.8), (-53.0, -71.0),
                  (-47.9, -71.2), (-48.1, -62.0), (-47.9, -38.5), (-47.5, -37.5)]),
    (1467105987, [(-83.1, -70.8), (-83.4, -102.8), (-53.2, -103.2), (-53.0, -71.0)]),
    (1467106148, [(49.6, 46.0), (82.8, 45.8), (82.6, 24.1), (49.4, 24.4)]),
]
ROOF_PITCH = math.radians(8.0)  # a steel hall's low pitch (inferred)


def plant_sources():
    # the hall's wall, 1024 x 512 over 16 x 8 m, stretched to a hall's eaves: u 0-0.5 a plain bay (8 m of vertical
    # corrugated sheet over a 1 m concrete plinth, a strip of light panels under the eaves), u 0.5-1 a bay with a
    # roller door (5 x 5.5 m)
    ppm = 64
    cv = Canvas(16.0, 8.0, ppm, (0.8, 0.8, 0.77), "CorrugatedSteel005", 0.3, 2.0, 0.2)
    rib = np.sin(cv.x * 2 * math.pi / 0.25)
    cv.h += rib * 0.3
    cv.c[:ppm] = tile(tint("Concrete034", (0.6, 0.6, 0.58), 0.5), cv.W, ppm, 2.0 * ppm)
    cv.h[:ppm] = 0
    cv.rect(0, 0.95, 16, 1.05, mul=0.6, dh=1.0)
    cv.rect(0, 6.6, 16, 7.4, rgb=(0.85, 0.87, 0.86))  # the light panels
    for x in np.arange(0.0, 16.0, 1.0):
        cv.rect(x, 6.6, x + 0.05, 7.4, mul=0.6, dh=-0.5)
    cv.rect(0, 7.85, 16, 8.0, mul=0.8, dh=1.0)  # the eaves' flashing
    for x in (0.0, 8.0):  # the columns' lines
        cv.rect(x, 1.0, x + 0.06, 7.85, mul=0.75, dh=-0.5)
    x0 = 8.0 + 1.5
    cv.rect(x0 - 0.15, 0.0, x0 + 5.15, 5.65, rgb=(0.5, 0.5, 0.48), dh=1.0)  # the door's frame
    cv.rect(x0, 0.0, x0 + 5.0, 5.5, rgb=(0.66, 0.67, 0.66))
    cv.h[cv._sl(x0, 0.0, x0 + 5.0, 5.5)] = 0
    y = 0.0
    while y < 5.5:  # the shutter's slats
        cv.rect(x0, y, x0 + 5.0, y + 0.04, mul=0.65, dh=-0.5)
        y += 0.1
    cv.rect(x0, 5.5, x0 + 5.0, 5.9, rgb=(0.5, 0.5, 0.48), dh=1.0)  # the shutter's box
    decal("hall_wall", cv, 1.5, 0.6)
    # the roof, 6 x 6 m a repeat: off-white sheet with its ribs down the slope, a light panel strip every 6 m
    cv = Canvas(6.0, 6.0, 64, (0.86, 0.85, 0.81), "CorrugatedSteel005", 0.25, 2.0, 0.2)
    rib = np.sin(cv.x * 2 * math.pi / 0.25)
    cv.h += rib * 0.3
    cv.rect(2.5, 0, 3.5, 6, rgb=(0.72, 0.76, 0.76))
    cv.rect(2.5, 0, 2.55, 6, mul=0.7, dh=-0.5)
    cv.rect(3.45, 0, 3.5, 6, mul=0.7, dh=-0.5)
    cv.rect(0, 2.98, 6, 3.02, mul=0.8, dh=-0.5)  # the sheets' end laps
    source("hall_roof", cv.c, cv.normal(1.5), 6.0, 0.6)


def _gable(kit, outline, eave, wall="hall_wall", roof_src="hall_roof"):
    """A hall on an anticlockwise outline: walls to the eaves, then a two-sided roof pitched ROOF_PITCH over the
    outline, its ridge along the longer side of its bounding box through its middle; gable ends where the ridge
    crosses the walls; a ridge cap and turbine vents along it, an eaves' overhang of 0.3 m."""
    xs, ys = [p[0] for p in outline], [p[1] for p in outline]
    along_x = (max(xs) - min(xs)) >= (max(ys) - min(ys))
    mid = (max(ys) + min(ys)) / 2 if along_x else (max(xs) + min(xs)) / 2
    half = ((max(ys) - min(ys)) if along_x else (max(xs) - min(xs))) / 2
    k = math.tan(ROOF_PITCH)
    top = eave + k * half

    def across(p):
        return (p[1] if along_x else p[0]) - mid

    def zr(p):
        return eave + k * (half - abs(across(p)))

    # the outline with the ridge's crossings put in
    pts = []
    n = len(outline)
    for i in range(n):
        a, b = outline[i], outline[(i + 1) % n]
        pts.append(a)
        da, db = across(a), across(b)
        if da * db < 0:
            t = da / (da - db)
            pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    # walls: below ground, then to the roof in 8 m bays (a door bay now and then on the long walls, inferred)
    m = len(pts)
    for i in range(m):
        a, b = pts[i], pts[(i + 1) % m]
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        _wall(kit, a, b, -8.0, 0.0, wall, 0.0, 32.0, -5e4, 1e6)  # the plinth's colour, stretched
        bays = max(1, round(L / 8.0))
        for j in range(bays):
            pa = (a[0] + (b[0] - a[0]) * j / bays, a[1] + (b[1] - a[1]) * j / bays)
            pb = (a[0] + (b[0] - a[0]) * (j + 1) / bays, a[1] + (b[1] - a[1]) * (j + 1) / bays)
            u0 = 0.5 if (i + j) % 3 == 1 and L > 20 else 0.0
            za, zb = zr(pa), zr(pb)
            kit.face([(pa[0], pa[1], 0.0), (pb[0], pb[1], 0.0), (pb[0], pb[1], zb), (pa[0], pa[1], za)], wall,
                     [(u0, 0), (u0 + 0.5, 0), (u0 + 0.5, zb / eave), (u0, za / eave)])
    # the roof: the outline (grown 0.3 m for the eaves) triangulated, cut along the ridge, lifted to its two planes
    grown = _inset(pts, -0.3)
    bm = kit.bm
    vs = [bm.verts.new((x, y, 0)) for x, y in grown]
    es = [bm.edges.new((vs[i], vs[(i + 1) % len(vs)])) for i in range(len(vs))]
    r = bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=es)
    faces = [f for f in r["geom"] if isinstance(f, bmesh.types.BMFace)]
    plane_no = Vector((0, 1, 0)) if along_x else Vector((1, 0, 0))
    plane_co = Vector((0, mid, 0)) if along_x else Vector((mid, 0, 0))
    geom = list(set(faces) | {e for f in faces for e in f.edges} | {v for f in faces for v in f.verts})
    cut = bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-4, plane_co=plane_co, plane_no=plane_no)
    roof = {f for g in cut["geom"] + geom if isinstance(g, bmesh.types.BMVert) for f in g.link_faces}
    for v in {v for f in roof for v in f.verts}:
        v.co.z = eave + k * (half - abs(across(v.co)))
    for f in roof:
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        f.material_index = kit.mi(roof_src)
        for lp in f.loops:
            p = lp.vert.co
            lp[kit.uv].uv = ((p.x if along_x else p.y) / 6.0, abs(across(p)) / math.cos(ROOF_PITCH) / 6.0)
    # the underside, so the eaves read from below
    for f in list(roof):
        g = bm.faces.new([bm.verts.new(v.co - Vector((0, 0, 0.12))) for v in reversed(f.verts)])
        g.material_index = kit.mi("roof_metal")
        kit._planar(g, 1.0)
    # the ridge cap and its turbine vents
    lo, hi = (min(xs), max(xs)) if along_x else (min(ys), max(ys))
    if along_x:
        kit.box((lo, mid - 0.35, top - 0.05), (hi, mid + 0.35, top + 0.12), "roof_metal", 0.05, skip=("-z",))
    else:
        kit.box((mid - 0.35, lo, top - 0.05), (mid + 0.35, hi, top + 0.12), "roof_metal", 0.05, skip=("-z",))
    for t in np.arange(lo + 5.0, hi - 2.0, 9.0):
        p = (t, mid) if along_x else (mid, t)
        kit.cyl((p[0], p[1], top), (p[0], p[1], top + 0.8), 0.3, "steel", 8)
        kit.cyl((p[0], p[1], top + 0.8), (p[0], p[1], top + 1.0), 0.38, "steel", 8)


def qods_plant():
    """Qods Aviation Industries' drone plant (struck in 2026, KCL FASI paper 36): steel halls of corrugated sheet,
    off-white low-pitched roofs with ridge vents and light strips, roller doors, a fence round the block (inferred)."""
    common_sources()
    building_sources()
    plant_sources()
    kit = Kit()
    for _, o in PLANT:
        _gable(kit, _ccw(o), 10.0 if _area(o) > 1500 else 7.0)
    xs = [p[0] for _, o in PLANT for p in o]
    ys = [p[1] for _, o in PLANT for p in o]
    m = 12.0
    fence(kit, [(min(xs) - m, min(ys) - m), (max(xs) + m, min(ys) - m), (max(xs) + m, max(ys) + m),
                (min(xs) - m, max(ys) + m)], gate=0)
    return [kit.obj("qods_plant")]


# The air force's command centre: the three office blocks at the south-western corner of Doshan Tappeh, whose
# OpenStreetMap area (way 508831405) is named the air force headquarters: ways 1466837080 (the long block on the
# street), 1466837070 (the block behind it) and 1466837069 (beside it), x east and y north (m); each with its height
# (inferred: four, five and three storeys of 3.4 m).
AF_HQ = [
    (14.6, [(-19.3, -6.1), (-3.7, -4.7), (-3.3, -9.6), (37.0, -5.8), (38.7, -23.8), (23.8, -25.2), (24.8, -35.6),
            (-16.1, -39.5)]),
    (18.0, [(-7.8, 35.6), (29.7, 39.5), (32.4, 14.1), (8.6, 11.7), (8.1, 16.3), (-6.4, 14.8), (-7.2, 22.8),
            (-9.7, 22.5), (-10.4, 28.6), (-7.2, 29.0)]),
    (11.2, [(-43.8, 32.0), (-26.2, 33.6), (-24.0, 10.3), (-41.7, 8.7)]),
]
AF_AIM = (8.0, -21.0)  # the street block's middle: the target's own point


def af_command_hq():
    """The air force command centre: grey stone office blocks with bands of windows, flat roofs with their plant, a
    lattice mast with the antennas and dishes, a covered way between two of them, a wall and a fence round the yard
    (heights, windows, roofs, mast and wall inferred)."""
    common_sources()
    building_sources()
    # the façade, 8 x 19 m from z -1: a dark plinth, five storeys of 3.4 m, each a band of windows between grey
    # stone spandrels, a pier every 4 m
    ppm = 40
    cv = Canvas(8.0, 19.0, ppm, (0.70, 0.70, 0.68), "Concrete034", 0.35, 2.0, 0.6)
    cv.rect(0, 0, 8, 1.6, mul=0.55)
    for k in range(5):
        z = 1.7 + k * 3.4
        cv.rect(0, z + 1.0, 8, z + 2.7, rgb=(0.13, 0.17, 0.20), dh=-2.0)
        m = (cv.y >= z + 1.0) & (cv.y < z + 2.7)
        cv.c[m] += (np.clip((cv.y[m] - z - 1.0) / 1.7, 0, 1) * 0.13)[:, None]
        for x in np.arange(0.0, 8.0, 1.0):
            cv.rect(x + 0.02, z + 1.0, x + 0.08, z + 2.7, rgb=(0.66, 0.67, 0.67), dh=1.0)
        cv.rect(0, z + 2.7, 8, z + 2.82, mul=0.75, dh=-0.5)
        cv.rect(0, z + 0.9, 8, z + 1.0, mul=1.15, dh=1.0)
    for x in (0.0, 4.0):
        cv.rect(x, 1.6, x + 0.5, 19, rgb=(0.78, 0.77, 0.74), dh=2.0)
    decal("stone_bands", cv, 2.0, 0.75)
    paint("stone", (0.74, 0.74, 0.71), "Concrete034", 0.35, 2.0, 0.6, 0.85)
    paint("bitumen", (0.42, 0.42, 0.41), "Concrete034", 0.6, 3.0, 0.5, 0.9)
    paint("yard", (0.47, 0.46, 0.44), "Concrete034", 0.5, 4.0, 0.5, 0.95)
    kit = Kit()
    for h, o in AF_HQ:
        o = _ccw(o)
        _flat_block(kit, o, h, "stone_bands", 19.0, "stone", "bitumen")
        cx, cy = sum(p[0] for p in o) / len(o), sum(p[1] for p in o) / len(o)
        kit.box((cx - 3, cy - 2.5, h - 1.3), (cx + 3, cy + 2.5, h + 2.4), "stone", 0.05, skip=("-z",))
        for dx, dy in ((-9.0, -1.0), (8.0, 2.0), (6.0, -4.0)):
            kit.box((cx + dx - 1.6, cy + dy - 1.0, h - 1.3), (cx + dx + 1.6, cy + dy + 1.0, h + 0.4), "roof_metal",
                    0.05, skip=("-z",))
            kit.cyl((cx + dx, cy + dy, h + 0.4), (cx + dx, cy + dy, h + 0.5), 0.6, "dark", 10)
    # the covered way between the street block and the tall one, on the second floor
    kit.box((10.0, -10.0, 4.6), (14.0, 14.5, 7.8), "stone", 0.05,
            sides={"-x": "stone_bands", "+x": "stone_bands"})
    kit.box((10.4, 0.0, -3.0), (13.6, 0.8, 4.6), "stone")
    # the mast on the tall block's roof: three legs, bracing, whips and dishes
    bx, by, bz, mh = 22.0, 32.0, 16.8, 22.0
    legs = [(1.1, 0.0), (-0.55, 0.95), (-0.55, -0.95)]
    n = 8
    for i in range(3):
        (ax, ay), (cx, cy) = legs[i], legs[(i + 1) % 3]
        kit.rod((bx + ax, by + ay, bz), (bx + ax * 0.25, by + ay * 0.25, bz + mh), 0.12, "steel", 4)
        for k in range(n):
            f, g = 1 - 0.75 * k / n, 1 - 0.75 * (k + 1) / n
            kit.rod((bx + ax * f, by + ay * f, bz + mh * k / n), (bx + cx * g, by + cy * g, bz + mh * (k + 1) / n),
                    0.05, "red_lamp" if k % 4 == 3 else "steel", 3)
    kit.rod((bx, by, bz + mh), (bx, by, bz + mh + 5.0), 0.08, "steel", 4)
    for z, a in ((8.0, 0.4), (13.0, 2.4), (17.0, 4.3)):
        d = Vector((math.cos(a), math.sin(a), 0))
        p = Vector((bx, by, bz + z)) + d * 0.9
        kit.rings(p, d, [(0, 0), (0, 0.45), (0.35, 0.9), (0.36, 0.0)], 12, ["steel"] * 3)
    for x, y, h in ((-8.0, -25.0, 13.4), (30.0, -14.0, 13.4), (-34.0, 21.0, 10.0)):  # satellite dishes on the roofs
        kit.cyl((x, y, h), (x, y, h + 1.2), 0.12, "steel", 6)
        d = Vector((0.3, -0.7, 0.65)).normalized()
        kit.rings(Vector((x, y, h + 1.5)), d, [(0, 0), (0.12, 0.7), (0.45, 1.35), (0.47, 0.0)], 14,
                  ["roof_metal"] * 3)
    # the yard and the wall round it, 2.6 m, the gate on the street
    x0, x1, y0, y1 = -50.0, 45.0, -46.0, 46.0
    kit.box((x0, y0, -8.0), (x1, y1, 0.12), "yard", 0.0, skip=("-z",))
    for a, b in (((x0, y0), (-30.0, y0)), ((-22.0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)),
                 ((x0, y1), (x0, y0))):
        lo = (min(a[0], b[0]) - 0.15, min(a[1], b[1]) - 0.15, -8.0)
        hi = (max(a[0], b[0]) + 0.15, max(a[1], b[1]) + 0.15, 2.6)
        kit.box(lo, hi, "stone", 0.0, skip=("-z",))
    kit.box((-21.0, y0 + 0.5, 0.0), (-17.0, y0 + 4.0, 3.2), "stone", 0.05, skip=("-z",))  # the guardhouse
    return [kit.obj("af_command_hq")]


def _sheet(name, wall_rgb, roof_rgb, contrast=0.3):
    """A hall's wall (as plant_sources' "hall_wall": a plain bay and a door bay) and its roof in other colours."""
    cv = Canvas(16.0, 8.0, 64, wall_rgb, "CorrugatedSteel005", contrast, 2.0, 0.2)
    cv.h += np.sin(cv.x * 2 * math.pi / 0.25) * 0.3
    cv.c[:96] = tile(tint("Concrete034", (0.58, 0.57, 0.54), 0.5), cv.W, 96, 128)
    cv.h[:96] = 0
    for x in np.arange(1.0, 16.0, 2.0):  # a window high up in each two metres
        cv.rect(x - 0.6, 5.6, x + 0.6, 6.6, rgb=(0.20, 0.24, 0.27), dh=-1.0)
    x0 = 9.5
    cv.rect(x0 - 0.15, 0.0, x0 + 5.15, 5.2, rgb=(0.42, 0.42, 0.40), dh=1.0)
    cv.rect(x0, 0.0, x0 + 5.0, 5.0, rgb=(0.46, 0.50, 0.52))
    cv.seam(x0, 0.0, x0 + 2.5, 5.0, 0.05)
    cv.seam(x0 + 2.5, 0.0, x0 + 5.0, 5.0, 0.05)
    cv.rect(0, 7.85, 16, 8.0, mul=0.8, dh=1.0)
    decal(name + "_wall", cv, 1.5, 0.6)
    cv = Canvas(6.0, 6.0, 64, roof_rgb, "CorrugatedSteel005", contrast * 1.3, 2.0, 0.2)
    cv.h += np.sin(cv.x * 2 * math.pi / 0.25) * 0.3
    cv.rect(0, 2.98, 6, 3.02, mul=0.75, dh=-0.5)
    source(name + "_roof", cv.c, cv.normal(1.5), 6.0, 0.6)


def _berm(kit, pts, h=4.0, top=1.0, foot=6.0, src="berm"):
    """An earth berm along a line of points: `h` high, `top` across on its crest, `foot` out at the ground each side,
    its slopes carried 6 m below the ground."""
    k = (6.0 + h) / h
    prof = [(-(top / 2 + foot * k), -6.0), (-top / 2, h), (top / 2, h), (top / 2 + foot * k, -6.0)]
    rows = []
    n = len(pts)
    for i in range(n):
        p = Vector(pts[i])
        d0 = (p - Vector(pts[i - 1])).normalized() if i else (Vector(pts[1]) - p).normalized()
        d1 = (Vector(pts[i + 1]) - p).normalized() if i < n - 1 else d0
        d = (d0 + d1).normalized()
        w = 1.0 / max(0.5, d.dot(d1))
        rows.append([(p.x + d.y * o * w, p.y - d.x * o * w, z) for o, z in prof])
    for a, b in zip(rows, rows[1:]):
        for j in range(3):
            kit.face([a[j], a[j + 1], b[j + 1], b[j]], src)
    for row, last in ((rows[0], False), (rows[-1], True)):
        kit.face(row if last else row[::-1], src)
    bmesh.ops.recalc_face_normals(kit.bm, faces=[f for f in kit.bm.faces if f.material_index == kit.mi(src)])


# Khojir, the missile motors' complex east of Tehran: the halls about 35.6816, 51.6537 inside OpenStreetMap's military
# area 638813589, x east and y north (m), each (way, eaves' height, inferred). They stand on a valley's slopes along
# one road.
KHOJIR = [
    (638805646, 9.0, [(-63.4, -21.0), (-48.7, -79.6), (-23.3, -73.2), (-38.0, -14.6)]),
    (1111032070, 6.0, [(82.3, -65.2), (58.6, -84.4), (68.1, -96.1), (90.7, -75.6)]),
    (1111032071, 8.0, [(-1.4, -20.2), (-17.8, -27.9), (21.2, -79.9), (35.0, -69.6)]),
    (1111032073, 9.0, [(16.0, 22.2), (6.4, 9.3), (56.6, -28.1), (66.3, -15.2)]),
    (1111032074, 6.0, [(69.3, -21.7), (61.4, -32.8), (73.7, -41.6), (81.7, -30.6)]),
    (1111032075, 6.0, [(-26.0, 27.5), (-27.5, 12.6), (-11.3, 5.0), (-9.2, 25.8)]),
    (1111032076, 7.0, [(-44.7, 64.1), (-46.5, 47.2), (-9.8, 38.4), (-7.4, 59.9)]),
    (1111032077, 4.0, [(-73.8, 66.2), (-75.3, 58.9), (-62.0, 56.1), (-60.5, 63.4)]),
    (1111032078, 7.0, [(-61.4, 99.2), (-63.0, 82.2), (-7.4, 77.1), (-5.8, 94.2)]),
    (1111032080, 5.0, [(-2.5, 96.6), (-4.6, 78.0), (6.8, 76.7), (8.9, 95.4)]),
    (1469457494, 7.0, [(-93.5, -85.9), (-63.2, -79.4), (-58.9, -99.5), (-89.2, -106.0)]),
]
# The target's own point: the middle of hall 1111032073, the long one by the casting tower in the plant's middle.
KHOJIR_AIM = (36.3, -3.0)
# The sim's ground there (m, above the ground at KHOJIR_GRID): rows from 200 m north of that point to 60 m south,
# columns from 140 m west to 100 m east, 20 m apart (terrain_view.gd's height_at).
KHOJIR_GRID = (24.5, -70.0)
KHOJIR_GROUND = [
    [-6.7, -7.0, -7.1, -7.0, -6.8, -6.7, -6.6, -6.6, -6.6, -5.9, -4.8, -3.8, -2.8],
    [-6.5, -6.8, -7.1, -7.0, -6.9, -6.7, -6.7, -6.6, -6.6, -6.4, -5.3, -4.2, -3.2],
    [-6.2, -6.6, -6.9, -6.9, -6.8, -6.7, -6.8, -6.8, -6.7, -6.9, -6.9, -5.8, -4.9],
    [-5.6, -6.3, -6.6, -6.7, -6.7, -6.6, -6.7, -6.9, -6.9, -7.1, -7.5, -7.4, -6.5],
    [-5.0, -5.7, -6.3, -6.4, -6.5, -6.6, -6.7, -6.8, -7.0, -7.2, -7.6, -8.0, -7.8],
    [-4.4, -5.1, -5.8, -6.2, -6.3, -6.4, -6.8, -7.0, -7.1, -7.3, -7.6, -8.0, -7.7],
    [-4.1, -4.6, -5.3, -5.7, -6.1, -6.2, -6.6, -7.1, -7.3, -7.5, -7.7, -8.1, -7.8],
    [-3.7, -4.2, -4.7, -5.2, -5.6, -6.1, -6.5, -6.9, -7.3, -7.6, -7.9, -8.1, -7.8],
    [-1.9, -2.5, -3.0, -3.0, -3.4, -3.9, -4.2, -4.6, -5.1, -4.7, -4.7, -4.9, -4.3],
    [-0.2, -0.7, -1.2, -1.1, -1.1, -1.6, -1.9, -2.3, -2.7, -2.4, -1.6, -1.5, -0.9],
    [1.5, 1.1, 0.7, 0.7, 0.7, 0.7, 0.3, 0.0, -0.3, 0.0, 0.8, 1.6, 2.5],
    [5.0, 4.6, 4.3, 5.9, 5.9, 6.0, 5.5, 5.2, 4.8, 4.6, 5.3, 6.1, 6.7],
    [8.9, 8.7, 8.4, 10.7, 12.3, 12.3, 11.8, 11.3, 10.9, 10.8, 10.7, 11.4, 11.9],
    [12.7, 12.6, 12.5, 14.8, 17.0, 18.6, 18.2, 17.6, 17.1, 16.9, 16.8, 16.7, 17.2],
]


def _khojir_ground(x, y):
    """The ground at a point of the plant (between the grid's points)."""
    c = min(max((x - KHOJIR_GRID[0] + 140.0) / 20.0, 0.0), 11.999)
    r = min(max((200.0 - y + KHOJIR_GRID[1]) / 20.0, 0.0), 12.999)
    i, j = int(r), int(c)
    a, b = (KHOJIR_GROUND[k][j] * (j + 1 - c) + KHOJIR_GROUND[k][j + 1] * (c - j) for k in (i, i + 1))
    return a * (i + 1 - r) + b * (r - i)


def _every(pts, step=12.0):
    """A line of points with more between them, at most `step` m apart."""
    out = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        n = max(1, math.ceil(math.dist(a, b) / step))
        out += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    return out


def khojir_plant():
    """Khojir's missile plant: long halls of pale, streaked sheet at angles to each other on a slope, the two that
    handle propellant behind earth berms (Critical Threats: many of its buildings are "surrounded by large dirt
    berms"), a casting tower and its tanks, a fence (which halls the berms stand round, the tower, the tanks and the
    heights inferred)."""
    common_sources()
    building_sources()
    _sheet("khojir", (0.72, 0.70, 0.64), (0.80, 0.77, 0.69), 0.55)
    paint("concrete", (0.66, 0.65, 0.61), "Concrete034", 0.6, 3.0, 0.7, 0.9)
    paint("berm", (0.57, 0.47, 0.36), "Concrete034", 1.0, 7.0, 1.0, 1.0)
    kit = Kit()
    for _, h, o in KHOJIR:
        # built square to the axes, then turned to its own (_gable's ridge runs along x or y)
        i = max(range(len(o)), key=lambda k: math.dist(o[k], o[(k + 1) % len(o)]))
        (ax, ay), (bx, by) = o[i], o[(i + 1) % len(o)]
        turn = Matrix.Rotation(math.atan2(by - ay, bx - ax), 3, "Z")
        square = [tuple((Vector((x, y, 0)) @ turn)[:2]) for x, y in o]
        before = set(kit.bm.verts)
        _gable(kit, _ccw(square), h, "khojir_wall", "khojir_roof")
        # on its own terrace of the slope, cut into the hill at its high end, its foot under the ground at the low one
        ground = [_khojir_ground(*p) for p in o]
        lift = max(sum(ground) / len(ground), max(ground) - h / 2)
        for v in set(kit.bm.verts) - before:
            v.co = turn @ v.co
            v.co.z = min(v.co.z + lift, min(ground) - 1.0) if v.co.z < -7.0 else v.co.z + lift
    before = set(kit.bm.verts)
    _berm(kit, _every([(-106.0, -76.0), (-101.0, -115.0), (-50.0, -107.0)]))
    _berm(kit, _every([(50.5, -79.5), (79.0, -56.5), (97.0, -70.0)]))
    outline = [(-112.0, -122.0), (-10.0, -118.0), (74.0, -97.0), (108.0, -70.0), (108.0, 46.0), (24.0, 112.0),
               (-88.0, 112.0), (-112.0, 60.0)]
    fence(kit, _every(outline + outline[:1])[:-1], gate=33)  # the gate on the valley's side
    for v in set(kit.bm.verts) - before:
        v.co.z += _khojir_ground(v.co.x, v.co.y)
    # the casting tower and the tanks by the middle hall
    kit.box((74.0, 4.0, -8.0), (84.0, 14.0, 21.0), "concrete", 0.2, skip=("-z",))
    kit.box((75.5, 14.0, -8.0), (82.5, 24.0, 8.0), "khojir_wall", 0.1, skip=("-z",))
    kit.box((73.5, 3.5, 21.0), (84.5, 14.5, 21.6), "roof_metal", 0.1)
    for x, y in ((60.0, 24.0), (60.0, 33.0), (69.0, 33.0)):
        kit.cyl((x, y, -8.0), (x, y, 6.0), 3.2, "roof_metal", 18)
        kit.rings((x, y, 6.0), (0, 0, 1), [(0, 3.2), (0.8, 0)], 18, ["roof_metal"])
    for a, b in (((60.0, 24.0, 5.0), (74.0, 9.0, 5.0)), ((60.0, 33.0, 5.0), (60.0, 24.0, 5.0)),
                 ((74.0, 9.0, 5.0), (52.0, -8.0, 5.0))):
        kit.rod(a, b, 0.35, "steel", 6)
    aim = _khojir_ground(*KHOJIR_AIM)  # the model stands on the ground at its own point
    for v in kit.bm.verts:
        v.co.z -= aim
    return [kit.obj("khojir_plant")]


# Isfahan's missile plant: no outline is published. It is laid out as the military industries at Khomeynishahr beside
# the city look in satellite imagery (OpenStreetMap's area 864225915, no buildings mapped; looked at only): rows of
# equal halls square to each other in a flat walled ground, their roofs blue, red and grey (inferred). Each
# (x0, y0, x1, y1, eaves' height, colour).
ISFAHAN = [(x, y, x + 27.0, y + 62.0, 8.5, c) for (x, y), c in
           zip([(-84.0, -30.0), (-50.0, -30.0), (-13.5, -31.0), (23.0, -30.0), (57.0, -30.0)],
               ["blue", "blue", "red", "grey", "blue"])]
ISFAHAN += [(-84.0, -84.0, -26.0, -60.0, 7.0, "red"), (-16.0, -84.0, 42.0, -60.0, 7.0, "grey"),
            (-84.0, 50.0, -40.0, 72.0, 7.0, "grey"), (-30.0, 50.0, 14.0, 72.0, 7.0, "blue")]


def isfahan_plant():
    """Isfahan's missile plant: rows of like halls under blue, red and grey sheet roofs on a paved ground, an office
    block at the gate, a water tower, a transformer yard, a brick-coloured wall with its corner towers (inferred)."""
    common_sources()
    building_sources()
    hq_sources()
    _sheet("blue", (0.78, 0.74, 0.64), (0.27, 0.42, 0.56))
    _sheet("red", (0.78, 0.74, 0.64), (0.56, 0.27, 0.20))
    _sheet("grey", (0.70, 0.70, 0.67), (0.60, 0.61, 0.60))
    paint("yard", (0.52, 0.50, 0.46), "Concrete034", 0.5, 5.0, 0.5, 0.95)
    paint("wall", (0.70, 0.58, 0.44), "Plaster003", 0.5, 2.5, 0.8, 0.9)
    kit = Kit()
    for x0, y0, x1, y1, h, c in ISFAHAN:
        _gable(kit, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], h, c + "_wall", c + "_roof")
    for x in (-57.0, 14.0):  # covered ways between halls
        kit.box((x - 0.2, -4.0, -3.0), (x + 9.2 if x > 0 else x + 7.2, 2.0, 4.2), "grey_wall", 0.05, skip=("-z",))
    # the office block by the gate, its three storeys
    o = [(28.0, 50.0), (78.0, 50.0), (78.0, 64.0), (28.0, 64.0)]
    _flat_block(kit, o, HQ_H, "facade", 14.5, "hq_plaster", "hq_roof")
    kit.box((48.0, 54.0, HQ_H - 1.3), (55.0, 60.0, HQ_H + 2.4), "hq_plaster", 0.05, skip=("-z",))
    # the water tower: its tank on six legs
    x, y = 62.0, -72.0
    for k in range(6):
        a = k * math.pi / 3
        kit.rod((x + 4.0 * math.cos(a), y + 4.0 * math.sin(a), -4.0),
                (x + 2.8 * math.cos(a), y + 2.8 * math.sin(a), 19.0), 0.35, "steel", 5)
    kit.rings((x, y, 18.0), (0, 0, 1), [(0, 0), (1.5, 3.6), (6.0, 3.6), (7.6, 0)], 18, ["roof_metal"] * 3)
    kit.cyl((x, y, -4.0), (x, y, 18.5), 0.35, "steel", 6)
    for i in range(3):  # transformers behind the tower
        kit.box((76.0 + 0.0, -82.0 + i * 7.0, -3.0), (80.0, -78.0 + i * 7.0, 3.2), "roof_metal", 0.1, skip=("-z",))
        for d in (0.8, 2.0, 3.2):
            kit.cyl((78.0, -82.0 + i * 7.0 + d, 3.2), (78.0, -82.0 + i * 7.0 + d, 4.4), 0.15, "dark", 6)
    # the paved ground and the wall, 3 m, with its towers; the gate beside the offices (the
    # paving levels the ground there, which rises up to 1 m above the target's point)
    x0, x1, y0, y1 = -96.0, 96.0, -96.0, 84.0
    kit.box((x0, y0, -8.0), (x1, y1, 1.1), "yard", 0.0, skip=("-z",))
    for a, b in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (24.0, y1)), ((14.0, y1), (x0, y1)),
                 ((x0, y1), (x0, y0))):
        kit.box((min(a[0], b[0]) - 0.2, min(a[1], b[1]) - 0.2, -8.0),
                (max(a[0], b[0]) + 0.2, max(a[1], b[1]) + 0.2, 3.0), "wall", 0.0, skip=("-z",))
    for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1)):
        kit.box((x - 1.6, y - 1.6, -8.0), (x + 1.6, y + 1.6, 6.5), "wall", 0.05, skip=("-z",))
        kit.box((x - 2.0, y - 2.0, 6.5), (x + 2.0, y + 2.0, 6.8), "roof_metal", 0.05)
    return [kit.obj("isfahan_plant")]


# A hardened aircraft shelter as the 8th Tactical Air Base's at Isfahan (Vantor, 22 February and 9 March 2026, as
# published by The War Zone; looked at only): a row of barrel vaults of bare concrete, a flat headwall with the doors
# at one end, the other end rounded. Its footprint OpenStreetMap's (ways 1198397958-61, "Military Hangar": 19.5 x
# 34.6 m, 21.3 m apart); its height 7.5 m (inferred: a TAB-VEE's 8.5 m over 22 m).
HAS_SPAN, HAS_RISE, HAS_VAULT, HAS_DOME = 19.5, 7.5, 28.6, 5.0
HAS_DOOR = (16.0, 6.0)  # the doors' opening: width, height (inferred: a swept F-14, 11.65 m, fits it)


def has_sources():
    paint("has_concrete", (0.60, 0.59, 0.56), "Concrete034", 0.5, 3.0, 0.6, 0.85)
    paint("has_pad", (0.27, 0.27, 0.26), "Concrete034", 0.4, 4.0, 0.4, 0.9)
    # a door leaf: 10.2 x 7 m of steel plate, its panels' seams, two stiffening ribs, the bottom rail and wheels' boxes
    cv = Canvas(HAS_DOOR[0] / 2, HAS_DOOR[1], 48, (0.52, 0.54, 0.50), "Metal016", 0.3, 1.5, 0.5)
    for k in range(1, 6):
        x = k * HAS_DOOR[0] / 12
        cv.rect(x - 0.02, 0, x + 0.02, HAS_DOOR[1], mul=0.6, dh=-1.0)
    for z in (2.3, 4.7):
        cv.rect(0, z, HAS_DOOR[0] / 2, z + 0.18, mul=1.12, dh=1.5)
        cv.rect(0, z - 0.05, HAS_DOOR[0] / 2, z, mul=0.6, dh=-0.5)
    cv.rect(0, 0, HAS_DOOR[0] / 2, 0.45, mul=0.55, dh=0.5)
    cv.seam(0.02, 0.02, HAS_DOOR[0] / 2 - 0.02, HAS_DOOR[1] - 0.02, 0.05)
    decal("has_door", cv, 2.0, 0.6)


def _arch(i, n, s=1.0):
    """The vault's section point i of n (0 the right foot, n the left), scaled s about its middle."""
    a = math.pi * i / n
    return HAS_SPAN / 2 * math.cos(a) * s, HAS_RISE * math.sin(a) * s


def hardened_shelter():
    """A hardened aircraft shelter as Isfahan's (struck in March 2026): a concrete barrel vault with its rounded back,
    the flat headwall with two sliding steel doors under their guide beam, on a dark concrete pad."""
    common_sources()
    has_sources()
    kit = Kit()
    n = 20
    # the vault, front (+y, the doors) to back; its feet 1 m into the ground for a slope
    for i in range(n):
        (x0, z0), (x1, z1) = _arch(i, n), _arch(i + 1, n)
        kit.face([(x1, 0.0, z1), (x1, -HAS_VAULT, z1), (x0, -HAS_VAULT, z0), (x0, 0.0, z0)], "has_concrete")
    for x in (HAS_SPAN / 2, -HAS_SPAN / 2):
        pts = [(x, 0.0, 0.0), (x, -HAS_VAULT, 0.0), (x, -HAS_VAULT, -1.0), (x, 0.0, -1.0)]
        kit.face(pts[::-1] if x < 0 else pts, "has_concrete")
    # the back: a quarter of an ellipsoid
    m = 4
    for j in range(m):
        p0, p1 = math.pi / 2 * j / m, math.pi / 2 * (j + 1) / m
        y0, y1 = -HAS_VAULT - HAS_DOME * math.sin(p0), -HAS_VAULT - HAS_DOME * math.sin(p1)
        c0, c1 = math.cos(p0), math.cos(p1)
        for i in range(n):
            (ax, az), (bx, bz) = _arch(i, n), _arch(i + 1, n)
            q = [(bx * c0, y0, bz * c0), (bx * c1, y1, bz * c1), (ax * c1, y1, az * c1), (ax * c0, y0, az * c0)]
            if j == m - 1:
                q = q[:2] + q[3:]  # the apex
            kit.face(q, "has_concrete")
    # the headwall: a flat wall 1 m thick, as wide as the vault and a little higher
    kit.box((-HAS_SPAN / 2, 0.0, -1.0), (HAS_SPAN / 2, 1.0, HAS_RISE + 0.4), "has_concrete", 0.05)
    # the doors in front of it, each 10.2 m wide, under their guide beam; the rails across the front
    dw, dh = HAS_DOOR
    for k in (-1, 1):
        x0, x1 = sorted((k * 0.02, k * dw / 2))
        kit.box((x0, 1.0, 0.0), (x1, 1.5, dh), "has_concrete", sides={"+y": "has_door"})
    kit.box((-dw / 2 - 0.6, 1.0, dh), (dw / 2 + 0.6, 1.9, dh + 0.7), "has_concrete", 0.05, skip=("-y",))
    for x in (-dw / 2 - 0.4, dw / 2 + 0.4):
        kit.box((x - 0.4, 1.0, 0.0), (x + 0.4, 1.9, dh), "has_concrete", 0.05, skip=("-y",))
    for y in (1.15, 1.35):
        kit.box((-HAS_SPAN / 2, y - 0.05, 0.6), (HAS_SPAN / 2, y + 0.05, 0.65), "steel")
    # vents on the crown (the light spots on the imagery; inferred)
    for y in (-8.0, -20.0):
        kit.box((-0.6, y - 0.6, HAS_RISE - 0.1), (0.6, y + 0.6, HAS_RISE + 0.6), "has_concrete", 0.05, skip=("-z",))
    # the pad: dark concrete under it and 24 m in front (the imagery's strip), 0.6 m up (above a gentle slope: the terrain under it is not flattened) with a 2 m skirt
    lo, hi = (-10.65, -HAS_VAULT - HAS_DOME - 4.0), (10.65, 25.0)  # 21.3 m wide: the row's pads make one strip
    kit.box((lo[0], lo[1], -2.0), (hi[0], hi[1], 0.6), "has_pad", skip=("-z",))
    return [kit.obj("hardened_shelter")]


# ---------------------------------------------------------------------------------------------------------------

MODELS = {"emad_tel": emad_tel, "matla_ul_fajr": matla_ul_fajr, "thar_allah_hq": thar_allah_hq,
          "qods_plant": qods_plant, "hardened_shelter": hardened_shelter, "af_command_hq": af_command_hq,
          "khojir_plant": khojir_plant, "isfahan_plant": isfahan_plant}

# A model's own origin (Blender x, y) where its place is: the shelter's middle (OpenStreetMap's outline's centre), not
# its pad's, which reaches 24 m in front of the doors; the middle of a building, not of the ground between some
ORIGIN = {"hardened_shelter": (0.0, (1.0 - HAS_VAULT - HAS_DOME) / 2), "af_command_hq": AF_AIM,
          "khojir_plant": KHOJIR_AIM, "isfahan_plant": (0.0, 0.0)}

LICENCE = """Model Information:
* title:	%s
* source:	Modern IAF, tools/enemy_models/targets.py (modern-iaf/docs/campaign-plan.md section 16.10)
* author:	Modern IAF (our own model)%s
* textures:	ambientCG (https://ambientcg.com), CC0 1.0: %s

Model License:
* the repository's licence (LICENSE)%s
"""
TRAKKER_CREDIT = ("\n* carries:\t\"2007 Iveco Trakker 420 6x4\" "
                  "(https://sketchfab.com/3d-models/2007-iveco-trakker-420-6x4-711d1d0eae1e47d9b797d46634ee487e) "
                  "by tonielpro520 (https://sketchfab.com/tonielpro520), CC BY 4.0, repainted and baked onto our own "
                  "low-poly tractor")
TRAKKER_LIC = "; the tractor CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/)"
EXTRA = {
    "emad_tel": ("Emad launcher (Iveco Trakker tractor, erector semi-trailer, Emad missile)",
                 TRAKKER_CREDIT + "\n* carries:\t\"Emad\" by JamesMartinCNS (Sketchfab), CC BY 4.0, as in "
                                  "shared/extra/models/emad",
                 "Metal016, Rubber004", TRAKKER_LIC + "; the Emad model CC BY 4.0"),
    "matla_ul_fajr": ("Matla-ul-Fajr radar (Iveco Trakker tractor, antenna semi-trailer)", TRAKKER_CREDIT,
                      "Metal016, Rubber004", TRAKKER_LIC),
    "thar_allah_hq": ("Thar-Allah headquarters",
                      "\n* outline:\tOpenStreetMap way 954882643, (c) OpenStreetMap contributors",
                      "Plaster003, Concrete034, Metal016, Rubber004",
                      "; the outline's data ODbL 1.0 (https://www.openstreetmap.org/copyright)"),
    "qods_plant": ("Qods Aviation Industries plant",
                   "\n* outlines:\tOpenStreetMap ways in way 1416759582, (c) OpenStreetMap contributors",
                   "CorrugatedSteel005, Concrete034, Metal016, Rubber004",
                   "; the outlines' data ODbL 1.0 (https://www.openstreetmap.org/copyright)"),
    "af_command_hq": ("Air force command centre (Doshan Tappeh)",
                      "\n* outlines:\tOpenStreetMap ways 1466837069, 1466837070, 1466837080, (c) OpenStreetMap "
                      "contributors", "Concrete034, Metal016, Rubber004",
                      "; the outlines' data ODbL 1.0 (https://www.openstreetmap.org/copyright)"),
    "khojir_plant": ("Khojir missile plant",
                     "\n* outlines:\tOpenStreetMap ways about 35.6816, 51.6537, (c) OpenStreetMap contributors",
                     "CorrugatedSteel005, Concrete034, Metal016, Rubber004",
                     "; the outlines' data ODbL 1.0 (https://www.openstreetmap.org/copyright)"),
    "isfahan_plant": ("Isfahan missile plant", "",
                      "CorrugatedSteel005, Concrete034, Plaster003, Metal016, Rubber004", ""),
    "hardened_shelter": ("Hardened aircraft shelter (as Isfahan's)",
                         "\n* outline:\tOpenStreetMap ways 1198397958-61, (c) OpenStreetMap contributors",
                         "Concrete034, Metal016, Rubber004",
                         "; the outlines' data ODbL 1.0 (https://www.openstreetmap.org/copyright)"),
}


def _bare_jpeg(data):
    """A JPEG without its APP1-APP15 and comment segments: Blender writes an ICC profile and CICP tags into its colour
    JPEGs, which Godot's glTF import refuses ("Couldn't load image")."""
    out, i = bytearray(data[:2]), 2
    while i + 4 <= len(data) and data[i] == 0xFF:
        marker = data[i + 1]
        if marker == 0xDA:  # the scan: the rest as it is
            break
        n = 2 + int.from_bytes(data[i + 2:i + 4], "big")
        if not (0xE1 <= marker <= 0xEF or marker == 0xFE):
            out += data[i:i + n]
        i += n
    return bytes(out + data[i:])


def _bare_jpegs(path):
    doc, blob = read_glb(path)
    views = doc["bufferViews"]
    chunks = [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in views]
    for im in doc.get("images", []):
        if im.get("mimeType") == "image/jpeg":
            chunks[im["bufferView"]] = _bare_jpeg(chunks[im["bufferView"]])
    write_glb(path, doc, chunks)


def export(name, out_root):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    SRC.clear()
    _acg.clear()
    objs = MODELS[name]()
    # the middle of the footprint on the origin (a model in ORIGIN: its own point there); the moving parts (those with
    # a "pivot") left out, as the stand hanging past the tail; each of them with its origin on its pivot
    ws = [o.matrix_world @ v.co for o in objs if "pivot" not in o for v in o.data.vertices]
    mid = ORIGIN.get(name) or [(max(w[i] for w in ws) + min(w[i] for w in ws)) / 2 for i in range(2)]
    for o in objs:
        o.data.transform(Matrix.Translation((-mid[0], -mid[1], 0)))
        if "pivot" in o:
            p = Vector(o["pivot"]) - Vector((mid[0], mid[1], 0))
            o.data.transform(Matrix.Translation(-p))
            o.location = p
            del o["pivot"]
            print("PIVOT %s %s: %.3f %.3f %.3f" % (name, o.name, *p))
    for o in list(bpy.context.scene.objects):
        if o not in objs:
            bpy.data.objects.remove(o)
    out = os.path.join(out_root, name)
    os.makedirs(out, exist_ok=True)
    _select(objs, objs[0])
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_cameras=False, export_lights=False,
                              export_image_format="JPEG", export_jpeg_quality=88)
    _bare_jpegs(os.path.join(out, name + ".glb"))
    title, extra, textures, lic = EXTRA[name]
    with open(os.path.join(out, "license.txt"), "w") as f:
        f.write(LICENCE % (title, extra, textures, lic))
    ws = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    size = [max(w[i] for w in ws) - min(w[i] for w in ws) for i in range(3)]
    print("MODEL %s tris %d (%s) size x %.2f y %.2f z %.2f" % (
        name, sum(tris(o) for o in objs), ", ".join("%s %d" % (o.name, tris(o)) for o in objs), *size))


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    for n in args[1:] or MODELS:
        export(n, args[0])
