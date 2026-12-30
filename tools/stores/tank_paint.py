# The F-16's wing tanks' own paint (shared/extra/models/stores/f16ftk600.glb, f16ftk370.glb, in place): the tank unrolled
# round its length, on it what photographs of the F-16I's tanks show (shared/extra/models/f16/SOURCES.md: 421, 851,
# 893): the welded joints, the two round covers on each side with their bolts, the red and white filler ring on top,
# short dark strokes, the mark 1A on the nose, dust drawn aft. Run after tools/stores/build.gd builds a tank.
#   python3 tools/stores/tank_paint.py shared/extra/models/stores/f16ftk600.glb [more.glb]
# (needs numpy, rsvg-convert, magick)
import json
import math
import os
import subprocess
import sys
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "../f16"), os.path.join(HERE, "../plane")]
from glb_ktx2 import read_glb, write_glb  # noqa: E402
from sufa_paint import GREY, RED, Sheet  # noqa: E402

W, H = 2048, 1024


def draw(length, round_m):
    """The unrolled tank, the nose left, its top in the middle: u along (m from the nose), v round it (m from the
    top). Returns [H, W, 3], 0..1."""
    s = Sheet(W / length, 0, length, -round_m / 2, round_m / 2)
    for u in (0.135, 0.40, 0.72):
        s.line([(length * u, -round_m / 2), (length * u, round_m / 2)], 0.42, width=0.006)
        s.screws([(length * u + 0.03, -round_m / 2), (length * u + 0.03, round_m / 2)], 0.05, 0.004, a=0.22)
    s.dot((length * 0.33, 0), 0.085, (0.78, 0.78, 0.77))
    s.ring(length * 0.33, 0, 0.068, 0.068, 0.032, RED, 0.95, "0.045 0.026")
    s.dot((length * 0.33, 0), 0.040, (0.55, 0.13, 0.12))
    for d in (-1, 1):
        for u, v in ((0.375, 0.47), (0.445, 0.37), (0.70, 0.40)):
            u, v = length * u, d * v
            s.ring(u, v, 0.10, 0.10, 0.004, (0.16, 0.17, 0.18), 0.45)
            for i in range(20):
                a = 2 * math.pi * i / 20
                s.dot((u + 0.085 * math.cos(a), v + 0.085 * math.sin(a)), 0.0065, (0.13, 0.13, 0.14), 0.7)
        s.fill(s.rrect(length * 0.445, d * 0.62, 0.05, 0.045, 0.01), (0.16, 0.16, 0.17), 0.85)
        for u in (0.55, 0.665):
            s.fill([(length * u, d * 0.50), (length * u + 0.016, d * 0.50), (length * u + 0.045, d * 0.72),
                    (length * u + 0.029, d * 0.72)], (0.13, 0.12, 0.12), 0.85)
        s.text(length * 0.235, d * 0.20 - 0.04, 0.085, ["1A"], (0.09, 0.09, 0.10), 0.9, 0 if d < 0 else 180,
               anchor="middle")
    c = s.raster(s.col, None)
    rng = np.random.default_rng(7)

    def noise(nu, nv):
        """Smooth noise that meets itself round the tank."""
        g = rng.random((nv, nu + 1)) - 0.5
        g = np.concatenate([g, g[:1]])
        y, x = np.linspace(0, nv, c.shape[0], endpoint=False), np.linspace(0, nu, c.shape[1], endpoint=False)
        i, j = y.astype(int), x.astype(int)
        fy, fx = (y - i)[:, None], (x - j)[None]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a, b = g[i][:, j], g[i][:, j + 1]
        e, f = g[i + 1][:, j], g[i + 1][:, j + 1]
        return (a * (1 - fx) + b * fx) * (1 - fy) + (e * (1 - fx) + f * fx) * fy

    tone = 1 + 0.07 * noise(9, 4) + 0.06 * noise(7, 70) + 0.03 * noise(120, 50)
    under = np.abs(np.linspace(-1, 1, c.shape[0]))[:, None]  # oil and dust along the underside
    tone = tone - 0.14 * np.clip((under - 0.72) / 0.28, 0, 1) ** 1.5 * (1 + 1.5 * noise(10, 60))
    out = np.array(GREY) * tone[..., None]
    return out * (1 - c[..., 3:]) + c[..., :3] * c[..., 3:]


def accessor(doc, blob, i):
    a = doc["accessors"][i]
    v = doc["bufferViews"][a["bufferView"]]
    t = {5126: np.float32, 5123: np.uint16, 5125: np.uint32}[a["componentType"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    return np.frombuffer(bytes(blob), t, a["count"] * n, at).reshape(a["count"], n)


def main(path):
    doc, blob = read_glb(path)
    (prim,) = doc["meshes"][0]["primitives"]
    pos, nor = (accessor(doc, blob, prim["attributes"][k]) for k in ("POSITION", "NORMAL"))
    idx = accessor(doc, blob, prim["indices"]).ravel()
    pos, nor = pos[idx], nor[idx]
    z0, length = pos[:, 2].min(), np.ptp(pos[:, 2])
    mid = (pos.max(axis=0) + pos.min(axis=0)) / 2
    turn = np.arctan2(mid[0] - pos[:, 0], pos[:, 1] - mid[1]) / (2 * math.pi) + 0.5  # the top at 0.5
    t = turn.reshape(-1, 3)
    t[np.ptp(t, axis=1) > 0.5] += np.where(t[np.ptp(t, axis=1) > 0.5] < 0.5, 1, 0)  # across the joint underneath
    uv = np.column_stack([(pos[:, 2] - z0) / length, t.ravel()]).astype(np.float32)
    flat = nor.astype(np.float32)
    corner, first, back = np.unique(np.column_stack([pos, flat, uv]).round(5), axis=0, return_index=True,
                                    return_inverse=True)
    pos, nor, uv, back = pos[first], flat[first], uv[first], back.ravel().astype(np.uint16)
    img = draw(length, math.pi * np.ptp(pos[:, 0]))
    with tempfile.TemporaryDirectory() as d:
        png = os.path.join(d, "t.png")
        raw = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
        subprocess.run(["magick", "-size", "%dx%d" % raw.shape[1::-1], "-depth", "8", "rgb:-", "-resize",
                        "%dx%d!" % (W, H), "PNG24:" + png], input=raw.tobytes(), check=True)
        chunks = [pos.tobytes(), nor.tobytes(), uv.tobytes(), back.tobytes(), open(png, "rb").read()]
    view = lambda i, **k: {"bufferView": i, **k}
    doc["accessors"] = [
        view(0, componentType=5126, count=len(pos), type="VEC3", min=pos.min(axis=0).tolist(),
             max=pos.max(axis=0).tolist()),
        view(1, componentType=5126, count=len(pos), type="VEC3"),
        view(2, componentType=5126, count=len(pos), type="VEC2"),
        view(3, componentType=5123, count=len(back), type="SCALAR"),
    ]
    doc["bufferViews"] = [{} for _ in chunks]
    doc["images"] = [{"bufferView": 4, "mimeType": "image/png", "name": "tank_albedo"}]
    prim["attributes"], prim["indices"] = {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, 3
    doc["materials"][0]["pbrMetallicRoughness"].update(baseColorFactor=[1, 1, 1, 1], roughnessFactor=0.5)
    write_glb(path, doc, chunks)
    print(path, len(pos), "vertices", len(back) // 3, "triangles", os.path.getsize(path), "bytes", json.dumps(
        doc["accessors"][0]["min"]))


if __name__ == "__main__":
    for f in sys.argv[1:]:
        main(f)
