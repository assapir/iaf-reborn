# The ground equipment at the aircraft (modern-iaf/docs/base-furniture.md §5) as one textured model file, each piece
# built here after reference photographs (the doc names each photo, its source and its licence; none is in the file):
# the fuel truck (R-11 type), the power cart (AM32A-60 type), the wheeled extinguisher, the tow tractor (Clark CT-40),
# and the shelter's kit: tool cabinet, work bench, nitrogen cart, maintenance stand, hose cabinet.
#
# Each piece is a node <name> and a simpler <name>_far. All share one material: a colour atlas (paint, wear, decals
# and part of the ambient occlusion, baked in Cycles) and a smaller occlusion / roughness / metal atlas. Front along +Z
# (Godot), on the ground at the footprint's middle. Blender's frame here: x right, y forward, z up, metres.
#
#   blender -b --factory-startup --python-exit-code 3 -P tools/ground_kit/equipment.py -- <out.glb>
import math
import os
import subprocess
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "plane"))
from glb_ktx2 import read_glb, write_glb  # noqa: E402

ATLAS, ORM = 2048, 1024
SMOOTH = math.radians(48)

# sRGB paints read off the photographs, with their roughness and metal.
PAINT = {
    "olive": ((0.30, 0.32, 0.22), 0.75, 0.0),
    "olive_dark": ((0.16, 0.17, 0.12), 0.85, 0.0),
    "tan": ((0.72, 0.65, 0.50), 0.7, 0.0),
    "sand": ((0.72, 0.71, 0.60), 0.6, 0.0),
    "red": ((0.66, 0.08, 0.06), 0.6, 0.0),
    "yellow": ((0.85, 0.63, 0.07), 0.5, 0.0),
    "white": ((0.84, 0.84, 0.81), 0.5, 0.0),
    "black": ((0.075, 0.068, 0.058), 0.8, 0.0),
    "rubber": ((0.105, 0.095, 0.08), 0.95, 0.0),
    "steel": ((0.58, 0.58, 0.56), 0.42, 0.7),
    "alu": ((0.74, 0.74, 0.72), 0.45, 0.6),
    "grey": ((0.45, 0.47, 0.48), 0.5, 0.0),
    "glass": ((0.05, 0.065, 0.07), 0.08, 0.0),
    "lamp": ((0.80, 0.80, 0.76), 0.15, 0.0),
    "amber": ((0.88, 0.36, 0.04), 0.25, 0.0),
    "tail": ((0.55, 0.03, 0.03), 0.25, 0.0),
    "brass": ((0.55, 0.42, 0.20), 0.4, 0.7),
}
# The decal sheet's cells (decals.sh): x, y, w, h in px from the top left of 1024.
DECALS = {
    "un1863": (0, 0, 160, 160),
    "fuel_words": (170, 0, 420, 200),
    "gen_upper": (600, 0, 240, 200),
    "gen_lower": (850, 0, 170, 100),
    "plate": (850, 110, 80, 100),
    "stop": (938, 110, 86, 64),
    "louvre": (0, 210, 256, 256),
    "shutter": (260, 210, 256, 256),
    "grille": (524, 214, 248, 240),
    "chequer": (780, 210, 240, 240),
    "drawers": (0, 480, 256, 300),
    "n2_panel": (260, 480, 300, 230),
    "nitrogen": (570, 480, 262, 60),
    "hose": (570, 550, 150, 150),
    "label": (730, 550, 100, 130),
    "stripe": (0, 790, 250, 32),
    "tp": (260, 720, 130, 36),
    "wheel": (0, 830, 180, 180),
    "wood": (200, 830, 300, 90),
}


def lin(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


class Item:
    """One piece's mesh being built: faces with a paint, atlas UVs in metres, and a decal's UVs."""

    def __init__(self, near, density, wear):
        self.near, self.density, self.wear = near, density * (1.0 if near else 0.3), wear
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("atlas")
        self.dc = self.bm.loops.layers.uv.new("decal")
        self.col = self.bm.loops.layers.float_color.new("paint")
        self.orm = self.bm.loops.layers.float_color.new("orm")
        self.plain = self.bm.faces.layers.int.new("plain")  # 1 + the paint's index: a face with no place of its own
        self.wheels = {}
        self.at = Item.at  # each island has its own cell of a wide grid, so that packing sees it apart

    at = 0

    def _cell(self, u, v, fine):
        return 16.0 * (self.at % 100) + u * self.density * fine, 16.0 * (self.at // 100) + v * self.density * fine

    def _put(self, verts, faces, paint, uvs=None, decal=None, xf=None, fine=1.0, plain=False):
        """Adds `faces` (index lists over `verts`); `uvs` per face corner in metres, else projected by its islands.
        Small ones and `plain` ones take their paint from its plain patch of the atlas."""
        vs = [self.bm.verts.new(xf @ Vector(v) if xf else Vector(v)) for v in verts]
        rgb, rough, metal = PAINT[paint]
        out = []
        for i, f in enumerate(faces):
            face = self.bm.faces.new([vs[j] for j in f])
            face.smooth = True
            for k, loop in enumerate(face.loops):
                loop[self.col] = (*lin(rgb), self.wear if paint not in ("glass", "rubber", "lamp") else 0.0)
                loop[self.orm] = (0.0, rough, metal, 1.0)
                loop[self.dc].uv = decal[i][k] if decal else (0.999, 0.001)  # an empty texel
                if uvs:
                    u, v = uvs[i][k]
                    loop[self.uv].uv = self._cell(u, v, fine)
            out.append(face)
        if not decal and (plain or max(f.calc_area() for f in out) < (0.0012 if self.near else 0.03)):
            for f in out:
                f[self.plain] = 1 + list(PAINT).index(paint)
        if uvs:
            self.at += 1
        else:
            self._islands(out, fine)
        return out

    def _islands(self, faces, fine):
        """Projects each group of connected, nearly flat faces along its own mean normal."""
        left = set(faces)
        for f in faces:
            f.normal_update()
        for first in sorted(faces, key=lambda f: -f.calc_area()):  # a cut edge joins the large face beside it
            if first not in left:
                continue
            left.discard(first)
            group, todo = [first], [first]
            while todo:
                for e in todo.pop().edges:
                    for g in e.link_faces:
                        if g in left and g.normal.dot(first.normal) > 0.7:
                            left.discard(g)
                            group.append(g)
                            todo.append(g)
            n = sum((f.normal * f.calc_area() for f in group), Vector()).normalized()
            a = Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((0, 1, 0))
            u = a.cross(n).normalized()
            v = n.cross(u)
            for f in group:
                for loop in f.loops:
                    p = loop.vert.co
                    loop[self.uv].uv = self._cell(p.dot(u), p.dot(v), fine)
            self.at += 1

    def solid(self, verts, faces, paint, bevel=0.0, xf=None, fine=1.0):
        """A closed or open shape; bevel (m) cuts its sharp edges, near version only."""
        if bevel and self.near:
            bm = bmesh.new()
            vs = [bm.verts.new(v) for v in verts]
            for f in faces:
                bm.faces.new([vs[i] for i in f])
            bm.normal_update()
            sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.6]
            bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
            bm.verts.index_update()
            verts = [v.co.copy() for v in bm.verts]
            faces = [[v.index for v in f.verts] for f in bm.faces]
            bm.free()
        return self._put(verts, faces, paint, xf=xf, fine=fine)

    def box(self, lo, hi, paint, bevel=0.0, xf=None, fine=1.0, bottom=True):
        (a, b, c), (d, e, f) = lo, hi
        v = [(a, b, c), (d, b, c), (d, e, c), (a, e, c), (a, b, f), (d, b, f), (d, e, f), (a, e, f)]
        q = [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        if bottom:
            q.append((3, 2, 1, 0))
        self.solid(v, q, paint, bevel, xf, fine)

    def prism(self, outline, x0, x1, paint, bevel=0.0, axis="x"):
        """An outline of (y, z) (counter-clockwise seen from +x), or for axis z of (x, y), pulled from x0 to x1."""
        n = len(outline)
        put = (lambda p, x: (x, p[0], p[1])) if axis == "x" else (lambda p, x: (p[0], p[1], x))
        v = [put(p, x0) for p in outline] + [put(p, x1) for p in outline]
        f = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))]
        f += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        self.solid(v, f, paint, bevel)

    def loft(self, rings, paint, cap=(True, True), fine=1.0):
        """Rings of equally many points, each counter-clockwise seen from where the rings go."""
        n = len(rings[0])
        v = [p for r in rings for p in r]
        f = [
            (k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i)
            for k in range(len(rings) - 1)
            for i in range(n)
        ]
        if cap[0]:
            f.append(tuple(range(n - 1, -1, -1)))
        if cap[1]:
            f.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
        self.solid(v, f, paint, fine=fine)

    def lathe(self, profile, paint, at, axis="x", n=20, out=0):
        """A profile of (along, radius) or (along, radius, paint of the band that ends here) turned about an axis.
        out: 1 when the profile runs along the axis over its outside, -1 against it; else read off the profile."""
        n = n if self.near else 8
        turn = {"x": Matrix.Identity(3), "y": Matrix(((0, 0, 1), (1, 0, 0), (0, 1, 0))), "z": Matrix(((0, 1, 0), (0, 0, 1), (1, 0, 0)))}
        xf = Matrix.Translation(at) @ turn[axis].to_4x4()
        out = out or sum((b[0] - a[0]) * (a[1] + b[1]) for a, b in zip(profile, profile[1:]))
        for (a, b) in zip(profile, profile[1:]):
            use = b[2] if len(b) > 2 else paint
            v, f, uv = [], [], []
            run = math.hypot(b[0] - a[0], b[1] - a[1])
            flat = abs(b[1] - a[1]) > 0.6 * run and use != "rubber"
            for p in (a, b):
                for i in range(n):
                    t = 2 * math.pi * i / n
                    v.append((p[0], p[1] * math.cos(t), p[1] * math.sin(t)))
            for i in range(n):
                j = (i + 1) % n
                q = [i, j, n + j, n + i]
                if flat:
                    c = [(v[k][1], v[k][2]) for k in q]
                else:
                    w = 2 * math.pi * max(a[1], b[1]) / n
                    c = [(i * w, 0), ((i + 1) * w, 0), ((i + 1) * w, run), (i * w, run)]
                if a[1] < 1e-6:
                    q, c = q[1:], c[1:]
                    q[0] = 0
                if b[1] < 1e-6:
                    q, c = q[:3], c[:3]
                    q[2] = n
                f.append(q if out > 0 else q[::-1])
                uv.append(c if out > 0 else c[::-1])
            self._put(v, f, use, uvs=uv, xf=xf)

    def tube(self, pts, r, paint, n=8, closed=False, keep=False, bend=0.0):
        """A rail or hose through `pts`; `bend` rounds its corners (m). Thin ones are left out of the far version."""
        if not self.near:
            if not keep:
                return
            n, bend = 3, 0.0
        pts = [Vector(p) for p in pts]
        if bend:
            out = []
            last = len(pts) - 1
            for i, p in enumerate(pts):
                if not closed and i in (0, last):
                    out.append(p)
                    continue
                a, b = pts[i - 1], pts[(i + 1) % len(pts)]
                da, db = min(bend, (a - p).length / 2), min(bend, (b - p).length / 2)
                s, e = p + (a - p).normalized() * da, p + (b - p).normalized() * db
                out += [s.lerp(p, t).lerp(p.lerp(e, t), t) for t in (0.0, 0.33, 0.67, 1.0)]
            pts = out
        m = len(pts)
        v, f, uv, along = [], [], [], [0.0]
        side = None
        for i, p in enumerate(pts):
            a = pts[i - 1] if closed or i else p
            b = pts[(i + 1) % m] if closed or i < m - 1 else p
            d = (b - a).normalized()
            if side is None:
                side = d.orthogonal().normalized()
            side = (side - d * side.dot(d)).normalized()
            up = d.cross(side)
            for k in range(n):
                t = 2 * math.pi * k / n
                v.append(p + side * r * math.cos(t) + up * r * math.sin(t))
            along.append(along[-1] + (pts[(i + 1) % m] - p).length)
        w = 2 * math.pi * r / n
        for i in range(m if closed else m - 1):
            for k in range(n):
                j, o = (i + 1) % m, (k + 1) % n
                f.append((i * n + k, i * n + o, j * n + o, j * n + k))
                uv.append([(k * w, along[i]), ((k + 1) * w, along[i]), ((k + 1) * w, along[i + 1]), (k * w, along[i + 1])])
        self._put(v, f, paint, uvs=uv, fine=0.5, plain=r < 0.015)
        if not closed and n > 3:
            self._put([v[k] for k in range(n)], [tuple(range(n - 1, -1, -1))], paint, fine=0.5)
            self._put([v[(m - 1) * n + k] for k in range(n)], [tuple(range(n))], paint, fine=0.5)

    def panel(self, corners, paint, name=None, flip=False, fine=1.0, far=False):
        """A quad (bottom left, bottom right, top right, top left as seen) with a decal of the sheet over its paint."""
        if not (self.near or far):
            return
        uv = None
        if name:
            x, y, w, h = DECALS[name]
            a, b, c, d = x / 1024, 1 - (y + h) / 1024, (x + w) / 1024, 1 - y / 1024
            uv = [[(a, b), (c, b), (c, d), (a, d)]]
        thin = min((Vector(corners[0]) - Vector(corners[k])).length for k in (1, 3)) < 0.03
        self._put(corners, [(0, 1, 2, 3)], paint, decal=uv, fine=fine, plain=thin)

    def side(self, s, y0, y1, z0, z1, x, paint, name=None, fine=1.0, far=False, x1=None):
        """A panel on the right (s 1) or left (s -1) face at |x|, between y0 < y1; x1 the top edge's |x|."""
        t = x if x1 is None else x1
        a, b = (y0, y1) if s > 0 else (y1, y0)
        self.panel([(s * x, a, z0), (s * x, b, z0), (s * t, b, z1), (s * t, a, z1)], paint, name, fine=fine, far=far)

    def end(self, s, x0, x1, z0, z1, y, paint, name=None, fine=1.0, far=False, y1=None):
        """A panel on the front (s 1) or back (s -1) face at y, between x0 < x1; y1 the top edge's y."""
        t = y if y1 is None else y1
        a, b = (x1, x0) if s > 0 else (x0, x1)
        self.panel([(a, y, z0), (b, y, z0), (b, t, z1), (a, t, z1)], paint, name, fine=fine, far=far)

    def wheel(self, x, y, r, w, rim, s, bolts=True, dual=False):
        """A tyre and its rim, the face to the side s."""
        h = w / 2
        rr = r * 0.6
        key, after = (r, w, rim, bolts, dual), self.at
        self.at = self.wheels.setdefault(key, self.at)  # equal wheels share their part of the atlas
        prof = [(-h, 0.0), (-h, r * 0.9), (-h * 0.7, r), (h * 0.7, r), (h, r * 0.9), (h, rr)]
        face = [(h * 0.9, rr * 0.94, rim), (h * (0.1 if dual else 0.55), rr * 0.86, rim)]
        prof = [(p[0] * s, p[1]) for p in prof]
        face = [(p[0] * s, p[1], p[2]) for p in face]
        self.lathe(prof, "rubber", (x, y, r), out=s)
        self.lathe([prof[-1], *face], rim, (x, y, r), out=s)
        fx, fr = x + face[-1][0], face[-1][1]
        self._disc(fx, y, r, fr, s, rim, "wheel" if bolts else None)
        if self.near:
            self.lathe([(fx - x, r * 0.13), (fx - x + s * r * 0.12, r * 0.11), (fx - x + s * r * 0.14, 0.0)], rim, (x, y, r), n=8, out=s)
        self.at = max(self.at, after)

    def _disc(self, x, y, z, r, s, paint, name):
        n = 20 if self.near else 8
        v = [(x, y + s * r * math.cos(2 * math.pi * i / n), z + r * math.sin(2 * math.pi * i / n)) for i in range(n)]
        dc = None
        if name:
            a, b, w, h = DECALS[name]
            dc = [
                [
                    ((a + w * (0.5 + 0.5 * math.cos(2 * math.pi * i / n))) / 1024,
                     1 - (b + h * (0.5 - 0.5 * math.sin(2 * math.pi * i / n))) / 1024)
                    for i in range(n)
                ]
            ]
        self._put(v, [tuple(range(n))], paint, decal=dc)

    def mesh(self, name):
        Item.at = self.at
        self.bm.normal_update()
        me = bpy.data.meshes.new(name)
        # The faces' directions come from the builders; the closed ones are made consistent here.
        self.bm.to_mesh(me)
        self.bm.free()
        me.set_sharp_from_angle(angle=SMOOTH)
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def rring(hw, y0, y1, z, r, n=3):
    """A rounded rectangle at height z (counter-clockwise seen from above)."""
    out = []
    for cx, cy, a0 in ((hw - r, y1 - r, 0), (-hw + r, y1 - r, 90), (-hw + r, y0 + r, 180), (hw - r, y0 + r, 270)):
        for i in range(n):
            t = math.radians(a0 + 90 * i / (n - 1))
            out.append((cx + r * math.cos(t), cy + r * math.sin(t), z))
    return out


def oval(hw, z0, z1, y, n, p=2.6):
    """A tank's section at y, a superellipse, clockwise from the front so that rings may go to -y."""
    c, h, out = (z0 + z1) / 2, (z1 - z0) / 2, []
    for i in range(n):
        t = 2 * math.pi * (i + 0.5) / n
        a, b = math.cos(t), math.sin(t)
        x = math.copysign(abs(a) ** (2 / p), a) * hw
        out.append((x, y, c + math.copysign(abs(b) ** (2 / p), b) * h))
    return out


def arch(y, z, r, a0=0, a1=180, n=8):
    """Points over a wheel from the front (a0) to the back (a1)."""
    return [
        (y + r * math.cos(math.radians(a0 + (a1 - a0) * i / n)), z + r * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
        for i in range(n + 1)
    ]


def fuel_truck(k):
    """The R-11 refueller's type: a 6x4 with a pump cabinet behind the cab and a 23 m3 tank, olive."""
    near = k.near
    p = "olive"
    ay, rears, r = 3.45, (-2.45, -3.80), 0.52
    # Frame, axles, fuel tank and steps.
    for s in (-1, 1):
        k.box((s * 0.42 - 0.05, -4.6, 0.72), (s * 0.42 + 0.05, 4.3, 0.98), "black")
    for y in (ay, *rears):
        k.box((-0.95, y - 0.07, r - 0.07), (0.95, y + 0.07, r + 0.07), "black")
        k.box((-0.25, y - 0.2, r - 0.2), (0.25, y + 0.2, r + 0.2), "black", 0.06)
    for s in (-1, 1):
        k.wheel(s * 1.03, ay, r, 0.29, p, s)
        for y in rears:
            k.wheel(s * 1.05, y, r, 0.29, p, s, dual=True)
            k.wheel(s * 0.72, y, r, 0.29, p, s, bolts=False)
        k.lathe([(-0.55, 0.0), (-0.55, 0.27), (0.55, 0.27), (0.55, 0.0)], "black", (s * 0.86, 2.05, 0.68), axis="y", n=14)
        if near:
            for y in (1.75, 2.35):
                k.lathe([(-0.03, 0.28), (0.03, 0.28)], "steel", (s * 0.86, y, 0.68), axis="y", n=14)
        k.box((s * 1.02 - 0.14, 1.55, 0.36), (s * 1.02 + 0.14, 2.5, 0.40), "black")
        k.box((s * 1.02 - 0.14, 1.55, 0.94), (s * 1.02 + 0.10, 2.5, 0.97), "black")
    # Cab: rings upward, the front corners following the screen's slope.
    n = 3 if near else 2
    rake = lambda z: 2.98 - max(0.0, z - 1.72) * 0.62  # noqa: E731
    k.loft(
        [rring(hw, 1.52 + (0.02 if z > 2.4 else 0), rake(z) - d, z, c, n)
         for z, hw, d, c in ((0.95, 1.0, 0, 0.06), (1.72, 1.02, 0, 0.08), (2.38, 0.95, 0, 0.10), (2.50, 0.88, 0.07, 0.10),
                             (2.545, 0.74, 0.2, 0.10))],
        p,
    )
    # The glass on its black rubber: the screen in two flat halves, the doors' windows and the back's.
    def screen(x0, x1, z0, z1, off, paint):
        k.end(1, x0, x1, z0, z1, rake(z0) + off, paint, y1=rake(z1) + off, far=True)

    screen(-0.90, 0.90, 1.77, 2.36, 0.010, "black")
    screen(-0.86, 0.86, 1.80, 2.33, 0.016, "glass")
    for s in (-1, 1):
        edge = lambda z: 1.02 - (z - 1.72) * 0.106  # noqa: E731
        for d, paint, g in ((0.006, "black", 0.0), (0.012, "glass", 0.03)):
            k.panel(
                [(s * (edge(1.75 + g) + d), y, z) for y, z in
                 ([(1.80 + g, 1.75 + g), (2.82 - g, 1.75 + g), (2.52 - g, 2.33 - g), (1.80 + g, 2.33 - g)][:: 1])][:: s]
                if s > 0 else
                [(s * (edge(z) + d), y, z) for y, z in
                 [(2.82 - g, 1.75 + g), (1.80 + g, 1.75 + g), (1.80 + g, 2.33 - g), (2.52 - g, 2.33 - g)]],
                paint, far=True)
        k.side(s, 2.62, 2.635, 1.76, 2.2, 1.028, "black", x1=0.985)
        # Door: its gaps, handle, step.
        for y in (1.72, 2.84):
            k.side(s, y, y + 0.014, 1.0, 1.75, 1.018, "black", x1=1.026)
        k.side(s, 1.72, 2.85, 1.0, 1.014, 1.012, "black")
        if near:
            k.box((s * 1.03 - 0.02, 1.80, 1.52), (s * 1.03 + 0.02, 1.96, 1.57), "black", 0.01)
            # Mirrors: a square bracket, a tall glass and a small round-shouldered one.
            k.tube([(s * 1.0, 2.70, 2.36), (s * 1.36, 2.78, 2.36), (s * 1.36, 2.78, 1.62), (s * 1.02, 2.80, 1.62)], 0.014, "black", bend=0.06)
            k.box((s * 1.28 - 0.10, 2.70, 1.95), (s * 1.28 + 0.10, 2.78, 2.33), "black", 0.03)
            k.end(-1, s * 1.28 - 0.08, s * 1.28 + 0.08, 1.98, 2.30, 2.694, "lamp")
            k.box((s * 1.28 - 0.10, 2.70, 1.66), (s * 1.28 + 0.10, 2.78, 1.90), "black", 0.03)
            k.end(-1, s * 1.28 - 0.08, s * 1.28 + 0.08, 1.69, 1.87, 2.694, "lamp")
    # Bonnet, then the wings over the wheels.
    def nose(y, hw, zt, r_, zb=0.95):
        t = [math.radians(a) for a in ((0, 30, 60, 90) if near else (0, 90))]
        half = [(hw, zb)] + [(hw - r_ + r_ * math.cos(a), zt - r_ + r_ * math.sin(a)) for a in t]
        crown = [(x, z + (0.03 if x < hw * 0.8 else 0)) for x, z in half]
        ring = crown + [(-x, z) for x, z in reversed(crown)]
        return [(x, y, z) for x, z in ring]

    k.loft([nose(*a) for a in ((4.44, 0.62, 1.56, 0.10), (4.36, 0.66, 1.64, 0.14), (3.70, 0.76, 1.76, 0.16), (2.90, 0.90, 1.82, 0.16))], p)
    k.end(1, -0.58, 0.58, 1.0, 1.52, 4.446, "black", far=True)
    if near:
        for i in range(17):
            x = -0.56 + i * 0.07
            if abs(x) > 0.02:
                k.box((x - 0.012, 4.44, 1.0), (x + 0.012, 4.475, 1.52), p, bottom=False)
        k.box((-0.60, 4.43, 1.51), (0.60, 4.48, 1.55), p, 0.01)
        k.box((-0.05, 4.43, 0.99), (0.05, 4.485, 1.53), p, 0.02)
    for s in (-1, 1):
        # A wing's rings go from the front lamp back over the wheel; its inner side is inside the bonnet.
        top = [(4.42, 1.22, 1.02), (4.30, 1.36, 1.10), (4.00, 1.47, 1.18), (3.60, 1.52, 1.20), (3.20, 1.50, 1.20), (2.92, 1.40, 1.16), (2.80, 1.18, 1.08)]
        rings = []
        for y, z, hw in top:
            d = r + 0.12
            low = r + math.sqrt(max(0.0, d * d - (y - ay) ** 2)) if abs(y - ay) < d else 0.86
            low = max(low, 0.86)
            sec = [(0.55, low), (hw, low), (hw, z - 0.14), (hw - 0.05, z - 0.04), (hw - 0.16, z), (0.55, z + 0.03)]
            rings.append([(s * x, y, v) for x, v in (sec if s > 0 else sec[::-1])])
        k.loft(rings, p)
        k.end(1, *sorted((s * 0.70, s * 0.92)), 1.00, 1.17, 4.432, "lamp", y1=4.40, far=True)
        k.end(1, *sorted((s * 0.93, s * 1.00)), 1.00, 1.17, 4.428, "amber", y1=4.40)
    # Bumper with its openings, the towing eyes, the exhaust box below.
    k.box((-1.20, 4.52, 0.56), (1.20, 4.74, 0.86), p, 0.015)
    for x0, x1 in ((-0.86, -0.62), (-0.50, 0.50), (0.62, 0.86)):
        k.end(1, x0, x1, 0.64, 0.78, 4.744, "black", far=True)
    for s in (-1, 1):
        k.end(1, s * 1.14 - 0.05, s * 1.14 + 0.05, 0.58, 0.84, 4.745, "white")
        k.box((s * 0.42 - 0.04, 4.2, 0.62), (s * 0.42 + 0.04, 4.55, 0.86), "black")
    k.box((-0.55, 4.02, 0.30), (0.45, 4.5, 0.55), "black", 0.03)
    # Pump cabinet: louvres above a roller shutter.
    k.box((-1.21, 0.34, 0.62), (1.21, 1.46, 2.60), p, 0.02)
    for s in (-1, 1):
        k.side(s, 0.42, 1.36, 2.18, 2.54, 1.216, p, "louvre", far=True)
        k.side(s, 0.42, 1.36, 0.74, 2.12, 1.216, p, "shutter", far=True)
        k.side(s, 0.36, 1.44, 0.64, 0.70, 1.218, "white", "stripe")
        if near:
            for y in (0.40, 1.38):
                k.box((s * 1.215 - 0.02, y - 0.02, 0.74), (s * 1.215 + 0.02, y + 0.02, 2.14), p)
            k.tube([(s * 1.25, 0.6, 0.80), (s * 1.25, 1.18, 0.80)], 0.012, "steel", n=5)
    # Tank with its coaming, hatches, hand loops.
    ny = 24 if near else 10
    k.loft([oval(*a, ny) for a in ((1.00, 1.30, 2.36, 0.34), (1.17, 1.14, 2.50, 0.26), (1.21, 1.10, 2.54, 0.16), (1.21, 1.10, 2.54, -4.32),
                                   (1.17, 1.14, 2.50, -4.42), (1.00, 1.30, 2.34, -4.50))], p)
    for y in (-0.75, -1.65, -2.55, -3.45):
        k.loft([oval(1.217, 1.093, 2.547, v, ny) for v in (y + 0.012, y - 0.012)], "olive_dark", cap=(False, False)) if near else None
    for s in (-1, 1):
        k.box((s * 0.62 - 0.03, -4.2, 2.48), (s * 0.62 + 0.03, 0.2, 2.66), p)
        k.side(s, -0.42, 0.06, 1.66, 2.14, 1.222, p, "un1863", fine=1.6, far=True)
        k.side(s, -2.45, -0.95, 1.52, 2.23, 1.222, p, "fuel_words", fine=1.3)
        for y in (-1.6, -3.4):
            k.tube([(s * 0.5, y - 0.17, 2.5), (s * 0.5, y - 0.17, 2.84), (s * 0.5, y + 0.17, 2.84), (s * 0.5, y + 0.17, 2.5)], 0.018, "alu", bend=0.12)
        # Valve box, extinguisher, the tandem's guards.
        k.box((s * 1.0 - 0.18, -1.72, 0.55), (s * 1.0 + 0.18, -1.02, 0.95), p, 0.015)
        k.side(s, -1.68, -1.06, 0.6, 0.9, 1.184, p, "plate" if s > 0 else None)
        guard = arch(rears[0], r, 0.60, -8, 122) + arch(rears[1], r, 0.60, 58, 188)
        inner = arch(rears[0], r, 0.575, -8, 122) + arch(rears[1], r, 0.575, 58, 188)
        k.prism(guard + inner[::-1], *sorted((s * 0.56, s * 1.22)), p)
        k.lathe([(0.0, 0.0), (0.0, 0.085), (0.46, 0.085), (0.54, 0.035), (0.6, 0.03), (0.6, 0.0)], "red", (s * 1.08, -0.78, 0.52), axis="z", n=12)
        k.end(-1, s * 0.98 - 0.09, s * 0.98 + 0.09, 0.78, 0.90, -4.70, "tail", far=True)
    k.lathe([(0.0, 0.0), (0.0, 0.26), (0.10, 0.26), (0.12, 0.0)], p, (0, -2.2, 2.53), axis="z", n=16)
    k.box((-0.35, -3.6, 2.5), (0.35, -3.0, 2.6), p, 0.02)
    # The back: bumper, the rear valves, a hose, the ladder.
    k.box((-1.2, -4.68, 0.72), (1.2, -4.56, 0.94), "olive_dark", 0.01)
    k.end(-1, -0.95, 0.95, 0.735, 0.77, -4.684, "white", "stripe")
    k.panel([(-0.26, -4.515, 1.72), (0.26, -4.515, 1.72), (0.26, -4.515, 2.24), (-0.26, -4.515, 2.24)], p, "un1863", fine=1.5, far=True)
    if near:
        for x in (0.55, 0.93):
            k.tube([(x, -4.60, 0.9), (x, -4.60, 2.62), (x, -4.2, 2.74)], 0.018, "alu", bend=0.12)
        for i in range(6):
            k.tube([(0.55, -4.60, 1.15 + i * 0.27), (0.93, -4.60, 1.15 + i * 0.27)], 0.013, "alu", n=5)
        # Clearance lights, the beacon on its stalk, the aerial.
        for x in (-0.72, -0.28, 0.0, 0.28, 0.72):
            k.box((x - 0.06, 2.34, 2.51), (x + 0.06, 2.43, 2.555), "amber", 0.015)
        k.tube([(0.0, 1.8, 2.54), (0.0, 1.8, 2.70)], 0.015, "black", n=5)
        k.lathe([(0.0, 0.10, "black"), (0.03, 0.10, "black"), (0.03, 0.075, "black"), (0.16, 0.065), (0.17, 0.0)], "amber", (0.0, 1.8, 2.68), axis="z", n=12)
        k.tube([(-0.7, 1.7, 2.5), (-0.7, 1.6, 3.2)], 0.006, "black", n=3)


def gpu(k):
    """The AM32A-60 generator's type on its four-wheel trailer; the front has the tow bar."""
    near, p = k.near, "tan"
    r, ends = 0.33, (0.88, -0.88)
    # The trailer's skirt, a flared side with its two wheel openings.
    for s in (-1, 1):
        low = [(1.46, 0.40)] + [(1.46, 0.86), (-1.46, 0.86), (-1.46, 0.40)]
        for y in ends[::-1]:
            low += [(y - 0.44, 0.40), (y - 0.27, 0.66), (y + 0.27, 0.66), (y + 0.44, 0.40)]
        k.prism(low, *sorted((s * 0.80, s * 0.865)), p, 0.008)
        for y in ends:
            k.wheel(s * 0.71, y, r, 0.22, p, s)
            k.side(s, y - 0.15, y + 0.15, 0.75, 0.82, 0.869, p, "tp")
        for y in (0.33, -0.33):
            k.side(s, y - 0.004, y + 0.004, 0.41, 0.85, 0.868, "black")
        for y in (1.38, -1.38):
            k.side(s, y - 0.06, y + 0.06, 0.41, 0.57, 0.868, "black")
        # The cable tray.
        k.box((s * 0.80 - 0.012, -1.40, 0.86), (s * 0.80 + 0.012, 1.40, 1.02), p)
        if near:
            for i, (h, d) in enumerate(((0.93, 0.0), (1.00, 0.04), (0.95, 0.09))):
                pts = [(s * (0.68 + 0.05 * math.sin(t * 1.7 + i) + d * 0.3), 1.12 - t * 0.28, h + 0.05 * math.sin(t * 1.1 + i * 2)) for t in range(9)]
                k.tube(pts, 0.026, "rubber")
    for y0, y1 in ((1.42, 1.46), (-1.46, -1.42)):
        k.box((-0.80, y0, 0.40), (0.80, y1, 1.02), p)
    k.box((-0.80, -1.44, 0.80), (0.80, 1.44, 0.87), "olive_dark")
    for y in ends:
        k.box((-0.7, y - 0.05, r - 0.05), (0.7, y + 0.05, r + 0.05), "black")
        k.box((-0.45, y - 0.12, r), (0.45, y + 0.12, 0.82), "black")
    # The housing with its doors, latches, panels.
    k.box((-0.56, -1.22, 0.87), (0.56, 1.16, 2.00), p, 0.025, bottom=False)
    for s in (-1, 1):
        for y in (0.96, 0.50, 0.02, -0.55):
            k.side(s, y - 0.005, y + 0.005, 1.14, 1.96, 0.564, "black")
        k.side(s, -1.20, 0.96, 1.135, 1.145, 0.564, "black")
        k.side(s, -1.20, 1.14, 1.955, 1.963, 0.564, "black")
        for y in (0.40, -0.46):
            k.side(s, y - 0.07, y + 0.07, 1.54, 1.66, 0.567, "steel")
            k.side(s, y - 0.035, y + 0.035, 1.56, 1.64, 0.570, "black")
            k.side(s, y - 0.015, y + 0.03, 1.565, 1.635, 0.573, "steel")
        for y, w in ((1.06, 0.09), (0.02, 0.08), (-1.15, 0.05)):
            k.side(s, y - w, y + w, 1.88, 1.95, 0.566, "black")
        k.side(s, -0.32, -0.08, 1.42, 1.76, 0.567, p, "plate", fine=1.5)
        k.side(s, 0.12, 0.36, 1.74, 1.90, 0.567, p, "stop", fine=1.8)
    k.side(1, -1.12, -0.62, 1.55, 1.93, 0.572, p, "gen_upper", fine=2.2, far=True)
    k.side(-1, -1.12, -0.62, 1.55, 1.93, 0.566, p, "louvre", far=True)
    k.side(-1, -1.12, -0.62, 1.18, 1.48, 0.566, p, "louvre")
    if near:
        for a, b in (((-1.14, 1.53), (-0.60, 1.95)), ((-1.14, 1.16), (-0.60, 1.49))):
            for lo, hi in (((a[0], a[1]), (b[0], a[1] + 0.02)), ((a[0], b[1] - 0.02), (b[0], b[1])), ((a[0], a[1]), (a[0] + 0.02, b[1])), ((b[0] - 0.02, a[1]), (b[0], b[1]))):
                k.box((0.56, lo[0], lo[1]), (0.592, hi[0], hi[1]), p)
        k.panel([(0.60, -1.12, 1.18), (0.60, -0.62, 1.18), (0.567, -0.62, 1.47), (0.567, -1.12, 1.47)], p, "gen_lower", fine=2.2)
        # Lifting eye.
        k.lathe([(0.0, 0.05), (0.05, 0.035), (0.05, 0.0)], p, (0, -0.02, 2.0), axis="z", n=10)
        k.tube([(0, -0.02 + 0.06 * math.cos(t), 2.12 + 0.06 * math.sin(t)) for t in [2 * math.pi * i / 12 for i in range(12)]], 0.02, p, closed=True)
        # Exhaust stub.
        k.lathe([(0.0, 0.10), (0.05, 0.10), (0.05, 0.085, "black"), (0.01, 0.0, "black")], "steel", (0.22, 0.75, 1.995), axis="z", n=14)
    k.end(1, -0.45, 0.45, 1.15, 1.90, 1.166, p, "louvre", far=True)
    k.end(-1, -0.45, 0.45, 1.05, 1.42, -1.226, p, "louvre", far=True)
    k.end(-1, -0.52, 0.52, 1.50, 1.92, -1.225, p)
    # Reflectors, tow bar, handles.
    k.end(-1, -0.70, 0.70, 0.44, 0.50, -1.464, "white", "stripe")
    k.tube([(-0.30, 1.42, 0.42), (0.0, 2.10, 0.40)], 0.03, p, keep=True)
    k.tube([(0.30, 1.42, 0.42), (0.0, 2.10, 0.40)], 0.03, p, keep=True)
    k.tube([(0.055 * math.cos(t), 2.15 + 0.055 * math.sin(t), 0.40) for t in [2 * math.pi * i / 10 for i in range(10)]], 0.018, "steel", closed=True)
    if near:
        for x in (-0.55, 0.55):
            k.tube([(x - 0.06, -1.46, 0.72), (x - 0.06, -1.52, 0.72), (x + 0.06, -1.52, 0.72), (x + 0.06, -1.46, 0.72)], 0.012, "steel", bend=0.03)


def _shell(k, cx, cy, z0, z1, r, paint, n=18):
    """A pressure bottle standing up: domed at both ends."""
    d = r * 0.55
    prof = [(0.0, 0.0), (0.0, r * 0.35), (d * 0.45, r * 0.8), (d, r), (z1 - z0 - d, r), (z1 - z0 - d * 0.45, r * 0.8), (z1 - z0, r * 0.3), (z1 - z0, 0.0)]
    k.lathe(prof, paint, (cx, cy, z0), axis="z", n=n)


def extinguisher(k):
    """A flight line's wheeled extinguisher: the bottle in a tube frame on two wheels, the hose on its hooks."""
    near, p = k.near, "red"
    _shell(k, 0, 0, 0.10, 1.10, 0.215, p, 20)
    for z in (0.32, 0.86):
        k.lathe([(0.0, 0.2165), (0.055, 0.2165)], "alu", (0, 0, z), axis="z", n=20) if near else None
    for s in (-1, 1):
        x = s * 0.27
        for y in (0.06, -0.27):
            k.tube([(x, y, 0.05), (x, y, 1.16)], 0.019, p, keep=True)
        k.wheel(s * 0.36, -0.29, 0.205, 0.09, p, s, bolts=False)
    # The base's loop, the top's loop: the pushing handle to the front, the lifting ring at the back.
    k.tube([(-0.27, -0.30, 0.05), (-0.27, 0.42, 0.05), (0.27, 0.42, 0.05), (0.27, -0.30, 0.05)], 0.019, p, closed=True, bend=0.08)
    k.tube([(-0.27, -0.35, 1.14), (-0.27, 0.50, 1.22), (0.27, 0.50, 1.22), (0.27, -0.35, 1.14), (0.10, -0.40, 1.36), (-0.10, -0.40, 1.36)], 0.019, p, closed=True, bend=0.10, keep=True)
    if not near:
        k.box((-0.13, 0.28, 0.18), (0.13, 0.40, 1.02), "rubber")
        return
    k.tube([(-0.34, -0.29, 0.205), (0.34, -0.29, 0.205)], 0.016, "steel", n=5)
    k.tube([(0.045 * math.cos(t), -0.42, 1.40 + 0.045 * math.sin(t)) for t in [2 * math.pi * i / 10 for i in range(10)]], 0.016, p, closed=True)
    for z in (0.22, 0.97):
        for s in (-1, 1):
            k.box((s * 0.23 - 0.05, -0.03, z), (s * 0.23 + 0.05, 0.03, z + 0.03), p)
    # Valve, lever and gauge.
    k.box((-0.04, -0.04, 1.08), (0.04, 0.05, 1.19), "steel", 0.01)
    k.tube([(0, 0.0, 1.19), (0, -0.10, 1.25), (0, -0.16, 1.24)], 0.012, "steel", n=5)
    k.lathe([(0.0, 0.03), (0.02, 0.03), (0.021, 0.0, "white")], "brass", (0, 0.05, 1.16), axis="y", n=10)
    # The hose: from the valve over the hook, four loops, the nozzle.
    k.tube([(0.0, 0.05, 1.12), (0, 0.13, 1.13), (0, 0.18, 1.12)], 0.028, "brass")
    k.tube([(0, 0.18, 1.12), (-0.02, 0.30, 1.10), (-0.11, 0.36, 0.95), (-0.12, 0.36, 0.55)], 0.021, "rubber", bend=0.10)
    for i in range(4):
        x, z0 = -0.105 + i * 0.07, 0.24 + 0.05 * math.sin(i * 2.1)
        k.tube([(x, 0.29, 0.98), (x + 0.01, 0.42, 0.98), (x + 0.015, 0.47, 0.60), (x, 0.42, z0), (x - 0.01, 0.29, z0), (x, 0.26, 0.60)], 0.021, "rubber", closed=True, bend=0.11)
    k.tube([(-0.17, 0.37, 0.99), (0.17, 0.37, 0.99)], 0.016, p, n=5)
    for s in (-1, 1):
        k.tube([(s * 0.17, 0.37, 0.99), (s * 0.17, 0.22, 0.99)], 0.016, p, n=5)
    k.tube([(0.17, 0.44, 0.52), (0.19, 0.44, 0.20)], 0.026, "steel")
    # The label on each side, between the frame's posts.
    for s in (-1, 1):
        q = [(s * 0.232 * math.cos(t), 0.232 * math.sin(t)) for t in (math.radians(-46), math.radians(-8))][::s]
        k.panel([(*q[0], 0.46), (*q[1], 0.46), (*q[1], 0.72), (*q[0], 0.72)], p, "label", fine=1.6)


def tug(k):
    """The Clark CT-40 tow tractor with the Israeli Air Force's cab and roof rack."""
    near, p = k.near, "sand"
    rf, rr, fy, by = 0.31, 0.36, 0.80, -0.86
    for s in (-1, 1):
        k.wheel(s * 0.60, fy, rf, 0.20, p, s)
        k.wheel(s * 0.60, by, rr, 0.22, p, s)
    k.box((-0.5, fy - 0.05, rf - 0.05), (0.5, fy + 0.05, rf + 0.05), "black")
    k.box((-0.5, by - 0.08, rr - 0.08), (0.5, by + 0.08, rr + 0.08), "black")
    k.box((-0.48, -1.42, 0.30), (0.48, 1.0, 0.66), "olive_dark")
    # The heavy nose: a plan with cut corners, its top sloping up to the bonnet.
    plan = [(0.50, 1.55), (-0.50, 1.55), (-0.74, 1.30), (-0.74, 1.10), (0.74, 1.10), (0.74, 1.30)]
    tops = [1.14, 1.14, 1.02, 1.02, 1.02, 1.02]
    v = [(x, y, 0.20) for x, y in plan] + [(x, y, z) for (x, y), z in zip(plan, tops)]
    f = [(5, 4, 3, 2, 1, 0), (6, 7, 8, 11), (8, 9, 10, 11)] + [(i, (i + 1) % 6, 6 + (i + 1) % 6, 6 + i) for i in range(6)]
    k.solid(v, f, p, 0.012)
    k.end(1, -0.42, 0.42, 0.40, 1.04, 1.556, p, "grille", far=True)
    for s in (-1, 1):
        a, b = Vector((s * 0.50, 1.55, 0)), Vector((s * 0.74, 1.30, 0))
        d, o = (b - a).normalized(), Vector((s * 0.25, 0.24, 0)).normalized() * 0.006
        c = a.lerp(b, 0.52) + o + Vector((0, 0, 0.80))
        for rad, paint, off in ((0.092, "black", 0.0), (0.066, "lamp", 0.006)):
            ring = [c + o * off / 0.006 + d * rad * math.cos(t) + Vector((0, 0, rad * math.sin(t))) for t in [2 * math.pi * i / 14 for i in range(14)]]
            if near:
                k._put(ring, [tuple(range(14)) if s < 0 else tuple(range(13, -1, -1))], paint)
    # The front wings: a flat top and a cut arch behind the nose.
    for s in (-1, 1):
        out = [(1.12, 0.62), (1.12, 1.00), (0.36, 0.78), (-0.42, 0.78), (-0.42, 0.42), (0.40, 0.42), (0.40, 0.55)] + [(fy + 0.40 * math.cos(math.radians(a)), rf + 0.40 * math.sin(math.radians(a))) for a in (150, 125, 100, 75, 55)]
        k.prism(out[:7] + out[7:], *sorted((s * 0.50, s * 0.74)), p, 0.012)
        k.side(s, -0.30, 0.10, 0.52, 0.66, 0.744, "black")
        # The rear wing.
        a = [(by + 0.46 * math.cos(math.radians(t)), rr + 0.44 * math.sin(math.radians(t))) for t in range(170, 9, -20)]
        k.prism([(-1.42, 0.44), *a, (-0.38, 0.44), (-0.38, 0.92), (-0.50, 1.02), (-1.30, 1.02), (-1.42, 0.92)], *sorted((s * 0.46, s * 0.74)), p, 0.015)
    # Bonnet, widening to the cab.
    def hood(y, hw, z):
        c = 0.12
        h = [(hw, 0.66), (hw, z - c), (hw - 0.05, z - 0.04), (hw - c, z)]
        return [(x, y, q) for x, q in h + [(-x, q) for x, q in reversed(h)]]

    k.loft([hood(1.50, 0.44, 1.14), hood(1.40, 0.47, 1.18), hood(0.30, 0.56, 1.30)], p)
    for s in (-1, 1):
        k.panel([(s * 0.53, 0.98, 0.80), (s * 0.565, 0.42, 0.80), (s * 0.568, 0.42, 1.12), (s * 0.505, 0.98, 1.04)][:: 1 if s < 0 else -1], p, None)
        if near:
            k.lathe([(0.0, 0.045), (0.02, 0.04), (0.021, 0.0)] if s > 0 else [(0.0, 0.045), (-0.02, 0.04), (-0.021, 0.0)], "tail", (s * 0.525, 0.96, 0.92), n=10)
    # Cab.
    n = 3 if near else 2
    x0 = 0.62
    k.loft([rring(hw, -0.86, y, z, c, n) for z, hw, y, c in ((0.70, x0, 0.34, 0.03), (1.95, x0, 0.30, 0.03), (1.99, x0 + 0.04, 0.34, 0.03), (2.03, x0 + 0.03, 0.33, 0.03))], p)
    face = lambda z: 0.34 - (z - 0.70) * 0.032  # noqa: E731
    for d, g, paint in ((0.006, 0.0, "black"), (0.012, 0.028, "glass")):
        k.end(1, -0.53 + g, 0.53 - g, 1.36 + g, 1.86 - g, face(1.36) + d, paint, y1=face(1.86) + d, far=True)
        k.end(-1, -0.46 + g, 0.46 - g, 1.36 + g, 1.84 - g, -0.86 - d, paint, far=True)
        for s in (-1, 1):
            k.side(s, -0.42 + g, 0.20 - g, 1.36 + g, 1.84 - g, x0 + d, paint, far=True)
            k.side(s, -0.74 + g, -0.56 - g, 1.36 + g, 1.86 - g, x0 + d, paint)
    for s in (-1, 1):
        for y in (0.24, -0.50):
            k.side(s, y, y + 0.012, 0.80, 1.92, x0 + 0.004, "black")
        if near:
            k.box((s * (x0 + 0.02) - 0.015, -0.47, 1.18), (s * (x0 + 0.02) + 0.015, -0.44, 1.36), "steel")
            # Mirror on its arm.
            k.tube([(s * 0.66, 0.30, 1.35), (s * 0.80, 0.42, 1.62)], 0.012, "steel", n=5)
            k.box((s * 0.80 - 0.09, 0.40, 1.52), (s * 0.80 + 0.09, 0.44, 1.80), "black", 0.02)
            k.end(-1, s * 0.80 - 0.07, s * 0.80 + 0.07, 1.54, 1.78, 0.396, "lamp")
            k.lathe([(0.0, 0.04), (0.03, 0.035), (0.031, 0.0)], "amber", (s * 0.56, 0.335, 1.22), axis="y", n=8)
        # The rack's hoops, fore and aft.
        k.box((s * 0.46 - 0.05, -1.45, 0.72), (s * 0.46 + 0.05, -1.425, 0.82), "tail")
    for y in (0.46, -0.94):
        k.tube([(-0.72, y, 0.74), (-0.72, y, 2.26), (0.72, y, 2.26), (0.72, y, 0.74)], 0.024, p, bend=0.12, keep=True)
    for x in (-0.60, -0.36, -0.12, 0.12, 0.36, 0.60):
        k.tube([(x, 0.46, 2.27), (x, -0.94, 2.27)], 0.016, p, n=5)
    if near:
        k.tube([(-0.05, 0.345, 1.84), (0.12, 0.36, 1.50)], 0.008, "black", n=4)
        k.box((-0.30, -1.44, 0.98), (0.30, -0.86, 1.10), "black", 0.03)
        k.box((-0.09, -1.56, 0.42), (0.09, -1.42, 0.62), "black", 0.02)


def tool_cabinet(k):
    """A black roll cabinet with drawers, tools and a case on its top."""
    k.box((-0.52, -0.26, 0.13), (0.52, 0.24, 1.02), "black", 0.012)
    k.end(1, -0.50, 0.50, 0.15, 1.0, 0.246, "black", "drawers", fine=1.3, far=True)
    k.box((-0.53, -0.27, 1.02), (0.53, 0.27, 1.05), "rubber")
    if not k.near:
        k.box((-0.48, -0.22, 0.0), (0.48, 0.2, 0.13), "black")
        return
    for x in (-0.44, 0.44):
        for y in (-0.19, 0.17):
            k.lathe([(-0.02, 0.0), (-0.02, 0.055), (0.02, 0.055), (0.02, 0.0)], "rubber", (x, y, 0.055), n=10)
            k.box((x - 0.035, y - 0.03, 0.07), (x + 0.035, y + 0.03, 0.13), "steel")
    k.tube([(0.53, -0.16, 0.88), (0.59, -0.16, 0.88), (0.59, 0.14, 0.88), (0.53, 0.14, 0.88)], 0.012, "steel", bend=0.03)
    k.box((-0.46, -0.18, 1.05), (-0.06, 0.06, 1.25), "red", 0.012)
    k.tube([(-0.33, -0.06, 1.25), (-0.33, -0.06, 1.29), (-0.19, -0.06, 1.29), (-0.19, -0.06, 1.25)], 0.009, "steel", n=5)
    k.lathe([(0.0, 0.0), (0.0, 0.045), (0.15, 0.045), (0.17, 0.02), (0.2, 0.02), (0.2, 0.0)], "yellow", (0.12, -0.10, 1.05), axis="z", n=10)
    for i in range(3):
        k.tube([(0.24 + i * 0.05, -0.12, 1.062), (0.27 + i * 0.05, 0.12, 1.062)], 0.009, "steel", n=5)
    k.box((-0.02, 0.10, 1.05), (0.16, 0.22, 1.075), "yellow", 0.004)


def bench(k):
    """A steel work bench with a wooden top, a vice, a shelf and cans under it."""
    k.box((-1.10, -0.36, 0.84), (1.10, 0.36, 0.90), "steel", 0.006)
    k.panel([(-1.09, 0.35, 0.904), (1.09, 0.35, 0.904), (1.09, -0.35, 0.904), (-1.09, -0.35, 0.904)][::-1], "steel", "wood", far=True)
    for x in (-1.04, 1.04):
        for y in (-0.31, 0.31):
            k.box((x - 0.03, y - 0.03, 0.0), (x + 0.03, y + 0.03, 0.84), "grey")
    k.box((-1.04, -0.31, 0.22), (1.04, 0.31, 0.25), "grey")
    k.box((-1.04, 0.28, 0.72), (1.04, 0.31, 0.84), "grey")
    # A drawer unit under the right end, boxes and cans on the shelf.
    k.box((0.45, -0.28, 0.36), (1.0, 0.33, 0.82), "grey", 0.008)
    for z in (0.40, 0.55, 0.70):
        k.end(1, 0.48, 0.97, z, z + 0.11, 0.334, "olive_dark")
        if k.near:
            k.tube([(0.64, 0.335, z + 0.08), (0.64, 0.355, z + 0.08), (0.81, 0.355, z + 0.08), (0.81, 0.335, z + 0.08)], 0.006, "steel", n=4)
    k.box((-0.95, -0.2, 0.25), (-0.45, 0.2, 0.50), "olive", 0.012)
    if not k.near:
        return
    for x, y, c in ((-0.25, 0.05, "yellow"), (-0.05, -0.08, "white"), (0.15, 0.06, "olive")):
        k.lathe([(0.0, 0.0), (0.0, 0.085), (0.28, 0.085), (0.28, 0.07), (0.27, 0.0)], c, (x, y, 0.25), axis="z", n=12)
    # The vice.
    k.lathe([(0.0, 0.0), (0.0, 0.09), (0.04, 0.09), (0.06, 0.05), (0.09, 0.05), (0.09, 0.0)], "grey", (-0.75, 0.18, 0.904), axis="z", n=10)
    k.box((-0.80, 0.08, 0.97), (-0.70, 0.22, 1.06), "grey", 0.012)
    k.box((-0.83, 0.20, 1.02), (-0.67, 0.235, 1.10), "steel", 0.004)
    k.box((-0.83, 0.275, 1.02), (-0.67, 0.31, 1.10), "steel", 0.004)
    k.box((-0.79, 0.29, 0.97), (-0.71, 0.36, 1.05), "grey", 0.012)
    k.tube([(-0.75, 0.36, 1.0), (-0.75, 0.44, 1.0)], 0.013, "steel", n=6)
    k.tube([(-0.84, 0.43, 1.03), (-0.66, 0.43, 0.97)], 0.007, "steel", n=5)
    k.box((-0.15, -0.28, 0.904), (0.35, -0.02, 1.10), "red", 0.012)
    k.tube([(0.02, -0.15, 1.10), (0.02, -0.15, 1.14), (0.18, -0.15, 1.14), (0.18, -0.15, 1.10)], 0.009, "steel", n=5)
    k.box((0.62, -0.22, 0.904), (0.92, 0.0, 0.93), "white")
    k.tube([(0.52, 0.12, 0.915), (0.78, 0.20, 0.915)], 0.01, "steel", n=5)


def nitrogen_cart(k):
    """A nitrogen servicing trailer of the NAN-4 type: six bottles strapped in a white frame, the gauges at the front."""
    near = k.near
    k.box((-0.34, -1.05, 0.30), (0.34, 0.95, 0.36), "white")
    for s in (-1, 1):
        k.box((s * 0.56 - 0.03, -1.05, 0.28), (s * 0.56 + 0.03, 0.75, 0.36), "white")
        k.wheel(s * 0.66, -0.62, 0.22, 0.13, "white", s, bolts=False)
        for i, z in enumerate((0.52, 0.80, 1.08)):
            if near or i != 1:
                prof = [(-0.88, 0.0), (-0.88, 0.06), (-0.80, 0.118), (0.52, 0.118), (0.64, 0.07), (0.70, 0.032), (0.80, 0.032), (0.80, 0.0)]
                k.lathe(prof, "grey", (s * 0.24, -0.12, z), axis="y", n=14)
            if near:
                k.lathe([(0.0, 0.119), (0.10, 0.119)], "black", (s * 0.24, 0.20, z), axis="y", n=14)
                k.tube([(s * 0.24, 0.66, z), (s * 0.24, 0.74, z), (s * 0.05, 0.76, z), (0.0, 0.76, 0.9)], 0.007, "brass", n=4, bend=0.04)
        # The hoops that hold the bottles.
        for y in (-0.80, 0.10):
            k.tube([(s * 0.40, y, 0.34), (s * 0.40, y, 1.24), (0.0, y, 1.24)], 0.022, "white", bend=0.06, keep=True)
        k.side(s, -0.62, 0.06, 0.93, 1.09, 0.375, "grey", "nitrogen", fine=1.5) if near else None
        k.tube([(s * 0.40, -0.80, 1.24), (s * 0.40, 0.72, 1.24), (s * 0.40, 0.92, 1.0)], 0.018, "white", bend=0.08, keep=True)
    k.box((-0.66, -0.66, 0.18), (0.66, -0.58, 0.26), "white")
    # The gauge panel, sloped, over its box.
    v = [(-0.42, 0.72, 0.36), (0.42, 0.72, 0.36), (0.42, 0.98, 0.36), (-0.42, 0.98, 0.36), (-0.42, 0.72, 1.22), (0.42, 0.72, 1.22), (0.42, 0.98, 0.74), (-0.42, 0.98, 0.74)]
    k.solid(v, [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (3, 2, 1, 0)], "white", 0.012)
    nrm = Vector((0, 0.48, 0.26)).normalized() * 0.006
    c = [Vector(p) + nrm for p in ((0.39, 0.965, 0.77), (-0.39, 0.965, 0.77), (-0.39, 0.735, 1.193), (0.39, 0.735, 1.193))]
    k.panel(c, "white", "n2_panel", fine=1.7, far=True)
    # The front wheel, the tow bar, the hose on its hook.
    k.wheel(0.0, 0.72, 0.17, 0.10, "white", 1, bolts=False)
    k.tube([(-0.14, 0.98, 0.33), (0, 1.55, 0.30)], 0.02, "white", keep=True)
    k.tube([(0.14, 0.98, 0.33), (0, 1.55, 0.30)], 0.02, "white", keep=True)
    if near:
        k.tube([(0.045 * math.cos(t), 1.59 + 0.045 * math.sin(t), 0.30) for t in [2 * math.pi * i / 10 for i in range(10)]], 0.014, "steel", closed=True)
        for i in range(3):
            x = -0.36 - i * 0.035
            k.tube([(x, -1.10, 1.10), (x, -0.86 - 0.02 * i, 1.10), (x, -0.86, 0.55), (x, -1.12, 0.52 - 0.02 * i)], 0.013, "rubber", closed=True, bend=0.12)
        k.side(-1, 0.76, 0.94, 0.42, 0.64, 0.426, "white", "label", fine=1.6)


def stand(k):
    """The low yellow maintenance platform with a white chequered deck, crossed braces and steps."""
    near, p = k.near, "yellow"
    h, hx, hy = 1.05, 0.45, 0.85
    for x in (-hx, hx):
        for y in (-hy, hy):
            k.box((x - 0.025, y - 0.025, 0.06), (x + 0.025, y + 0.025, h), p, 0.004)
            if near:
                k.lathe([(-0.02, 0.0), (-0.02, 0.06), (0.02, 0.06), (0.02, 0.0)], "rubber", (x, y, 0.06), n=10)
        k.box((x - 0.02, -hy, 0.16), (x + 0.02, hy, 0.20), p)
        if near:
            k.tube([(x * 1.02, -hy, 0.20), (x * 1.02, hy, h - 0.06)], 0.017, p, n=4)
            k.tube([(x * 0.98, hy, 0.20), (x * 0.98, -hy, h - 0.06)], 0.017, p, n=4)
    for y in (-hy, hy):
        k.box((-hx, y - 0.02, 0.16), (hx, y + 0.02, 0.20), p)
        if near:
            k.tube([(-hx, y, 0.20), (hx, y, h - 0.06)], 0.017, p, n=4)
            k.tube([(hx, y * 1.01, 0.20), (-hx, y * 1.01, h - 0.06)], 0.017, p, n=4)
    k.box((-hx - 0.05, -hy - 0.05, h - 0.05), (hx + 0.05, hy + 0.05, h + 0.02), "white", 0.006)
    k.panel([(-hx - 0.02, -hy - 0.02, h + 0.024), (hx + 0.02, -hy - 0.02, h + 0.024), (hx + 0.02, hy + 0.02, h + 0.024), (-hx - 0.02, hy + 0.02, h + 0.024)], "grey", "chequer", far=True)
    for x in (-hx - 0.05, hx + 0.05):
        k.box((x - 0.012, -hy - 0.05, h + 0.02), (x + 0.012, hy + 0.05, h + 0.06), p)
    # The steps at the back and the rail on the wall's side.
    for s in (-1, 1):
        k.tube([(s * 0.30, -hy - 0.05, h), (s * 0.30, -hy - 0.55, 0.02)], 0.022, p, n=4, keep=True)
    for i in range(3):
        t = (i + 1) / 4
        k.box((-0.30, -hy - 0.05 - 0.5 * t - 0.09, h * (1 - t) - 0.015), (0.30, -hy - 0.05 - 0.5 * t + 0.09, h * (1 - t) + 0.015), "white")
    k.tube([(-hx - 0.03, -hy, h), (-hx - 0.03, -hy, h + 0.95), (-hx - 0.03, hy, h + 0.95), (-hx - 0.03, hy, h)], 0.02, p, bend=0.10, keep=True)
    k.tube([(-hx - 0.03, -hy, h + 0.5), (-hx - 0.03, hy, h + 0.5)], 0.016, p, n=5)


def hose_cabinet(k):
    """A fire hose's red wall cabinet with a hand extinguisher hung on each side. Its back (y 0) goes on the wall."""
    k.box((-0.40, 0.0, 0.90), (0.40, 0.27, 1.70), "red", 0.01)
    k.end(1, -0.36, 0.36, 0.94, 1.66, 0.274, "black")
    k.end(1, -0.352, 0.352, 0.948, 1.652, 0.278, "red", far=True)
    k.end(1, -0.20, 0.20, 1.14, 1.54, 0.282, "red", "hose", fine=1.4, far=True)
    if k.near:
        k.box((0.29, 0.27, 1.24), (0.33, 0.30, 1.36), "steel", 0.006)
        for z in (1.02, 1.56):
            k.box((-0.37, 0.27, z), (-0.35, 0.29, z + 0.08), "steel")
    for s in (-1, 1):
        k.lathe([(0.0, 0.0), (0.0, 0.07), (0.02, 0.085), (0.42, 0.085), (0.49, 0.04), (0.54, 0.03), (0.54, 0.0)], "red", (s * 0.62, 0.12, 1.02), axis="z", n=14)
        k.end(1, s * 0.62 - 0.05, s * 0.62 + 0.05, 1.14, 1.32, 0.207, "red", "label", fine=1.6)
        if k.near:
            k.box((s * 0.62 - 0.03, 0.0, 1.46), (s * 0.62 + 0.03, 0.06, 1.52), "steel")
            k.tube([(s * 0.62, 0.05, 1.57), (s * 0.62, 0.22, 1.62)], 0.010, "steel", n=5)
            k.tube([(s * 0.62, 0.05, 1.56), (s * 0.62, 0.20, 1.56)], 0.010, "steel", n=5)
            k.tube([(s * 0.66, 0.12, 1.54), (s * 0.73, 0.14, 1.50), (s * 0.73, 0.14, 1.22)], 0.012, "rubber", bend=0.05)


# name: (builder, atlas density relative to the truck's, paint wear 0..1)
ITEMS = {
    "fuel_truck": (fuel_truck, 1.0, 0.25),
    "gpu": (gpu, 1.8, 0.3),
    "extinguisher": (extinguisher, 2.4, 0.35),
    "tug": (tug, 1.5, 0.9),
    "tool_cabinet": (tool_cabinet, 2.0, 0.2),
    "bench": (bench, 1.5, 0.3),
    "nitrogen_cart": (nitrogen_cart, 1.7, 0.35),
    "stand": (stand, 1.6, 0.7),
    "hose_cabinet": (hose_cabinet, 1.8, 0.2),
}


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def bake_material(decals, colour, orm):
    """Two ways of one material: the baked colour (paint, wear, decal, occlusion) or the roughness / metal, emitted."""
    m = bpy.data.materials.new("bake")
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()

    def node(kind, **kw):
        n = t.nodes.new(kind)
        for a, b in kw.items():
            setattr(n, a, b)
        return n

    def link(a, b):
        t.links.new(a, b)

    def math_(op, a, b, clamp=False):
        n = node("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, v in enumerate((a, b)):
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                link(v, n.inputs[i])
        return n.outputs[0]

    def mix(fac, a, b):
        n = node("ShaderNodeMix", data_type="RGBA")
        for sock, v in ((n.inputs["Factor"], fac), (n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(v, (int, float, tuple)):
                sock.default_value = v
            else:
                link(v, sock)
        return n.outputs[2]

    paint = node("ShaderNodeAttribute", attribute_name="paint")
    geo = node("ShaderNodeNewGeometry")
    big = node("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value = 3.0
    big.inputs["Detail"].default_value = 6.0
    fine = node("ShaderNodeTexNoise")
    fine.inputs["Scale"].default_value = 22.0
    fine.inputs["Detail"].default_value = 8.0
    for n in (big, fine):
        link(geo.outputs["Position"], n.inputs["Vector"])
    # Faded and dusty patches; chips through the paint where both noises are high.
    tone = math_("ADD", math_("MULTIPLY", big.outputs[0], 0.34), 0.83)
    c = node("ShaderNodeVectorMath", operation="SCALE")
    link(paint.outputs["Color"], c.inputs[0])
    link(tone, c.inputs["Scale"])
    col = c.outputs[0]
    chip = math_("MULTIPLY", math_("SUBTRACT", math_("ADD", fine.outputs[0], math_("MULTIPLY", big.outputs[0], 0.6)), 0.99), 14.0, True)
    chip = math_("MULTIPLY", chip, paint.outputs["Alpha"])
    col = mix(chip, col, (*lin((0.30, 0.20, 0.13)), 1))
    sep = node("ShaderNodeSeparateXYZ")
    link(geo.outputs["Position"], sep.inputs[0])
    low = math_("MULTIPLY", math_("SUBTRACT", 0.8, sep.outputs[2]), 0.42, True)
    col = mix(math_("MULTIPLY", low, big.outputs[0]), col, (*lin((0.50, 0.42, 0.31)), 1))
    uv = node("ShaderNodeUVMap", uv_map="decal")
    im = node("ShaderNodeTexImage", image=decals, extension="CLIP")
    link(uv.outputs[0], im.inputs[0])
    col = mix(im.outputs["Alpha"], col, im.outputs["Color"])
    ao = node("ShaderNodeAmbientOcclusion", samples=24)
    ao.inputs["Distance"].default_value = 0.6
    shade = math_("ADD", math_("MULTIPLY", ao.outputs["AO"], 0.55), 0.45)
    c = node("ShaderNodeVectorMath", operation="SCALE")
    link(col, c.inputs[0])
    link(shade, c.inputs["Scale"])
    e1, e2 = node("ShaderNodeEmission"), node("ShaderNodeEmission")
    link(c.outputs[0], e1.inputs[0])
    rough = node("ShaderNodeAttribute", attribute_name="orm")
    parts, orm_out = node("ShaderNodeSeparateColor"), node("ShaderNodeCombineColor")
    link(mix(chip, rough.outputs["Color"], (0.0, 0.85, 0.1, 1)), parts.inputs[0])
    for i, v in enumerate((ao.outputs["AO"], parts.outputs[1], parts.outputs[2])):
        link(v, orm_out.inputs[i])
    link(orm_out.outputs[0], e2.inputs[0])
    out = node("ShaderNodeOutputMaterial")
    target = node("ShaderNodeTexImage", image=colour)

    def use(what):
        link((e1 if what == "colour" else e2).outputs[0], out.inputs[0])
        target.image = colour if what == "colour" else orm
        t.nodes.active = target

    return m, use


def main():
    dst = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tmp = tempfile.mkdtemp(prefix="ground_kit_")
    sheet = os.path.join(tmp, "decals.png")
    subprocess.run([os.path.join(HERE, "decals.sh"), sheet], check=True)
    objs = []
    for i, (name, (build, density, wear)) in enumerate(ITEMS.items()):
        for near in (True, False):
            k = Item(near, density, wear)
            build(k)
            o = k.mesh(name if near else name + "_far")
            o.location = (i * 14.0, 0.0 if near else 30.0, 0.0)
            objs.append(o)
            print("MODEL", o.name, tris(o), "triangles", [round(v, 2) for v in o.dimensions])
    k = Item(True, 1.0, 0.0)  # the plain patches, one a paint, in the open; not exported
    for i, paint in enumerate(PAINT):
        k._put([(i, 0, 1), (i + 0.2, 0, 1), (i + 0.2, 0.2, 1), (i, 0.2, 1)], [(0, 1, 2, 3)], paint)
    patches = k.mesh("patches")
    patches.location = (0, 40, 0)
    objs.append(patches)
    decals = bpy.data.images.load(sheet)
    colour = bpy.data.images.new("ground_kit", ATLAS, ATLAS)
    orm = bpy.data.images.new("ground_kit_orm", ORM, ORM)
    orm.colorspace_settings.name = "Non-Color"
    mat, use = bake_material(decals, colour, orm)
    for o in objs:
        o.data.materials.append(mat)
        o.data.uv_layers["atlas"].active = True
        o.data.uv_layers["atlas"].active_render = True
        o.select_set(True)
        plain = o.data.attributes["plain"].data
        for p in o.data.polygons:
            p.select = plain[p.index].value == 0
            if not p.select:
                for li in p.loop_indices:
                    o.data.uv_layers["atlas"].data[li].uv = (-5.0, -5.0)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(rotate=True, scale=True, merge_overlap=True, margin_method="FRACTION", margin=0.002, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    # The ground under each piece, for the shade below it.
    me = bpy.data.meshes.new("ground")
    me.from_pydata([(-9, -9, 0), (400, -9, 0), (400, 45, 0), (-9, 45, 0)], [], [(0, 1, 2, 3)])
    ground = bpy.data.objects.new("ground", me)
    bpy.context.scene.collection.objects.link(ground)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 6
    sc.render.bake.margin = 3
    sc.render.threads_mode = "FIXED"
    sc.render.threads = 4
    for what in ("colour", "orm"):
        use(what)
        bpy.ops.object.bake(type="EMIT", use_clear=True)
    bpy.data.objects.remove(ground)
    for im in (colour, orm):
        im.filepath_raw = os.path.join(tmp, im.name + ".png")
        im.file_format = "PNG"
        im.save()
    uv = patches.data.uv_layers["atlas"].data
    middle = [sum((uv[li].uv for li in p.loop_indices), Vector((0, 0))) / 4 for p in patches.data.polygons]
    objs.remove(patches)
    bpy.data.objects.remove(patches)
    for o in objs:
        plain = o.data.attributes["plain"].data
        for p in o.data.polygons:
            if plain[p.index].value:
                for li in p.loop_indices:
                    o.data.uv_layers["atlas"].data[li].uv = middle[plain[p.index].value - 1]
        o.data.attributes.remove(o.data.attributes["plain"])
    out = bpy.data.materials.new("ground_kit")
    out.use_nodes = True
    t = out.node_tree
    bsdf = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    a, b, s = t.nodes.new("ShaderNodeTexImage"), t.nodes.new("ShaderNodeTexImage"), t.nodes.new("ShaderNodeSeparateColor")
    a.image, b.image = colour, orm
    t.links.new(a.outputs[0], bsdf.inputs["Base Color"])
    t.links.new(b.outputs[0], s.inputs[0])
    t.links.new(s.outputs["Green"], bsdf.inputs["Roughness"])
    t.links.new(s.outputs["Blue"], bsdf.inputs["Metallic"])
    out.use_backface_culling = True
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(out)
        for n in ("paint", "orm"):
            o.data.color_attributes.remove(o.data.color_attributes[n])
        o.data.uv_layers.remove(o.data.uv_layers["decal"])
        o.location = (0, 0, 0)
        o.data.transform(Matrix.Rotation(math.pi, 4, "Z"))  # front along +Z in Godot
        w = o.modifiers.new("wn", "WEIGHTED_NORMAL")
        w.keep_sharp = True
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", use_selection=False, export_apply=True, export_yup=True,
                              export_image_format="AUTO", export_vertex_color="NONE")
    # The occlusion is the second atlas's red, which the exporter has no plain socket for.
    doc, blob = read_glb(dst)
    m = doc["materials"][0]
    m["occlusionTexture"] = {"index": m["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"]}
    write_glb(dst, doc, [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in doc["bufferViews"]])
    area = sum(p.area for p in objs[0].data.polygons)
    uvs = objs[0].data.uv_layers["atlas"].data
    ua = sum(abs(sum(uvs[a].uv.x * uvs[b].uv.y - uvs[b].uv.x * uvs[a].uv.y for a, b in zip(p.loop_indices, [*p.loop_indices[1:], p.loop_indices[0]]))) / 2 for p in objs[0].data.polygons)
    print("MODEL the truck has", round(math.sqrt(ua / area) * ATLAS), "px/m")
    print("MODEL file", os.path.getsize(dst), "bytes")
    if os.environ.get("KEEP"):
        colour.filepath_raw = os.environ["KEEP"]
        colour.save()


main()
