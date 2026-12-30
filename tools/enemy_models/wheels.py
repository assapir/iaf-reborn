# A vehicle model's wheels and tracks as nodes of their own, which the game turns (docs/ai.md §19, shared/ai/convoys.gd):
# "wheel_l0", "wheel_r0" ... (left and right, front to back), each with its origin on its axle, and "track_l",
# "track_r", a band round a tank's wheels whose texture runs along it, one repeat every TRACK_REPEAT m.
# Blender's frame: x right, y forward, z up, metres. Used by convert.py and range.py.
import bpy
import numpy as np
from mathutils import Matrix, Vector

# The T-72's links are 0.137 m apart (its RMSh track); the texture holds four.
TRACK_REPEAT = 0.548
TRACK_THICK = 0.06


def parts_of(me):
    """Each polygon's connected piece (points at one place joined, so a UV seam does not cut a piece), as an array."""
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    _, vid = np.unique(np.round(co.reshape(-1, 3), 3), axis=0, return_inverse=True)
    root = list(range(vid.max() + 1))

    def find(a):
        while root[a] != a:
            root[a] = root[root[a]]
            a = root[a]
        return a

    for p in me.polygons:
        first = find(int(vid[p.vertices[0]]))
        for v in p.vertices[1:]:
            root[find(int(vid[v]))] = first
    return np.array([find(int(vid[p.vertices[0]])) for p in me.polygons])


def _box(me, polys):
    pts = [me.vertices[v].co for i in polys for v in me.polygons[i].vertices]
    return (Vector([min(p[k] for p in pts) for k in range(3)]), Vector([max(p[k] for p in pts) for k in range(3)]))


def _take(o, polys, name):
    """The polygons `polys` of `o` as a new object `name` (they leave `o`)."""
    bpy.ops.object.mode_set(mode="OBJECT") if bpy.context.object and bpy.context.object.mode != "OBJECT" else None
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    me = o.data
    me.polygons.foreach_set("select", np.isin(np.arange(len(me.polygons)), list(polys)))
    sel = np.zeros(len(me.vertices), bool)
    for i in polys:
        sel[list(me.polygons[i].vertices)] = True
    me.vertices.foreach_set("select", sel)
    me.edges.foreach_set("select", np.zeros(len(me.edges), bool))
    bpy.context.tool_settings.mesh_select_mode = (False, False, True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    new = [x for x in bpy.context.selected_objects if x != o][0]
    new.name = new.data.name = name
    return new


def split_wheels(o, axles, inside):
    """Every piece of `o` within an axle's circle ((y, z, radius) front to back) and farther than `inside` m from the
    middle becomes that side's wheel, hung on `o`. Returns the wheels."""
    out = []
    for i, (y, z, r) in enumerate(axles):
        for side, tag in ((-1, "l"), (1, "r")):
            me = o.data
            part = parts_of(me)
            polys = []
            for k in np.unique(part):
                mine = np.flatnonzero(part == k)
                a, b = _box(me, mine)
                far = max(abs(a.y - y), abs(b.y - y), abs(a.z - z), abs(b.z - z))
                if far <= r * 1.06 and (a.x + b.x) / 2 * side > inside:
                    polys.extend(mine.tolist())
            assert polys, "no wheel at y %.2f %s" % (y, tag)
            a, b = _box(me, polys)
            w = _take(o, polys, "wheel_%s%d" % (tag, i))
            pivot = Vector(((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2))
            w.data.transform(Matrix.Translation(-pivot))
            w.matrix_world = Matrix.Translation(pivot)
            w.parent = o
            out.append(w)
    return out


def _track_material():
    px = 64
    im = bpy.data.images.new("track", px, 4 * px)
    y, x = np.mgrid[0:4 * px, 0:px]
    v = (y % px) / px  # along one link
    u = x / px
    c = np.full((4 * px, px), 0.30)
    c[(v < 0.12)] = 0.10  # the gap between two links
    c[(v > 0.42) & (v < 0.6)] = 0.42  # the cleat
    c[(np.abs(u - 0.5) < 0.1) & (v > 0.2) & (v < 0.9)] = 0.16  # the guide's slot
    c[(np.abs(u - 0.5) > 0.44)] *= 0.7  # the pins' ends
    c *= 0.9 + 0.2 * np.random.default_rng(72).random(c.shape)
    a = np.dstack([c * 1.0, c * 0.92, c * 0.8, np.ones_like(c)]).astype(np.float32)
    im.pixels.foreach_set(a.ravel())
    im.pack()
    m = bpy.data.materials.new("track")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    t = m.node_tree.nodes.new("ShaderNodeTexImage")
    t.image = im
    m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.8
    m.use_backface_culling = True
    return m


def _hull(pts):
    """The convex hull of 2-D points, anticlockwise."""
    pts = sorted(set(pts))

    def half(seq):
        h = []
        for p in seq:
            while len(h) > 1 and (h[-1][0] - h[-2][0]) * (p[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (
                    p[0] - h[-2][0]) <= 1e-6:
                h.pop()
            h.append(p)
        return h[:-1]

    return half(pts) + half(pts[::-1])


def split_tracks(o, length):
    """The pieces of `o` longer than `length` m standing on the ground beside the hull (the tank's tracks) replaced by
    bands on their outline, whose texture's v grows from the ground's front to its back, up and forward again."""
    mat = _track_material()
    out = []
    for side, tag in ((-1, "l"), (1, "r")):
        me = o.data
        part = parts_of(me)
        found = None
        for k in np.unique(part):
            mine = np.flatnonzero(part == k)
            a, b = _box(me, mine)
            if a.x * b.x > 0 and (a.x + b.x) * side > 0 and b.y - a.y > length and a.z < 0.05 and b.z < 1.4:
                found = (mine.tolist(), a, b)
        assert found, "no track " + tag
        polys, a, b = found
        ring = _hull([(round(me.vertices[v].co.y, 3), round(me.vertices[v].co.z, 3)) for i in polys
                      for v in me.polygons[i].vertices])
        bpy.data.objects.remove(_take(o, polys, "old"))
        ring = ring[::-1]  # clockwise in (y, z): the ground run goes back, the upper run forward
        n = len(ring)
        inner = []
        for i in range(n):
            p0, p1, p2 = (Vector(ring[(i + d) % n]) for d in (-1, 0, 1))
            e = (p1 - p0).normalized() + (p2 - p1).normalized()
            inner.append(p1 + Vector((e.y, -e.x)).normalized() * TRACK_THICK)
        s = [0.0]
        for i in range(n):
            s.append(s[-1] + (Vector(ring[(i + 1) % n]) - Vector(ring[i])).length)
        # a whole number of repeats round the band
        k = max(1, round(s[-1] / TRACK_REPEAT)) / s[-1]
        verts, faces, uvs = [], [], []
        x0, x1 = a.x, b.x
        for i in range(n):
            j = (i + 1) % n
            (ya, za), (yb, zb) = ring[i], ring[j]
            (yc, zc), (yd, zd) = inner[i], inner[j]
            v0, v1 = s[i] * k, s[i + 1] * k
            for quad, us in (
                (((x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb)), (0, 1, 1, 0)),
                (((x1, yc, zc), (x0, yc, zc), (x0, yd, zd), (x1, yd, zd)), (1, 0, 0, 1)),
                (((x1, ya, za), (x1, yc, zc), (x1, yd, zd), (x1, yb, zb)), (0.97, 1, 1, 0.97)),
                (((x0, yc, zc), (x0, ya, za), (x0, yb, zb), (x0, yd, zd)), (0, 0.03, 0.03, 0)),
            ):
                faces.append(tuple(range(len(verts), len(verts) + 4)))
                verts += quad
                uvs += list(zip(us, (v0, v0, v1, v1)))
        tm = bpy.data.meshes.new("track_" + tag)
        tm.from_pydata(verts, [], faces)
        uv = tm.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", np.array(uvs, np.float32).ravel())
        tm.materials.append(mat)
        t = bpy.data.objects.new("track_" + tag, tm)
        bpy.context.scene.collection.objects.link(t)
        # facing out: the outer band's normals away from the middle
        f = tm.polygons[0]
        mid = Vector((0, (a.y + b.y) / 2, (a.z + b.z) / 2))
        c = f.center - mid
        if f.normal.y * c.y + f.normal.z * c.z < 0:
            tm.flip_normals()
        t.parent = o
        out.append(t)
    return out
