#!/usr/bin/env python3
"""The contact shade of a detailed aircraft model, one byte per vertex (shared/util/real_look.gd; docs/rendering.md
section 1.11): how much of the sky's and the ground's light reaches it past the model's own parts within REACH m. Skin
drawn from both sides takes its more open side's: in some models half of it is wound inside out.

  blender -b --python-exit-code 1 --python tools/bake_ao.py -- <model.glb> [<model.glb> ...]

Writes shared/extra/models/ao/<model>.ao: per glTF mesh and primitive, in the file's order, the vertex count (u32, little
endian) and the bytes (255: open). A primitive whose vertices Godot makes new (a normal map without
tangents, vertices no triangle uses) has one byte per triangle corner instead. The game checks the counts: a changed
model needs a new bake.
"""

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

RAYS = 96
REACH = 2.0
OUT = Path(__file__).resolve().parent.parent / "shared/extra/models/ao"
SKIP = ("canopy_glass", "glass", "pilot", "helmet")  # lets the light through, or moves
DTYPE = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    data = path.read_bytes()
    if data[:4] == b"glTF":
        n = struct.unpack("<I", data[12:16])[0]
        return json.loads(data[20 : 20 + n]), [data[20 + n + 8 :]]
    doc = json.loads(data)
    return doc, [(path.parent / b["uri"]).read_bytes() for b in doc["buffers"]]


def accessor(doc, bufs, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    dt = np.dtype(DTYPE[a["componentType"]])
    w = WIDTH[a["type"]]
    step = v.get("byteStride", dt.itemsize * w)
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    raw = np.frombuffer(bufs[v["buffer"]], np.uint8, step * (a["count"] - 1) + dt.itemsize * w, at)
    rows = np.lib.stride_tricks.as_strided(raw, (a["count"], dt.itemsize * w), (step, 1))
    out = rows.copy().view(dt).reshape(a["count"], w)
    if a.get("normalized"):
        out = out / np.iinfo(dt).max
    return out


def local(node):
    if "matrix" in node:
        return Matrix(np.array(node["matrix"]).reshape(4, 4).T.tolist())
    t = Matrix.Translation(node.get("translation", (0, 0, 0)))
    x, y, z, w = node.get("rotation", (0, 0, 0, 1))
    s = Matrix.Diagonal((*node.get("scale", (1, 1, 1)), 1))
    return t @ Quaternion((w, x, y, z)).to_matrix().to_4x4() @ s


def bake(path):
    doc, bufs = read(path)
    placed = {}  # mesh -> its place in the model

    def walk(i, xf):
        node = doc["nodes"][i]
        xf = xf @ local(node)
        if "mesh" in node:
            placed.setdefault(node["mesh"], xf)
        for c in node.get("children", []):
            walk(c, xf)

    for r in doc["scenes"][doc.get("scene", 0)]["nodes"]:
        walk(r, Matrix())
    verts, tris, prims = [], [], []
    for mi, mesh in enumerate(doc["meshes"]):
        xf = np.array(placed.get(mi, Matrix()))
        for p in mesh["primitives"]:
            pos = accessor(doc, bufs, p["attributes"]["POSITION"]).astype(float) @ xf[:3, :3].T + xf[:3, 3]
            nor = accessor(doc, bufs, p["attributes"]["NORMAL"]).astype(float) @ np.linalg.inv(xf[:3, :3])
            nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
            idx = accessor(doc, bufs, p["indices"]).reshape(-1, 3) if "indices" in p else None
            mat = doc["materials"][p["material"]] if "material" in p else {}
            name = mat.get("name", "")
            seen = mi in placed and idx is not None
            if seen and not any(s in name.lower() for s in SKIP):
                base = len(verts)
                verts.extend(pos.tolist())
                tris.extend((idx.astype(int) + base).tolist())
            normal_map = "normalTexture" in mat
            corners = (normal_map and "TANGENT" not in p["attributes"]) or (idx is not None and idx.size < len(pos))
            prims.append((pos, nor, idx, seen, corners, (1, -1) if mat.get("doubleSided") else (1,)))
    tree = BVHTree.FromPolygons(verts, tris)
    # Cosine-weighted directions round +Z, a spiral.
    k = (np.arange(RAYS) + 0.5) / RAYS
    phi = np.arange(RAYS) * math.pi * (3 - math.sqrt(5))
    dirs = np.stack([np.sqrt(k) * np.cos(phi), np.sqrt(k) * np.sin(phi), np.sqrt(1 - k)], 1)

    def open_share(at, n):
        t = np.cross(n, (0, 1, 0) if abs(n[1]) < 0.9 else (1, 0, 0))
        t /= np.linalg.norm(t)
        at = Vector(at + n * 0.004)
        blocked = 0.0
        for d in dirs @ np.stack([t, np.cross(n, t), n]):
            hit = tree.ray_cast(at, Vector(d), REACH)
            if hit[0] is not None:
                blocked += 1.0 - (hit[3] / REACH) ** 2
        return 1.0 - blocked / RAYS

    out = bytearray()
    mean = []
    for pos, nor, idx, seen, corners, sides in prims:
        ao = np.ones(len(pos))
        cache, ids = {}, {}
        same = np.zeros(len(pos), int)  # one number for a vertex and its twins over a texture seam
        for i in range(len(pos) if seen else 0):
            key = (*np.round(pos[i], 4), *np.round(nor[i], 2))
            if key not in cache:
                cache[key] = max(open_share(pos[i], nor[i] * side) for side in sides)
            ao[i] = cache[key]
            same[i] = ids.setdefault(key, len(ids))
        if seen:
            # A vertex buried in another part takes its triangles' open corners' mean, or its dark smears over them.
            buried = ao < 0.12
            total, count = np.zeros(len(pos)), np.zeros(len(pos))
            for a in range(3):
                for b in range(3):
                    ok = ~buried[idx[:, b]]
                    np.add.at(total, same[idx[ok, a]], ao[idx[ok, b]])
                    np.add.at(count, same[idx[ok, a]], 1)
            fix = buried & (count[same] > 0)
            ao[fix] = total[same][fix] / count[same][fix]
            ao[buried & ~fix] = 0.5  # every corner buried (a pylon from the intake into its pod): half shade
            mean.append(ao.mean())
        if corners:
            ao = ao[idx[:, [0, 2, 1]].reshape(-1)]  # Godot turns each triangle round
        out += struct.pack("<I", len(ao)) + np.round(ao * 255).astype(np.uint8).tobytes()
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / (path.stem + ".ao")).write_bytes(out)
    print(f"{path.stem}: {len(verts)} vertices, {len(out)} bytes, mean {np.mean(mean):.2f}")


for name in sys.argv[sys.argv.index("--") + 1 :]:
    bake(Path(name))
