#!/usr/bin/env python3
"""The Baz jets' names on the nose, drawn by us (docs/aircraft-models.md §1.6; dev only).

Writes shared/extra/planes/f15c/names.png, every name in one picture (white on clear, 1.5 mm a pixel; the game colours
it and cuts each jet's out by its `region`), and the `jets` block of f15c.tail.json: each jet's name, its place and its
kill marks. The letters are strokes in the hand the photos show (Hebrew script, leaning forward, rising aft), one
alphabet for all; JETS holds what the photos show of each jet (modern-iaf/docs/research/f15baz.md §2.6). 802's name and
its four kill marks are pictures of their own (crates/iaf-tools/data/f15-livery/).

  python3 -I tools/f15baz/names.py            # needs rsvg-convert
"""
import json, math, os, re, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = f"{ROOT}/shared/extra/planes/f15c"
RES = "res://shared/extra/planes/f15c"
STEP = 0.0015  # m a pixel
WIDTH = 1024  # the picture's, pixels
SLANT = 0.22  # the letters' lean
PEN = 0.24  # the stroke's width, in x-heights
GAP = 0.27  # between two letters, in x-heights

# Each letter's strokes through the points given, x right and y up, the small letters 0 to 1.
LETTERS = {
    "א": [[(0.1, 1.0), (0.05, 0.5), (0.0, 0.0)], [(0.72, 0.95), (0.4, 0.72), (0.24, 0.5), (0.45, 0.22), (0.78, 0.02)]],
    "ב": [[(0.05, 0.93), (0.45, 1.0), (0.72, 0.85), (0.66, 0.4), (0.55, 0.06)], [(-0.05, 0.06), (0.4, 0.03), (0.85, 0.08)]],
    "ג": [[(0.42, 1.06), (0.5, 0.9), (0.56, 0.7)], [(0.9, 0.76), (0.5, 0.69), (0.1, 0.44), (0.08, 0.12), (0.4, 0.0), (0.82, 0.1)]],
    "ד": [[(0.0, 0.88), (0.4, 0.92), (0.85, 1.02)], [(0.62, 0.95), (0.6, 0.5), (0.52, 0.0)]],
    "ה": [[(0.0, 0.86), (0.4, 1.0), (0.74, 0.86), (0.76, 0.5), (0.62, 0.0)], [(0.2, 0.52), (0.17, 0.28), (0.1, 0.02)]],
    "ו": [[(0.08, 1.0), (0.06, 0.5), (0.0, 0.0)]],
    "ז": [[(0.58, 1.06), (0.4, 0.8), (0.14, 0.56)], [(0.14, 0.56), (0.5, 0.6), (0.66, 0.42), (0.44, 0.1), (0.1, -0.1), (-0.12, -0.14)]],
    "ח": [[(0.0, 0.0), (0.12, 0.45), (0.2, 0.98)], [(0.2, 0.98), (0.4, 0.62), (0.52, 0.3), (0.58, 0.0)]],
    "ט": [[(0.98, 1.22), (0.55, 1.08), (0.18, 0.75), (0.02, 0.35), (0.2, 0.04), (0.55, 0.04), (0.78, 0.35), (0.72, 0.72), (0.52, 0.74)]],
    "י": [[(0.05, 1.0), (0.05, 0.78), (0.0, 0.5)]],
    "כ": [[(0.05, 0.92), (0.4, 1.0), (0.66, 0.78), (0.64, 0.3), (0.36, 0.04), (-0.02, 0.08)]],
    "ל": [[(0.18, 1.8), (0.06, 1.45), (0.04, 0.98)], [(0.04, 0.98), (0.35, 1.02), (0.5, 0.8), (0.36, 0.4), (0.08, 0.0)]],
    "מ": [[(0.0, 0.0), (0.06, 0.5), (0.08, 0.98)], [(0.08, 0.98), (0.3, 0.55), (0.56, 0.05)], [(0.56, 0.05), (0.66, 0.5), (0.7, 1.0)]],
    "ם": [[(0.12, 1.0), (0.06, 0.4), (-0.08, -0.35)], [(0.12, 0.95), (0.5, 1.0), (0.72, 0.72), (0.56, 0.22), (0.05, 0.12)]],
    "נ": [[(0.42, 1.0), (0.44, 0.5), (0.34, 0.1), (0.18, -0.1), (0.02, -0.17)]],
    "ן": [[(0.12, 1.0), (0.12, 0.2), (0.0, -0.75)]],
    "ס": [[(0.45, 1.0), (0.12, 0.8), (0.02, 0.38), (0.24, 0.02), (0.58, 0.1), (0.74, 0.5), (0.66, 0.88), (0.4, 1.0)]],
    "ע": [[(0.05, 0.9), (0.28, 0.6), (0.6, 0.36), (0.52, 0.05), (0.2, 0.03), (0.16, 0.36), (0.45, 0.76), (0.98, 1.02)]],
    "פ": [[(0.3, 0.62), (0.34, 0.45), (0.14, 0.42), (0.02, 0.68), (0.25, 0.96), (0.62, 0.92), (0.8, 0.55), (0.58, 0.12), (0.12, -0.02)]],
    "צ": [[(0.08, 0.95), (0.42, 1.04), (0.6, 0.88), (0.42, 0.62), (0.28, 0.54)], [(0.28, 0.54), (0.6, 0.44), (0.62, 0.14), (0.3, -0.03), (-0.06, 0.1)]],
    "ץ": [[(-0.12, 0.95), (0.06, 0.78), (0.26, 0.72)], [(0.1, -0.62), (0.12, 0.1), (0.26, 0.72), (0.5, 1.28), (0.78, 1.42), (0.86, 1.16), (0.66, 0.84), (0.26, 0.72)]],
    "ק": [[(0.05, 0.9), (0.42, 1.02), (0.74, 0.82), (0.66, 0.42), (0.4, 0.14)], [(0.2, 0.52), (0.16, -0.1), (0.02, -0.75)]],
    "ר": [[(0.0, 0.9), (0.36, 1.02), (0.62, 0.86), (0.62, 0.45), (0.5, 0.0)]],
    "ש": [[(0.2, 0.42), (0.5, 0.56), (0.62, 0.84), (0.42, 1.02), (0.12, 0.76), (0.04, 0.3), (0.28, 0.0), (0.62, 0.08), (0.88, 0.3)]],
    "ת": [[(-0.22, 0.04), (0.02, 0.06), (0.14, 0.4), (0.24, 0.98)], [(0.24, 0.98), (0.46, 0.7), (0.58, 0.35), (0.62, 0.0)]],
}

NAVY, BLUE, LIGHT = (0.07, 0.17, 0.33), (0.1, 0.3, 0.55), (0.1, 0.36, 0.64)
# number: (name, x-height m, middle of the name behind the nose number's (m, forward +), its middle over the datum (m),
#          rise aft (deg), colour, kill marks, their forward edge from the nose number's middle, their middle's height).
# A kill mark is 0.19 m across (kills.png), "½" the forward half of one; two lines for 832, the one name of two words.
USUAL = (0.14, 0.55, 0.36, 7, BLUE)
JETS = {
    "658": ("טייפון", 0.16, 0.66, 0.29, 9, NAVY, 2, 0.26, 0.47),
    "663": ("המדליק", 0.115, 0.58, 0.38, 7, BLUE, 1, 0.19, 0.47),
    "667": ("ציקלון", 0.13, 0.56, 0.34, 7, BLUE, 1, 0.13, 0.47),
    "673": ("העוקץ", 0.13, 0.62, 0.36, 7, NAVY, 1, 0.1, 0.5),
    "678": ("היורה", 0.13, 0.6, 0.38, 7, LIGHT, 2, 0.2, 0.48),
    "681": ("רומח", 0.17, 0.62, 0.36, 7, NAVY),
    "686": ("הלוהט", 0.115, 0.55, 0.34, 7, NAVY, 2, 0.19, 0.45),
    "689": ("בומרנג", 0.115, 0.45, 0.37, 7, BLUE, 1, -0.04, 0.44),
    "692": ("גלקסייה", 0.105, 0.55, 0.34, 7, NAVY, 1, 0.06, 0.48),
    "695": ("הכוכב", 0.12, 0.6, 0.32, 7, LIGHT, 4, 0.64, 0.52),
    "698": ("שביט", *USUAL),
    "848": ("בז", 0.13, 0.42, 0.32, 7, BLUE, 2, 0.09, 0.46),
    "505": ("נחשון", *USUAL),
    "519": ("איתן", *USUAL),
    "525": ("נץ", 0.16, 0.53, 0.36, 7, BLUE),
    "530": ("חץ", 0.16, 0.53, 0.36, 7, BLUE),
    "541": ("הוק", 0.17, 0.55, 0.36, 7, BLUE),
    "552": ("עקב", *USUAL),
    "560": ("צדק", *USUAL),
    "575": ("מאדים", *USUAL),
    "583": ("גולן", *USUAL),
    "810": ("פתן", 0.2, 0.6, 0.36, 4, LIGHT),
    "812": ("אפעה", *USUAL),
    "818": ("תמנון", *USUAL),
    "828": ("אוח", *USUAL),
    "832": ("השישי/ביוני", 0.12, 0.42, 0.31, 7, BLUE, "½", -0.05, 0.5),
    "840": ("קומנדו", 0.115, 0.62, 0.22, 7, NAVY, "½3", 0.6, 0.47),
}
FADE = 0.2  # the names stand high on the nose, where it curves in: full there too (tail_number.gd `fade`)
NUMBER_Z = -6.82  # the nose number's middle in the model's frame (f15c.tail.json `marks`)


def curve(p):
    """A smooth SVG path through the points (Catmull-Rom)."""
    out = f"M{p[0][0]:.4f},{p[0][1]:.4f}"
    q = [p[0], *p, p[-1]]
    for a, b, c, d in zip(q, q[1:], q[2:], q[3:]):
        out += "C" + " ".join(f"{v:.4f}" for v in (
            b[0] + (c[0] - a[0]) / 6, b[1] + (c[1] - a[1]) / 6, c[0] - (d[0] - b[0]) / 6, c[1] - (d[1] - b[1]) / 6, *c))
    return out


def strokes(name, size, rise):
    """The name's strokes in metres, y down, its lines (`/` between them) one over the other, the second further
    forward, as on 832."""
    out, turn = [], math.radians(rise)
    for row, word in enumerate(name.split("/")):
        x = -0.75 * row  # the second line starts further forward (its last letter to the left)
        letters = []
        for ch in reversed(word):  # laid from the left: the last letter first
            xs = [px for s in LETTERS[ch] for px, py in s if py >= -0.2]  # a tail goes under the next letter
            letters += [[(x - min(xs) + px, py - 1.75 * row) for px, py in s] for s in LETTERS[ch]]
            x += max(xs) - min(xs) + GAP
        for s in letters:
            lean = [(px + SLANT * py, py) for px, py in s]
            out.append([(size * (px * math.cos(turn) - py * math.sin(turn)), -size * (px * math.sin(turn) + py * math.cos(turn)))
                        for px, py in lean])
    return out


def main():
    marks, svg = {}, []
    x = y = row = 0
    for tail, (name, size, ahead, up, rise, colour, *kills) in JETS.items():
        lines = strokes(name, size, rise)
        pen = size * PEN
        px, py = [p[0] for s in lines for p in s], [p[1] for s in lines for p in s]
        pad = pen / 2 + 12 * STEP  # clear edges, also in the mipmaps
        left, top = min(px) - pad, min(py) - pad
        w, h = (math.ceil((max(v) - min(v) + 2 * pad) / STEP) for v in (px, py))
        if x + w > WIDTH:
            x, y, row = 0, y + row, 0
        row = max(row, h)
        at = f"translate({x},{y}) scale({1 / STEP:.4f}) translate({-left:.4f},{-top:.4f})"
        svg.append(f'<g transform="{at}" stroke-width="{pen:.4f}">' + "".join(f'<path d="{curve(s)}"/>' for s in lines) + "</g>")
        art = [{"art": f"{RES}/names.png", "region": [x, y, w, h], "foot": [round(up - h * STEP / 2, 3), round(NUMBER_Z - ahead, 3)],
                "height": round(h * STEP, 4), "x": [0.35, 0.85], "sides": [-1], "fade": FADE, "colour": colour}]
        x += w
        if kills:
            fore = NUMBER_Z - kills[1]
            for part in {"½": ["½"], "½3": ["½", 3]}.get(kills[0], [kills[0]]):
                # kills.png: roundels 190 across, 210 from one to the next, 1 mm a pixel.
                wide = 95 if part == "½" else 210 * part - 20
                art.append({"art": f"{RES}/kills.png", "region": [0, 0, wide, 190], "foot": [round(kills[2] - 0.095, 3), round(fore + wide / 2000, 3)],
                            "height": 0.19, "x": [0.35, 0.85], "sides": [-1], "fade": FADE})
                fore += wide / 1000 + 0.02
        marks[tail] = {"name": name.replace("/", " "), "marks": art}
    height = y + row
    doc = f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{height}"><g fill="none" stroke="#fff" ' \
        f'stroke-linecap="round" stroke-linejoin="round">{"".join(svg)}</g></svg>'
    subprocess.run(["rsvg-convert", "-o", f"{DIR}/names.png"], input=doc.encode(), check=True)
    marks["802"] = {"name": "פנתר", "marks": [
        {"art": f"{RES}/name_802.png", "foot": [0.26, -7.65], "height": 0.2, "x": [0.35, 0.85], "sides": [-1], "fade": FADE},
        {"art": f"{RES}/kills.png", "foot": [0.465, -7.05], "height": 0.19, "x": [0.35, 0.85], "sides": [-1], "fade": FADE}]}
    row = lambda v: json.dumps(v, ensure_ascii=False)
    block = ",\n".join(f'    "{t}": {{ "name": {row(marks[t]["name"])}, "marks": [\n      ' +
                       ",\n      ".join(map(row, marks[t]["marks"])) + "\n    ] }" for t in ["802", *JETS])
    path = f"{DIR}/f15c.tail.json"
    text = open(path, encoding="utf-8").read()
    text, n = re.subn(r'  "jets": \{\n.*?\n  \},\n', lambda _: f'  "jets": {{\n{block}\n  }},\n', text, flags=re.S)
    assert n == 1, "f15c.tail.json has no jets block"
    json.loads(text)
    open(path, "w", encoding="utf-8").write(text)
    print(f"names.png {WIDTH} x {height}, {len(JETS)} names")


if __name__ == "__main__":
    main()
