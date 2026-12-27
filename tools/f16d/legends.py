#!/usr/bin/env python3
"""The F-16 cockpit's lamp legends, sharp: shared/extra/models/cockpit3d/f16_legends.webp and f16_legends.json.

FlightGear paints them on its panel sheets at 2.5 px a millimetre. This script draws the same words again as type, K
times finer, each line fitted to the painted line's own box and in its colour, over the sheet with the old letters
filled in from around them; what is no word (the bars, the AoA indexer's marks, the UNKNOWN button's ship) keeps its
outline, its edge made crisp. The tiles, one for each lamp part of the model, are packed in one image; Modern IAF puts it
on those parts (cockpit3d.gd _sharp_legends), and the 1998 game's 3D cockpit keeps the sheets.

  python3 -I tools/f16d/legends.py            the image and its table from ~/.cache/fg-f16 and f16.glb
  python3 -I tools/f16d/legends.py <dir>      also <dir>/old.png and new.png, the tiles before and after

Run it after a build of f16.glb and tools/f16d/split_control.py's parts. Needs numpy, ImageMagick and the fonts below
(Noto Sans and Liberation Sans, both SIL OFL 1.1)."""
import json
import os
import struct
import subprocess
import sys

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../..")
MODEL = os.path.join(ROOT, "shared/extra/models/cockpit3d/f16.glb")
OUT = os.path.join(ROOT, "shared/extra/models/cockpit3d/f16_legends")
TEXTURES = os.path.expanduser("~/.cache/fg-f16/Models/Cockpit/Textures")
K = 4  # tile pixels to a sheet pixel: 10 px/mm
PAD = 4  # the edge repeated round a tile, for its mip levels
WIDTH = 1024
PAINT_FLOOR = 0.06  # cockpit3d.py's lift_paint, as the model's sheets
LIBERATION = ["/usr/share/fonts/liberation/LiberationSans-Bold.ttf"]
NOTO = [f"/usr/share/fonts/noto/NotoSans-{w}.ttf" for w in ("ExtraCondensedBold", "CondensedBold", "Bold")]
INSTR = "instruments.png"
AUX = "panels-MLU-left_right-aux-consoles.png"
LEFT = "panels-MLU-left_console.png"
B50 = "panels-B50-left_console.png"
TWP = "Block-panels/blck50-panels1.png"
SHAPE = None  # a line that is no word

CAUTION = {
    "flt_cont_sys": ["FLT CONT", "SYS"], "fwd_fuel_low": ["FWD", "FUEL LOW"], "avionics": ["AVIONICS"],
    "anti_skid": ["ANTI", "SKID"], "adc": ["ADC"], "aft_fuel_low": ["AFT", "FUEL LOW"],
    "aft_not_engaged": ["ATF NOT", "ENGAGED"], "hook": ["HOOK"], "le_flaps": ["LE", "FLAPS"],
    "overheat": ["OVERHEAT"], "radar_alt": ["RADAR", "ALT"], "nws_fail": ["NWS", "FAIL"], "c_adc": ["C ADC"],
    "eec": ["EEC"], "equip_hot": ["EQUIP", "HOT"], "cabin_press": ["CABIN", "PRESS"], "elec_sys": ["ELEC", "SYS"],
    "buc": ["BUC"], "iff": ["IFF"], "oxy_low": ["OXY", "LOW"], "inlet_icing": ["INLET", "ICING"],
    "fuel_oil_hot": ["FUEL OIL", "HOT"], "ecm": ["ECM"], "nuclear": ["NUCLEAR"], "engine_fault": ["ENGINE", "FAULT"],
    "seat_not_armed": ["SEAT NOT", "ARMED"], "stores_config": ["STORES", "CONFIG"], "probe_heat": ["PROBE HEAT"],
    "sec": ["SEC"]}

# Each region: the sheet, its parts (one area of the sheet), the quarter turns clockwise that set its words upright,
# and its cells (x0, y0, x1, y1 in sheet pixels as upright from the region's corner, None all of it; the lines).
REGIONS = []


def region(sheet, nodes, lines, turn=0, fonts=NOTO, lit=None):
    cells = lines if isinstance(lines[0], tuple) else [(None, lines)]
    REGIONS.append({"sheet": sheet, "nodes": nodes, "cells": cells, "turn": turn, "fonts": fonts, "lit": lit})


for key, words in CAUTION.items():
    region(AUX, [f"lamp_caution_{key}_0"], words, 1, LIBERATION)
    region(AUX, [f"lamp_caution_{key}_unlit_0"], words, 0, LIBERATION)
for i in range(3):
    region(AUX, [f"lamp_caution_blank_{i}"], [SHAPE], 1)
    region(AUX, [f"lamp_caution_blank_unlit_{i}"], [SHAPE])
for name, words in {
        "eng_fire": ["ENG FIRE"], "engine": ["ENGINE"], "flcs": ["FLCS"], "dbu_on": ["DBU ON"], "canopy": ["CANOPY"],
        "tf_fail": ["TF-FAIL"], "eyebrow_blank": [SHAPE]}.items():
    region(INSTR, [f"lamp_{name}_0"], [((1, 2, 34, 16), words)])
for i in (1, 2):
    region(INSTR, [f"lamp_eyebrow_blank_{i}"], [((0, 2, 35, 16), [SHAPE])])
region(INSTR, ["lamp_hyd_oil_press_0"], [((0, 2, 36, 17), ["HYD/OIL"]), ((0, 19, 36, 34), ["PRESS"])])
region(INSTR, ["lamp_to_ldg_config_0"], [((0, 2, 36, 17), ["TO/LDG"]), ((0, 19, 36, 34), ["CONFIG"])])
region(INSTR, ["lamp_ar_rdy_0"], ["RDY"])
region(INSTR, ["lamp_ar_nws_0"], [((3, 0, 23, 13), ["AR"]), ((2, 12, 24, 15), [SHAPE]), ((2, 15, 24, 27), ["NWS"])])
region(INSTR, ["lamp_ar_disc_0"], ["DISC"])
for name in ("fast", "on_speed", "slow"):
    region(INSTR, [f"lamp_aoa_{name}_0"], [((3, 2, 30, 31), [SHAPE])])
region(INSTR, ["lamp_master_caution_0"], ["MASTER", "CAUTION", "PRESS TO RESET"], 0, LIBERATION)
region(INSTR, ["master_reset"], ["MASTER", "CAUTION", "PRESS TO RESET"], 0, LIBERATION)
region(INSTR, ["f-ack"], [((3, 8, 30, 24), ["F-ACK"])])
region(INSTR, ["EYEBROW_LEFT_iff"], [((3, 4, 30, 17), ["IFF"]), ((3, 17, 30, 29), ["IDENT"])])
region(INSTR, ["EYEBROW_UNLIT_RIGHT"], [
    ((3, 3, 39, 20), ["ENG FIRE"]), ((3, 24, 39, 41), ["ENGINE"]), ((44, 3, 80, 21), ["HYD/OIL"]), ((44, 23, 80, 41), ["PRESS"]),
    ((85, 3, 121, 20), ["FLCS"]), ((85, 24, 121, 41), ["DBU ON"]), ((126, 3, 162, 21), ["TO/LDG"]),
    ((126, 23, 162, 41), ["CONFIG"]),
    ((167, 3, 203, 20), ["CANOPY"]), ((167, 24, 203, 41), [SHAPE])])
region(INSTR, ["EYEBROW_UNLIT_LEFT"], [
    ((3, 5, 39, 18), ["TF-FAIL"]), ((44, 3, 80, 20), [SHAPE]), ((44, 24, 80, 41), [SHAPE])])
for name, words in {"flcs_pmg": "FLCS PMG", "main_gen": "MAIN GEN", "stby_gen": "STBY GEN", "epu_gen": "EPU GEN",
                    "epu_pmg": "EPU PMG", "to_flcs": "TO FLCS", "flcs_rly": "FLCS RLY", "epu_hydrazine": "HYDRAZN",
                    "epu_air": "AIR"}.items():
    region(LEFT, [f"lamp_{name}_0"], [words])
region(LEFT, [f"lamp_flcs_fail_{i}" for i in range(4)], ["FAIL"])
region(LEFT, ["lamp_flcs_pwr_0"], ["quarters", "C", "A", "D", "B"])
for i, letter in {1: "P", 2: "R", 3: "Y"}.items():
    region(LEFT, [f"lamp_stby_gains_{i}"], [letter], 1)
region(LEFT, ["lamp_ecm_panel_0"], ["ADV"], 1)
region(LEFT, ["lamp_ecm_panel_9"], ["MAL"], 1)
region(B50, ["lamp_flcs_bit_run_0"], ["RUN"], 1)
region(B50, ["lamp_flcs_bit_fail_0"], ["FAIL"], 1)
region(AUX, ["lamp_ecm_enbl_0"], [((2, 7, 24, 18), ["ENBL"])], 3)
region(AUX, ["lamp_ecm_enbl_unlit_0"], [((2, 7, 24, 18), ["ENBL"])], 3)
region(AUX, ["stby-off"], [((4, 4, 37, 17), ["STBY"])], 3, lit=(0.175, -0.0019))
region(AUX, ["active-off"], [((4, 4, 37, 17), ["ACTIVE"])], 3, lit=(0.1741, -0.0019))
region(TWP, ["lamp_twd_handoff_0"], [
    ((0, 14, 38, 26), ["HANDOFF"]), ((14, 26, 24, 37), ["H"]), ((0, 26, 8, 38), [SHAPE]), ((31, 26, 38, 38), [SHAPE])])
region(TWP, ["lamp_rwr_launch_0"], [
    ((3, 2, 38, 13), ["MISSILE"]), ((3, 13, 38, 24), ["LAUNCH"]), ((3, 24, 38, 35), ["LAUNCH"])])
region(TWP, ["pri"], [((1, 2, 39, 13), ["PRIORITY"]), ((1, 13, 39, 24), ["MODE"]), ((1, 24, 39, 35), ["OPEN"])])
region(TWP, ["unk"], [
    ((10, 3, 30, 14), ["U"]), ((5, 14, 34, 23), [SHAPE]), ((1, 25, 39, 36), ["UNKNOWN"]), ((1, 22, 10, 25), [SHAPE]),
    ((31, 22, 39, 25), [SHAPE]), ((1, 36, 10, 39), [SHAPE]), ((31, 36, 39, 39), [SHAPE])])
region(TWP, ["lamp_twd_test_0"], [
    ((10, 3, 30, 14), ["ON"]), ((2, 14, 39, 25), ["SYS TEST"]), ((2, 25, 39, 36), ["SYS TEST"])])
region(TWP, ["sep"], [((2, 3, 38, 14), ["TGT SEP"]), ((15, 14, 28, 25), ["T"]), ((2, 25, 38, 36), ["TGT SEP"])])


def magick(args, data=None):
    return subprocess.run(["magick", *args], input=data, stdout=subprocess.PIPE, check=True).stdout


def load(path):
    w, h = map(int, magick(["identify", "-format", "%w %h", path]).split())
    return np.frombuffer(magick([path, "-alpha", "off", "-depth", "8", "rgb:-"]), np.uint8).reshape(h, w, 3) / 255.0


def to8(img):
    return (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8).tobytes()


def save(img, path, *args):
    h, w = img.shape[:2]
    magick(["-size", f"{w}x{h}", "-depth", "8", "rgb:-", *args, path], to8(img))


def bigger(img):
    h, w = img.shape[:2]
    raw = magick(["-size", f"{w}x{h}", "-depth", "8", "rgb:-", "-filter", "Mitchell", "-resize",
                  f"{w * K}x{h * K}!", "-depth", "8", "rgb:-"], to8(img))
    return np.frombuffer(raw, np.uint8).reshape(h * K, w * K, 3) / 255.0


def word(text, fonts, w, h):
    """`text`'s coverage in a w x h box, in the font whose own shape is nearest the box's."""
    best = None
    for font in fonts:
        size = magick(["-background", "black", "-fill", "white", "-font", font, "-pointsize", "200", f"label:{text}",
                       "-trim", "-format", "%w %h", "info:"]).split()
        off = abs(np.log(int(size[0]) / int(size[1]) / (w / h)))
        if best is None or off < best[0]:
            best = (off, font)
    raw = magick(["-background", "black", "-fill", "white", "-font", best[1], "-pointsize", "200", f"label:{text}",
                  "-trim", "+repage", "-resize", f"{w}x{h}!", "-depth", "8", "gray:-"])
    return np.frombuffer(raw, np.uint8).reshape(h, w) / 255.0


def runs(on):
    e = np.flatnonzero(np.diff(np.r_[0, on.astype(int), 0]))
    return list(zip(e[::2], e[1::2]))


def lines_of(on, count):
    """The rows of `count` painted lines in `on` (the inked pixels): the longest run of inked rows, gaps within a
    legend closed, cut where the ink is least near each line's share of it."""
    many = on.sum(1)
    inked = many >= 2
    for a, b in runs(~inked):
        if a > 0 and b < len(inked) and b - a <= 3 * K:
            inked[a:b] = True
    a, b = max(runs(inked), key=lambda r: many[r[0]:r[1]].sum())
    cuts, share = [a], (b - a) / count
    for i in range(1, count):
        near = np.arange(int(a + (i - 0.2) * share), int(a + (i + 0.2) * share) + 1)
        least = near[many[near] == many[near].min()]
        cuts.append(int(least[len(least) // 2]))
    return list(zip(cuts, cuts[1:] + [b]))


def spread(mask, n):
    for _ in range(n):
        m = np.pad(mask, 1)
        mask = m[1:-1, 1:-1] | m[:-2, 1:-1] | m[2:, 1:-1] | m[1:-1, :-2] | m[1:-1, 2:]
    return mask


def fill(img, mask):
    """`img` with its `mask`ed pixels a smooth surface from the ones around them."""
    out = img.copy()
    out[mask] = np.median(img[~mask], 0)
    for _ in range(400):
        p = np.pad(out, ((1, 1), (1, 1), (0, 0)), "edge")
        out[mask] = ((p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:]) / 4)[mask]
    return out


def redraw(img, cells, fonts):
    """`img` (upright, sheet pixels) K times larger, and the same with its legends drawn again."""
    large = bigger(img)
    h, w = img.shape[:2]
    if cells[0][1][0] == "quarters":
        x, y = w // 2, h // 2
        cells = [((a + 6, b + 6, a + x - 5, b + y - 5), [c]) for c, (a, b)
                 in zip(cells[0][1][1:], ((0, 0), (x, 0), (0, y), (x, y)))]
    mask = np.zeros((h, w), bool)
    marks = []
    for box, words in cells:
        x0, y0, x1, y1 = box or (3, 3, w - 3, h - 3)
        part = large[y0 * K:y1 * K, x0 * K:x1 * K]
        flat = part.reshape(-1, 3)
        light = flat.sum(1)
        ground = np.median(flat[light <= np.percentile(light, 40)], 0)  # the words are the lighter part of any legend
        ink = (part - ground).max(2)
        lines = lines_of(ink > 0.5 * np.percentile(ink, 99), len(words))
        if len(lines) == 2:  # one height for both, the painted ones touch
            (a, _), (_, b) = lines
            tall = (b - a) // 2 - 1
            lines = [(a, a + tall), (b - tall, b)]
        for text, (a, b) in zip(words, lines):
            row = ink[a:b]
            top = np.percentile(row, 99)
            on = row > 0.5 * top
            cols, tall = np.flatnonzero(on.sum(0) > 2), np.flatnonzero(on.sum(1) > 2)
            u0, u1, v0, v1 = cols[0], cols[-1] + 1, a + tall[0], a + tall[-1] + 1
            colour = np.median(part[a:b][row > 0.85 * top], 0)
            if text is SHAPE:
                cover = np.clip((ink[v0:v1, u0:u1] / top - 0.5) * 3 + 0.5, 0, 1)
            else:
                cover = word(text, fonts, u1 - u0, v1 - v0)
            marks.append((y0 * K + v0, x0 * K + u0, cover, colour))
            r = slice(y0 + a // K, y0 + -(-b // K)), slice(x0, x1)
            mask[r] |= (img[r] - ground).max(2) > 0.3 * top
    # The one-pixel margin beside a word is no ground to fill it from: a neighbouring label's white can stand there.
    inner = np.pad(img[1:-1, 1:-1], ((1, 1), (1, 1), (0, 0)), "edge")
    out = bigger(fill(np.where(spread(mask, 2)[..., None], inner, img), spread(mask, 1)))
    for y, x, cover, colour in marks:
        at = slice(y, y + cover.shape[0]), slice(x, x + cover.shape[1])
        out[at] += (colour - out[at]) * cover[..., None]
    return large, out


def lift(img):
    """The sheets' colours as f16.glb's KTX2 sheets hold them: cockpit3d.py's lift_paint, its linear light written as
    it is (cockpit3d.gd _materials turns the Barak's sheet into the same)."""
    lin = np.where(img <= 0.04045, img / 12.92, ((img + 0.055) / 1.055) ** 2.4)
    return PAINT_FLOOR + (1 - PAINT_FLOOR) * lin


def part_uvs():
    """{part: its UV box [u0, v0, u1, v1]} in the model."""
    raw = open(MODEL, "rb").read()
    n = struct.unpack_from("<I", raw, 12)[0]
    gl, data, out = json.loads(raw[20:20 + n]), raw[28 + n:], {}
    for node in gl["nodes"]:
        for p in gl["meshes"][node["mesh"]]["primitives"] if "mesh" in node else []:
            if "TEXCOORD_0" in p["attributes"]:
                a = gl["accessors"][p["attributes"]["TEXCOORD_0"]]
                v = gl["bufferViews"][a["bufferView"]]
                uv = np.frombuffer(data, np.float32, a["count"] * 2, v.get("byteOffset", 0) + a.get("byteOffset", 0))
                uv = uv.reshape(-1, 2).astype(float)
                box = out.get(node["name"], [np.inf, np.inf, -np.inf, -np.inf])
                out[node["name"]] = [*np.minimum(box[:2], uv.min(0)), *np.maximum(box[2:], uv.max(0))]
    return out


def main():
    uvs, sheets, tiles = part_uvs(), {}, []
    for r in REGIONS:
        if r["sheet"] not in sheets:
            sheets[r["sheet"]] = load(os.path.join(TEXTURES, r["sheet"]))
        sheet = sheets[r["sheet"]]
        size = np.array([sheet.shape[1], sheet.shape[0]])
        boxes = {n: np.array(uvs[n]) for n in r["nodes"]}
        on = {n: (b - np.tile(np.floor((b[:2] + b[2:]) / 2), 2)) * np.tile(size, 2) for n, b in boxes.items()}
        for shift in [(0.0, 0.0)] + ([r["lit"]] if r["lit"] else []):
            d = np.tile(np.array(shift) * size, 2)
            x0, y0 = np.floor(np.min([b[:2] for b in on.values()], 0) + d[:2] + 0.01).astype(int) - 1
            x1, y1 = np.ceil(np.max([b[2:] for b in on.values()], 0) + d[2:] - 0.01).astype(int) + 1
            img = np.rot90(sheet[y0:y1, x0:x1], -r["turn"])
            cells = [(box and tuple(i + 1 for i in box), words) for box, words in r["cells"]]
            old, new = (np.rot90(i, r["turn"]) for i in redraw(img, cells, r["fonts"]))
            for n, b in on.items():
                a = (b + d - [x0, y0, x0, y0]) * K  # the part's own box in the region, tile pixels
                c = np.r_[np.floor(a[:2]), np.ceil(a[2:])].astype(int)
                cut = slice(c[1], c[3]), slice(c[0], c[2])
                tiles.append({"node": n, "lit": shift != (0.0, 0.0), "uv": boxes[n],
                              "in": a - np.tile(c[:2], 2), "old": lift(old[cut]), "new": lift(new[cut])})
    # Packed in rows, the tallest first.
    x = y = high = 0
    for t in sorted(tiles, key=lambda t: -t["new"].shape[0]):
        h, w = t["new"].shape[0] + 2 * PAD, t["new"].shape[1] + 2 * PAD
        if x + w > WIDTH:
            x, y, high = 0, y + high, 0
        t["at"], x, high = (x + PAD, y + PAD), x + w, max(high, h)
    height = -(-(y + high) // 4) * 4
    for key in ("old", "new"):
        image = np.zeros((height, WIDTH, 3))
        for t in tiles:
            (x, y), (h, w) = t["at"], t[key].shape[:2]
            image[y - PAD:y + h + PAD, x - PAD:x + w + PAD] = np.pad(t[key], ((PAD, PAD), (PAD, PAD), (0, 0)), "edge")
        if key == "new":
            save(image, OUT + ".webp", "-define", "webp:method=6", "-quality", "92")
        if len(sys.argv) > 1:
            save(image, os.path.join(sys.argv[1], key + ".png"))
    # {part: [scale u, v, move u, v of its UVs, and for a part with a lit legend the way to it u, v]}.
    table = {}
    for t in tiles:
        to = (t["in"] + np.tile(t["at"], 2)) / [WIDTH, height, WIDTH, height]
        if t["lit"]:
            first = np.array(table[t["node"]])
            table[t["node"]] = [*first, *(to[:2] - (t["uv"][:2] * first[:2] + first[2:4]))]
        else:
            scale = (to[2:] - to[:2]) / (t["uv"][2:] - t["uv"][:2])
            table[t["node"]] = [*scale, *(to[:2] - t["uv"][:2] * scale)]
    rows = ",\n".join(f'"{n}": {json.dumps([round(float(v), 6) for v in r])}' for n, r in sorted(table.items()))
    open(OUT + ".json", "w").write("{\n" + rows + "\n}\n")
    print(f"{len(table)} parts, {WIDTH} x {height}, {os.path.getsize(OUT + '.webp') // 1024} KB")


main()
