# Re-encode every image of a glb as KTX2 / Basis Universal (KHR_texture_basisu) with mipmaps, using the `basisu` CLI
# (brew install basis_universal). Normal maps (images used as a material's normalTexture) get UASTC (high quality),
# the rest ETC1S unless `uastc_all`; occlusion / roughness / metallic maps are encoded as linear data. Godot 4.7's runtime GLTFDocument reads them (decoded to RGBA8 on load).
#
#   python3 tools/plane/glb_ktx2.py in.glb out.glb
#   python3 tools/plane/glb_ktx2.py --bc7 <image name> model.glb   # that one PNG as ready BC7 blocks, in place
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile


def read_glb(path):
    data = open(path, "rb").read()
    assert data[:4] == b"glTF"
    jlen = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + jlen])
    blen = struct.unpack_from("<I", data, 20 + jlen)[0]
    return doc, bytearray(data[28 + jlen:28 + jlen + blen])


def write_glb(path, doc, chunks):
    """chunks: [bytes per bufferView] -> one packed BIN, bufferViews rewritten in order."""
    blob = bytearray()
    for view, raw in zip(doc["bufferViews"], chunks):
        while len(blob) % 4:
            blob += b"\0"
        view["byteOffset"] = len(blob)
        view["byteLength"] = len(raw)
        view["buffer"] = 0
        blob += raw
    while len(blob) % 4:
        blob += b"\0"
    doc["buffers"] = [{"byteLength": len(blob)}]
    j = json.dumps(doc, separators=(",", ":")).encode()
    while len(j) % 4:
        j += b" "
    out = b"glTF" + struct.pack("<II", 2, 28 + len(j) + len(blob)) + struct.pack("<I", len(j)) + b"JSON" + j
    out += struct.pack("<I", len(blob)) + b"BIN\0" + bytes(blob)
    open(path, "wb").write(out)


def convert(src, dst, uastc_all=False, keep_mats=()):
    """keep_mats: material names whose base colour and emissive images stay PNG (Godot loads a KTX2 as BC1 of dark
    linear texels, a mid-grey face read speckled green, or uncompressed; a PNG is compressed from its sRGB texels at
    the parse, gltf.gd)."""
    if shutil.which("basisu") is None:
        raise SystemExit("basisu not found (brew install basis_universal)")
    doc, blob = read_glb(src)
    chunks = [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in doc["bufferViews"]]
    normal_imgs, linear_imgs, keep = set(), set(), set()
    for m in doc.get("materials", []):
        pbr = m.get("pbrMetallicRoughness", {})
        if m.get("name") in keep_mats and "baseColorTexture" in pbr:
            keep.add(doc["textures"][pbr["baseColorTexture"]["index"]]["source"])
            if "emissiveTexture" in m:
                keep.add(doc["textures"][m["emissiveTexture"]["index"]]["source"])
        for key, t in (("normal", m.get("normalTexture")), ("linear", m.get("occlusionTexture")),
                       ("linear", pbr.get("metallicRoughnessTexture"))):
            if t is not None:
                (normal_imgs if key == "normal" else linear_imgs).add(doc["textures"][t["index"]]["source"])
    tmp = tempfile.mkdtemp()
    for i, img in enumerate(doc.get("images", [])):
        ext = {"image/png": ".png", "image/jpeg": ".jpg"}.get(img.get("mimeType"))
        if ext is None or i in keep:
            continue
        raw = os.path.join(tmp, f"{i}{ext}")
        open(raw, "wb").write(chunks[img["bufferView"]])
        out = os.path.join(tmp, f"{i}.ktx2")
        mode = ["-uastc", "-uastc_rdo_l", "1.0"] if (uastc_all or i in normal_imgs) else ["-q", "255"]
        if i in normal_imgs:
            mode += ["-normal_map"]
        elif i in linear_imgs:
            mode += ["-linear"]
        subprocess.run(["basisu", "-ktx2", "-mipmap", *mode, raw, "-output_file", out], check=True,
                       stdout=subprocess.DEVNULL)
        chunks[img["bufferView"]] = open(out, "rb").read()
        img["mimeType"] = "image/ktx2"
        img.pop("name", None)
    for t in doc.get("textures", []):
        if "source" in t and t["source"] not in keep:
            t.setdefault("extensions", {})["KHR_texture_basisu"] = {"source": t.pop("source")}
    for key in ("extensionsUsed", "extensionsRequired"):
        doc[key] = sorted(set(doc.get(key, [])) | {"KHR_texture_basisu"})
    write_glb(dst, doc, chunks)
    shutil.rmtree(tmp)


def bc7(path, name, pack=False):
    """The PNG image `name` of a glb as a KTX2 of BC7 blocks: the game uses them as they are. Any other image of a
    cockpit becomes BC1 at the parse (gltf.gd), whose steps show as blotches on a dark smooth paint. `pack`: the
    blocks chosen to pack well and the file's levels packed with zstd (about a third of the size; the same in
    memory)."""
    doc, blob = read_glb(path)
    chunks = [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in doc["bufferViews"]]
    i, img = next((i, m) for i, m in enumerate(doc["images"]) if m.get("name") == name)
    assert img["mimeType"] == "image/png", img["mimeType"]
    with tempfile.TemporaryDirectory() as tmp:
        open(os.path.join(tmp, "i.png"), "wb").write(chunks[img["bufferView"]])
        rdo = ["-uastc_rdo_l", "0.75"] if pack else []
        for args in (["-ktx2", "-mipmap", "-uastc", "-uastc_level", "3", *rdo, "i.png", "-output_file", "i.ktx2"],
                     ["-unpack", "-format_only", "6", "i.ktx2"]):  # 6: BC7
            subprocess.run(["basisu", *args], cwd=tmp, check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
        name = next(f for f in os.listdir(tmp) if f.endswith(".dds") and "BC7" in f)
        dds = open(os.path.join(tmp, name), "rb").read()
    h, w = struct.unpack_from("<2I", dds, 12)
    levels, at = [], 148 if dds[84:88] == b"DX10" else 128
    for k in range(max(w, h).bit_length()):
        size = 16 * max((w >> k) + 3 >> 2, 1) * max((h >> k) + 3 >> 2, 1)
        levels.append(dds[at:at + size])
        at += size
    assert at == len(dds), (at, len(dds))
    # KTX2: its header, the levels' index, the format's descriptor, the levels from the smallest up. The blocks are
    # marked linear (VK_FORMAT_BC7_UNORM_BLOCK): the material reads them as sRGB.
    dfd = struct.pack("<3I12BI4B3I", 44, 0, 40 << 16 | 2, 134, 1, 1, 0, 3, 3, 0, 0, 16, 0, 0, 0, 0,
                      0, 0, 127, 0, 0, 0, 0xffffffff)
    start = 80 + 24 * len(levels)
    head = b"\xabKTX 20\xbb\r\n\x1a\n" + struct.pack("<13I2Q", 145, 1, w, h, 0, 0, 1, len(levels), 2 if pack else 0, start, len(dfd),
                                                         0, 0, 0, 0)
    index, body, start = [], b"", start + len(dfd)
    for raw in reversed(levels):
        out = subprocess.run(["zstd", "-19", "-c"], input=raw, stdout=subprocess.PIPE, check=True).stdout if pack else raw
        body += b"" if pack else b"\0" * (-(start + len(body)) % 16)
        index.insert(0, struct.pack("<3Q", start + len(body), len(out), len(raw)))
        body += out
    chunks[img["bufferView"]] = head + b"".join(index) + dfd + body
    img["mimeType"] = "image/ktx2"
    for t in doc["textures"]:
        if t.get("source") == i:
            t["extensions"] = {"KHR_texture_basisu": {"source": t.pop("source")}}
    for key in ("extensionsUsed", "extensionsRequired"):  # Godot reads a KTX2 image only when the file names it
        doc[key] = sorted(set(doc.get(key, [])) | {"KHR_texture_basisu"})
    write_glb(path, doc, chunks)


def extras(path, names, **values):
    """Adds `values` to the extras of the materials `names` of a glb, in place (gltf.gd reads specular and wear)."""
    doc, blob = read_glb(path)
    for m in doc["materials"]:
        if m.get("name") in names:
            m.setdefault("extras", {}).update(values)
    write_glb(path, doc, [bytes(blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
                          for v in doc["bufferViews"]])


if __name__ == "__main__":
    if sys.argv[1] == "--bc7":
        bc7(sys.argv[3], sys.argv[2])
    else:
        convert(sys.argv[1], sys.argv[2])
