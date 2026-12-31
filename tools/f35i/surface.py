# The F-35I's skin as a surface (docs/f35i.md §5.1): the coating's matte grey with a faintly uneven sheen, and what
# photographs of real F-35Is show on it (skin_sheets.py's flat drawings: tape, doors, hatches, vents, small print),
# written into the skin's colour, normal and roughness textures, all our own; also the fins' formation strips made pale
# and unlit by day.
#
#   blender -b --python tools/f35i/surface.py -- shared/extra/planes/f35i     # needs rsvg-convert
#
# Every texel's world position and normal are baked from the model (Cycles, emission); each texel looks its place up in
# the drawing of the side it is seen from. On rig.py's output it first prepares the model (widen, cut_inner_strips, the
# maps' entries); on a model it already did it only paints again, and the .bin files stay as they are.
import json
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from skin_sheets import COAT, sheets  # noqa: E402

DIR = sys.argv[sys.argv.index("--") + 1]
MODELS = ("f35i.gltf", "f35i_bc.gltf")  # the cockpit view's model shares the skin textures and UVs
ROUGH = 0.55  # a matte coating: broad, soft highlights
SPECULAR = 0.35  # its reflectance, half a paint's: no white sky glare along the spine at a low angle (photos)
SHINE = 0.9  # roughness a sheet's full step of shine takes off
RELIEF = 0.0012  # m, a sheet's full step of height
WIDE = ("skin_37", "skin_42")  # their colour is drawn at twice the width: the nose's and the sides' print
# Parts without a texture, in the coating's own grey (Material.001: the main gear's doors and the nose door's brace).
SAME_COAT = ("nose_door", "pylon", "skin_plain", "Material.001")
# The landing gear as on 901 parked: white legs, black tyres. (part, the material the model gives it) -> ours.
GEAR = {"gear_white": ((0.62, 0.62, 0.60, 1), 0.5, (("LdgF", "Whitish_grey"), ("LdgF", "skin_45"), ("WheelsA", "skin_45"),
                                                    ("LdgL", "Whitish_grey"), ("LdgR", "Whitish_grey"))),
        "tyre": ((0.012, 0.012, 0.012, 1), 0.9, (("WheelsA", "metal"), ("WheelsB", "Rubber.001"),
                                                 ("WheelsC", "Rubber.001")))}
NOT_REAL = "Material.021"  # a bar on each side of the nose that no F-35I shows: cut out by its alpha
# The fins' formation ("slime") light strips, two layers in the download, both lit green: real ones are
# electroluminescent panels, a pale grey-green barely seen by day (photos). The game's formation lights light them
# (night_lights.gd add_strips); the fins' inner faces carry none (docs/f35i.md §5.1), so theirs are cut.
LIGHT_STRIPS = ("Glowing_green", "Grey")
FIN_CANT, FIN_MID = 0.351, 1.366  # the fin's middle plane: |x| = FIN_MID + FIN_CANT * height (m, glTF frame)
STRIP_COLOUR = (0.28, 0.34, 0.22, 1.0)  # linear
MARKINGS = ("iaf_roundel", "sqn116")  # rig.py's low-visibility markings: paint on the coating, its specular level
ENC = 0.02  # the position bake's scale (m -> 0..1 round 0.5)


def h(*k):
    """A hash of integer arrays to [0, 1)."""
    x = np.uint64(1469598103934665603)
    for v in k:
        x = (x ^ np.asarray(v).astype(np.int64).astype(np.uint64)) * np.uint64(1099511628211)
        x ^= x >> np.uint64(29)
    return (x % np.uint64(1 << 20)).astype(np.float64) / float(1 << 20)


def noise(p, scale, seed):
    """Smooth value noise in 3D, [0, 1)."""
    q = p / scale
    i = np.floor(q).astype(np.int64)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (
                    f[..., 2] if dz else 1 - f[..., 2])
                out = out + w * h(i[..., 0] + dx, i[..., 1] + dy, i[..., 2] + dz, seed)
    return out


def bake(objs, images, socket):
    """Bakes the shading `socket` ("Position" or "Normal") of every skin material into its float image."""
    for mat, img in images.items():
        nt = mat.node_tree
        for n in [n for n in nt.nodes if n.name.startswith("srf_")]:
            nt.nodes.remove(n)
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        geo.name = "srf_geo"
        em = nt.nodes.new("ShaderNodeEmission")
        em.name = "srf_em"
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        out.name = "srf_out"
        out.target = 'CYCLES'
        enc = nt.nodes.new("ShaderNodeVectorMath")  # into 0..1: the bake keeps no negative values
        enc.name = "srf_enc"
        enc.operation = 'MULTIPLY_ADD'
        k = ENC if socket == "Position" else 0.5
        enc.inputs[1].default_value = (k, k, k)
        enc.inputs[2].default_value = (0.5, 0.5, 0.5)
        nt.links.new(geo.outputs[socket], enc.inputs[0])
        nt.links.new(enc.outputs[0], em.inputs["Color"])
        nt.links.new(em.outputs[0], out.inputs[0])
        nt.nodes.active = out
        out.is_active_output = True
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.name = "srf_tex"
        tex.image = img
        nt.nodes.active = tex
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.bake(type='EMIT', margin=4)
    return {m: np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4) for m, img in images.items()}


def outermost(objs):
    """The model's outermost surface seen from each side: sheet name -> (grid of x or z, its origin, step)."""
    verts, faces = [], []
    for o in objs:
        at = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        faces += [tuple(at + i for i in p.vertices) for p in o.data.polygons]
    tree, k = BVHTree.FromPolygons(verts, faces), 0.015
    xs, ys, zs = np.arange(-5.6, 5.6, k), np.arange(-7.2, 9.0, k), np.arange(-1.3, 2.8, k)
    out = {}
    for name, us, vs, ray, axis in (("left", ys, zs, lambda u, v: ((-20, u, v), (1, 0, 0)), 0),
                                    ("right", ys, zs, lambda u, v: ((20, u, v), (-1, 0, 0)), 0),
                                    ("top", xs, ys, lambda u, v: ((u, v, 20), (0, 0, -1)), 2),
                                    ("bottom", xs, ys, lambda u, v: ((u, v, -20), (0, 0, 1)), 2)):
        g = np.full((len(vs), len(us)), 1e3, np.float32)
        for i, v in enumerate(vs):
            for j, u in enumerate(us):
                at = tree.ray_cast(*map(Vector, ray(u, v)))[0]
                if at:
                    g[i, j] = at[axis]
        out[name] = g, us[0], vs[0], k
    return out


def look_up(a, u, v):
    """The array `a` at (u, v) pixels, bilinear."""
    h, w = a.shape[:2]
    u, v = np.clip(u - 0.5, 0, w - 1.001), np.clip(v - 0.5, 0, h - 1.001)
    i, j = v.astype(int), u.astype(int)
    f, g = (v - i)[:, None], (u - j)[:, None]
    return (a[i, j] * (1 - g) + a[i, j + 1] * g) * (1 - f) + (a[i + 1, j] * (1 - g) + a[i + 1, j + 1] * g) * f


def drawn(name, p, n, art, outer):
    """What the sheets put on each texel: premultiplied colour and its cover, height and shine (0.5: the skin's own)."""
    out = np.zeros(p.shape[:2] + (6,), np.float32)
    out[..., 4:] = 0.5
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    if name in ("skin_48", "skin_49"):
        parts = {"fin": np.ones(x.shape, bool)}
    else:
        aside = np.abs(n[..., 0]) > np.where(y > 3.9, 0.35, 0.6)  # the nose's sides slope: their print starts high
        parts = {"left": aside & (n[..., 0] < 0), "right": aside & (n[..., 0] > 0), "top": ~aside & (n[..., 2] > 0),
                 "bottom": ~aside & (n[..., 2] <= 0)}
    for part, sel in parts.items():
        at = np.nonzero(sel)
        u, v = (x[at], y[at]) if part in ("top", "bottom") else (y[at], z[at])
        if part in outer:  # not the ducts', bays' and wells' inside
            g, u0, v0, k = outer[part]
            i, j = np.rint((v - v0) / k).astype(int), np.rint((u - u0) / k).astype(int)
            seen = g[np.clip(i, 0, g.shape[0] - 1), np.clip(j, 0, g.shape[1] - 1)]
            ok = np.abs(seen - (z if part in ("top", "bottom") else x)[at]) < 0.08
            at, u, v = tuple(a[ok] for a in at), u[ok], v[ok]
        if len(u):
            s, layers = art[part]
            out[at] = look_up(layers, *s.uv((u, v)))
    return out


def surface(name, pos, nrm, art, outer):
    """Colour, height (m) and roughness for one texture's texels."""
    p, n = pos[..., :3], nrm[..., :3] * 2 - 1
    d = drawn(name, p, n, art, outer)
    # The coating: one grey, its sheen faintly uneven (it is put on by hand, panel by panel).
    col = np.array(COAT) * (1 - d[..., 3:4]) + d[..., :3]
    rough = ROUGH + 0.05 * (noise(p, 1.2, 13) - 0.5) + 0.04 * (noise(p, 0.25, 14) - 0.5) - SHINE * (d[..., 5] - 0.5)
    return np.clip(col, 0, 1), RELIEF * (d[..., 4] - 0.5), np.clip(rough, 0.05, 1)


def normal_map(height, pos, texel):
    """Tangent-space normal map (OpenGL: green up) of `height` over the UV layout; no slope across an island's edge."""
    p = pos[..., :3]
    def d(axis):
        dh = np.roll(height, -1, axis) - np.roll(height, 1, axis)
        dp = np.linalg.norm(np.roll(p, -1, axis) - np.roll(p, 1, axis), axis=-1)
        ok = (dp > 0) & (dp < 4 * texel) & (np.roll(pos[..., 3], -1, axis) > 0) & (np.roll(pos[..., 3], 1, axis) > 0)
        return np.where(ok, dh / np.maximum(dp, 1e-6), 0.0)
    nx, ny = -d(1), -d(0)  # rows run up the image in Blender's pixels
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.dstack([nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nz / ln * 0.5 + 0.5])


def save(rgb, path, colour):
    hgt, wid = rgb.shape[:2]
    img = bpy.data.images.new(os.path.basename(path), wid, hgt, alpha=False)
    img.colorspace_settings.name = 'sRGB' if colour else 'Non-Color'
    img.pixels.foreach_set(np.dstack([rgb, np.ones((hgt, wid))]).astype(np.float32).ravel())
    img.filepath_raw = path
    img.file_format = 'PNG'
    img.save()


def outward(objs):
    """Turns the download's inward-facing faces outward (the game draws them two-sided), so the normal bake picks
    the right view: a face turns when a ray along its normal hits the model and one against it leaves it."""
    dg = bpy.context.evaluated_depsgraph_get()
    sc = bpy.context.scene
    turned = 0
    for o in objs:
        mw = o.matrix_world
        rot = mw.to_3x3().inverted().transposed()
        flip = []
        for poly in o.data.polygons:
            c = mw @ poly.center
            n = (rot @ poly.normal).normalized()
            hit_out = sc.ray_cast(dg, c + n * 0.002, n, distance=30.0)[0]
            hit_in = sc.ray_cast(dg, c - n * 0.002, -n, distance=30.0)[0]
            if hit_out and not hit_in:
                flip.append(poly.index)
        if flip:
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.faces.ensure_lookup_table()
            bmesh.ops.reverse_faces(bm, faces=[bm.faces[i] for i in flip])
            bm.to_mesh(o.data)
            bm.free()
            turned += len(flip)
    print("surface.py: %d inward faces turned" % turned)


def _uvs(doc, mat_names):
    """{skin material name: [TEXCOORD_0 accessor index, ...]} of a glTF."""
    out = {}
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            name = mat_names[prim.get("material", 0)]
            if name.startswith("skin_") and name != "skin_plain":
                out.setdefault(name, set()).add(prim["attributes"]["TEXCOORD_0"])
    return out


def cut_inner_strips(doc):
    """Drops the strips on the fins' inner faces (LIGHT_STRIPS): each strip is a few loose pieces, whole pieces go."""
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            if doc["materials"][prim["material"]]["name"] not in LIGHT_STRIPS:
                continue
            views = []
            for a, kind, n in ((prim["attributes"]["POSITION"], np.float32, 3), (prim["indices"], np.uint16, 1)):
                acc = doc["accessors"][a]
                bv = doc["bufferViews"][acc["bufferView"]]
                path = os.path.join(DIR, doc["buffers"][bv["buffer"]]["uri"])
                off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
                views.append((acc, path, off, np.fromfile(path, kind, acc["count"] * n, offset=off).reshape(-1, n)))
            pos = views[0][3]
            acc, path, off, idx = views[1]
            tris = idx.reshape(-1, 3)
            _, at = np.unique(pos.round(4), axis=0, return_inverse=True)
            piece = at.ravel()[tris]  # each corner's piece: the lowest vertex it hangs together with
            low = np.arange(piece.max() + 1)
            while True:
                least = low[piece].min(axis=1)
                was = low.copy()
                np.minimum.at(low, piece, least[:, None])
                if (low == was).all():
                    break
            of = low[piece[:, 0]]
            out = np.abs(pos[tris][..., 0]) - FIN_CANT * pos[tris][..., 1]
            keep = np.array([out[of == o].mean() > FIN_MID for o in of])
            left = tris[keep]
            with open(path, "r+b") as f:
                f.seek(off)
                f.write(left.tobytes())
            acc["count"] = int(left.size)


def widen():
    """rig.py's UV atlas leaves some skin textures mostly empty: their islands sit in a strip a sixth to three fifths of
    the width (the wings' texels 3.5 cm across). Stretches each such texture's UVs across the width in both models
    (the same atlas) and its colour image with them, so the panel lines have texels to be drawn in."""
    span = {}
    for i, model in enumerate(MODELS):
        path = os.path.join(DIR, model)
        doc = json.load(open(path))
        names = [m["name"] for m in doc["materials"]]
        for b in doc["buffers"]:
            assert b["uri"].endswith(".bin")
        bins = {}
        for name, accs in _uvs(doc, names).items():
            views = []
            for a in accs:
                acc = doc["accessors"][a]
                bv = doc["bufferViews"][acc["bufferView"]]
                assert acc["componentType"] == 5126 and bv.get("byteStride", 8) == 8
                uri = doc["buffers"][bv["buffer"]]["uri"]
                buf = bins.setdefault(uri, bytearray(open(os.path.join(DIR, uri), "rb").read()))
                off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
                uv = np.frombuffer(buf, np.float32, acc["count"] * 2, off).reshape(-1, 2).copy()
                views.append((acc, buf, off, uv))
            if i == 0:
                u = np.concatenate([v[3][:, 0] for v in views])
                span[name] = (float(u.min()), float(u.max()))
            u0, u1 = span[name]
            if u1 - u0 > 0.7:
                continue
            for acc, buf, off, uv in views:
                uv[:, 0] = 0.004 + (uv[:, 0] - u0) / (u1 - u0) * 0.992
                buf[off:off + uv.nbytes] = uv.astype(np.float32).tobytes()
                if "min" in acc:
                    acc["min"][0], acc["max"][0] = float(uv[:, 0].min()), float(uv[:, 0].max())
        for uri, buf in bins.items():
            open(os.path.join(DIR, uri), "wb").write(buf)
        write(path, doc)
    for name, (u0, u1) in span.items():
        if u1 - u0 > 0.7:
            continue
        path = os.path.join(DIR, "textures", name + ".png")
        img = bpy.data.images.load(path)
        wid, hgt = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(hgt, wid, 4)
        x = (u0 + ((np.arange(wid) + 0.5) / wid - 0.004) / 0.992 * (u1 - u0)) * wid - 0.5
        x0 = np.clip(np.floor(x).astype(int), 0, wid - 1)
        f = np.clip(x - x0, 0, 1)[None, :, None]
        out = px[:, x0] * (1 - f) + px[:, np.minimum(x0 + 1, wid - 1)] * f
        save(out[..., :3], path, True)
        bpy.data.images.remove(img)
        print("surface.py: %s widened %.0f %% -> 99 %%" % (name, 100 * (u1 - u0)))


def prepare(gltf):
    """rig.py's output made ready for the maps, once."""
    widen()
    for model in MODELS:
        path = os.path.join(DIR, model)
        doc = json.load(open(path))
        for m in doc["materials"]:
            if m["name"] in LIGHT_STRIPS:  # the fins' formation strips: pale and unlit by day
                m["emissiveFactor"] = [0.0, 0.0, 0.0]
                m["pbrMetallicRoughness"]["baseColorFactor"] = list(STRIP_COLOUR)
            if not m["name"].startswith("skin_") or m["name"] == "skin_plain":
                continue
            for kind, key in (("_n", "normalTexture"), ("_mr", "metallicRoughnessTexture")):
                doc["images"].append({"mimeType": "image/png", "name": m["name"] + kind,
                                      "uri": "textures/%s%s.png" % (m["name"], kind)})
                doc["textures"].append({"sampler": 0, "source": len(doc["images"]) - 1})
                ref = {"index": len(doc["textures"]) - 1}
                if key == "normalTexture":
                    m[key] = ref
                else:
                    m["pbrMetallicRoughness"][key] = ref
            m["pbrMetallicRoughness"]["metallicFactor"] = 1.0
            m["pbrMetallicRoughness"]["roughnessFactor"] = 1.0
        cut_inner_strips(doc)
        write(path, doc)


def write(path, doc):
    with open(path, "w") as f:
        json.dump(doc, f, indent="\t", separators=(",", ":"), ensure_ascii=False)
        f.write("\n")


def materials():
    """The coating's sheen in both models, and its grey on the parts without a texture."""
    lin = [round(((c + 0.055) / 1.055) ** 2.4, 4) for c in COAT]
    for model in MODELS:
        path = os.path.join(DIR, model)
        doc = json.load(open(path))
        for m in doc["materials"]:
            if m["name"] in SAME_COAT:
                m["pbrMetallicRoughness"].update(baseColorFactor=[*lin, 1], metallicFactor=0, roughnessFactor=ROUGH)
            if m["name"] in MARKINGS + SAME_COAT or m["name"].startswith("skin_"):
                m.setdefault("extras", {})["specular"] = SPECULAR
            if m["name"] == NOT_REAL:
                m["alphaMode"] = "MASK"
                m["pbrMetallicRoughness"]["baseColorFactor"] = [0, 0, 0, 0]
        names = [m["name"] for m in doc["materials"]]
        for name, (colour, rough, parts) in GEAR.items():
            if name in names:
                continue
            doc["materials"].append({"name": name, "doubleSided": True, "extras": {"specular": 0.2},
                                     "pbrMetallicRoughness": {"baseColorFactor": list(colour), "metallicFactor": 0,
                                                              "roughnessFactor": rough}})
            names.append(name)
            for part, old in parts:
                for node in doc["nodes"]:
                    if node.get("name") == part and "mesh" in node:
                        for prim in doc["meshes"][node["mesh"]]["primitives"]:
                            if names[prim["material"]] == old:
                                prim["material"] = len(names) - 1
        write(path, doc)


def main():
    gltf = os.path.join(DIR, MODELS[0])
    doc = json.load(open(gltf))
    if not any("normalTexture" in m for m in doc["materials"] if m["name"].startswith("skin_")):
        prepare(gltf)
    materials()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=gltf)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 1
    sc.cycles.device = 'CPU'
    images = {}
    for mat in bpy.data.materials:
        if not mat.name.startswith("skin_") or mat.name == "skin_plain" or not mat.use_nodes:
            continue
        src = next(n.image for n in mat.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image)
        size = src.size[1]
        images[mat] = bpy.data.images.new("srf_" + mat.name, size * (2 if mat.name in WIDE else 1), size, alpha=True,
                                          float_buffer=True)
    objs = [o for o in sc.objects if o.type == 'MESH' and any(s.material in images for s in o.material_slots)]
    outward(objs)
    outer = outermost([o for o in objs if not o.name.startswith("Ldg") and not o.name.startswith("Wheels")])
    art = {}
    for name, s in sheets().items():
        c = s.raster(s.col, None)
        c[..., :3] *= c[..., 3:]
        maps = [s.raster(i, "#808080")[..., :1] - 128 / 255 + 0.5 for i in (s.hgt, s.gloss)]
        art[name] = s, np.dstack([c, *maps])
    # Every other material on those objects bakes into a scratch image.
    scratch = bpy.data.images.new("srf_scratch", 64, 64, float_buffer=True)
    for o in objs:
        for s in o.material_slots:
            if s.material and s.material not in images and s.material.use_nodes:
                nt = s.material.node_tree
                tex = nt.nodes.get("srf_tex") or nt.nodes.new("ShaderNodeTexImage")
                tex.name, tex.image = "srf_tex", scratch
                nt.nodes.active = tex
    for img in images.values():
        img.pixels.foreach_set(np.zeros(img.size[0] * img.size[1] * 4, dtype=np.float32))
    pos = bake(objs, images, "Position")
    nrm = bake(objs, images, "Normal")
    for mat in images:
        P, name = pos[mat], mat.name
        P[..., :3] = (P[..., :3] - 0.5) / ENC
        dp = np.linalg.norm(np.roll(P[..., :3], -1, 0) - P[..., :3], axis=-1)
        texel = float(np.median(dp[(P[..., 3] > 0) & (dp > 0) & (dp < 0.2)]))
        col, height, rough = surface(name, P, nrm[mat], art, outer)
        inside = (P[..., 3] > 0)[..., None]
        col = np.where(inside, col, np.array(COAT))
        nm = np.where(inside, normal_map(height, P, texel), np.array([0.5, 0.5, 1.0]))
        mr = np.where(inside, np.dstack([np.ones_like(rough), rough, np.zeros_like(rough)]),
                      np.array([1.0, ROUGH, 0.0]))
        if name in WIDE:  # the relief and the sheen need no more than the old width
            nm, mr = ((a[:, ::2] + a[:, 1::2]) / 2 for a in (nm, mr))
        tex_dir = os.path.join(DIR, "textures")
        save(col, os.path.join(tex_dir, name + ".png"), True)
        save(nm, os.path.join(tex_dir, name + "_n.png"), False)
        save(mr, os.path.join(tex_dir, name + "_mr.png"), False)
        print("surface.py: %s %dx%d, texel %.1f mm" % (name, col.shape[1], col.shape[0], texel * 1000))


main()
