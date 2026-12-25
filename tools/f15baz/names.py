#!/usr/bin/env python3
"""The Baz jets' names on the nose, drawn by us (docs/aircraft-models.md §1.6; dev only).

Writes shared/extra/planes/f15c/names.png, every name in one picture (white on clear, 1.5 mm a pixel; the game colours
it and cuts each jet's out by its `region`), and the `jets` block of f15c.tail.json: each jet's name, its place and
its kill marks. The letters come from a font file, leaning forward and rising aft as the photos show. The default is
Gveret Levin (SIL OFL, https://github.com/google/fonts/tree/main/ofl/gveretlevin), expected at FONT below. JETS holds
what the photos show of each jet (modern-iaf/docs/research/f15baz.md §2.6). 802's name and its four kill marks are
pictures of their own (crates/iaf-tools/data/f15-livery/).

  python3 -I tools/f15baz/names.py [font.ttf]  # needs ImageMagick and fc-query
"""
import json, math, os, re, subprocess, sys, tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = f"{ROOT}/shared/extra/planes/f15c"
RES = "res://shared/extra/planes/f15c"
FONT = f"{ROOT}/assets/source/research/f15/fonts/GveretLevin-Regular.ttf"
STEP = 0.0015  # m a pixel
WIDTH = 1024  # the picture's, pixels
LEAN = 0.29  # an upright's lean before the rise, x for y: the font's own and ours together
GAP = 0.18  # the least clear space between two letters, in small letters' heights (photos of 658, 681 and 689)
TUCK = 0.4  # how far a letter may reach over the one before or its tail, as ג over נ on 689; never wholly over it, as on נץ
BOLD = 0.035  # the outline round each letter, in small letters' heights: stroke over letter height 0.215, photos 0.213
PAD = 12  # clear pixels round each name, also in the mipmaps
FINE = 2  # drawn this much larger, then scaled down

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


def magick(*args):
    return subprocess.run(["magick", *map(str, args)], check=True, capture_output=True, text=True).stdout


def x_height(font):
    """A small letter's height (ה) over the point size."""
    out = magick("-background", "none", "-font", font, "-pointsize", 1000, "label:ה", "-trim", "-format", "%h", "info:")
    return int(out) / 1000


def own_lean(font):
    """How far the font's uprights (ו and ן) lean by themselves, x for y: from their ink's top and bottom fifths."""
    leans = []
    for ch in "ון":
        glyph = ["-size", "1200x1600", "xc:none", "-font", font, "-pointsize", 800, "-fill", "white",
                 "-annotate", "+400+1000", ch, "-trim", "+repage"]
        w, h = map(int, magick(*glyph, "-format", "%w %h", "info:").split())
        ends = []
        for gravity in ("North", "South"):
            box = magick(*glyph, "-gravity", gravity, "-crop", f"{w}x{h // 5}+0+0", "+repage", "-format", "%@", "info:")
            bw, _, bx, _ = map(int, re.findall(r"\d+", box))
            ends.append(bx + bw / 2)
        leans.append((ends[0] - ends[1]) / (h * 0.8))
    return sum(leans) / len(leans)


def glyph(font, ch, point, edge, out):
    """One letter into the PNG `out`, every letter on the same baseline, its outline drawn `edge` pixels wider all
    round (round joins); returns each inked row's left and right end."""
    magick("-size", f"{2 * point:.0f}x{3 * point:.0f}", "xc:none", "-font", font, "-pointsize", f"{point:.1f}",
           "-fill", "white", "-annotate", f"+{point / 2:.0f}+{2 * point:.0f}", ch,
           *(["-channel", "A", "-morphology", "Dilate", f"Disk:{edge:.1f}", "+channel"] if edge else []), f"PNG32:{out}")
    pgm = subprocess.run(["magick", out, "-alpha", "extract", "-depth", "8", "pgm:-"], check=True, capture_output=True)
    _, dim, _, px = pgm.stdout.split(b"\n", 3)
    w, h = map(int, dim.split())
    rows = {}
    for y in range(h):
        ink = [x for x, v in enumerate(px[y * w:(y + 1) * w]) if v > 32]
        if ink:
            rows[y] = (ink[0], ink[-1])
    return rows


def spaced(font, word, point, u, edge, tmp):
    """The word's letters right to left, each as near the ones before as leaves `gap` pixels clear (no ligatures, no
    two letters touching): [(png, x)], and the word's left edge."""
    placed, left, before = [], {}, None  # `left`: each row's leftmost ink so far; `before`: the last letter's, its tail too
    gap = math.ceil(GAP * u)
    for i, ch in enumerate(word):
        png = f"{tmp}/{i}_{ord(ch)}_{word}.png"
        rows = glyph(font, ch, point, edge, png)
        near = [(min((left[r] for r in range(y - gap, y + gap + 1) if r in left), default=None), right)
                for y, (_, right) in rows.items()]
        x = min((edge - gap - right for edge, right in near if edge is not None), default=0)
        body = [rows[y] for y in rows if 2 * point - u <= y <= 2 * point]  # between the baseline and a small letter's top
        if before is not None:
            x = min(x, before - max(r for _, r in body) + TUCK * u)
        before = x + min(first for y, (first, _) in rows.items() if y >= 2 * point - u)
        placed.append((png, x))
        for y, (first, _) in rows.items():
            left[y] = min(left.get(y, x + first), x + first)
    return placed, min(left.values())


def draw(font, unit, shear, name, size, rise, out):
    """The name in `font`, white on clear, into the PNG `out`: small letters `size` m tall, leaning and rising; its lines
    (`/` between them) one over the other, the second further forward, as on 832. Returns the picture's size."""
    u = size / STEP * FINE  # a small letter's height, pixels
    edge = BOLD * u / 2
    point = (u - 2 * edge) / unit  # the outline counts in the letter's height
    lines = name.split("/")
    layers = []
    with tempfile.TemporaryDirectory() as tmp:
        for row, word in enumerate(lines):
            placed, first = spaced(font, word, point, u, edge, tmp)
            start = 0.75 * u * (len(lines) - 1 - row) - first
            for png, x in placed:
                layers += ["(", png, "-repage", f"{x + start:+.0f}{1.75 * u * row:+.0f}", ")"]
        # Lean then rise, in the picture's y-down frame: x' = sx x + ry y, y' = rx x + sy y.
        c, s = math.cos(math.radians(rise)), math.sin(math.radians(rise))
        matrix = f"{c},{-s},{s - c * shear},{c + s * shear},0,0"
        magick(*layers, "-background", "none", "-layers", "merge", "+repage", "-virtual-pixel", "transparent",
               "+distort", "AffineProjection", matrix, "-resize", f"{100 / FINE}%", "-trim", "+repage",
               "-bordercolor", "none", "-border", PAD, "-channel", "RGB", "-evaluate", "set", "100%", "+channel",
               f"PNG32:{out}")
    return tuple(map(int, magick(out, "-format", "%w %h", "info:").split()))


def check_font(font):
    """Stops unless the file is there and holds every letter of every name: a font given by path has no fallback."""
    if not os.path.isfile(font):
        sys.exit(f"no font file {font} (see this script's head)")
    spans = subprocess.run(["fc-query", "-f", "%{charset}", font], check=True, capture_output=True, text=True).stdout
    held = [[int(v, 16) for v in span.split("-")] for span in spans.split()]
    missing = {ch for name, *_ in JETS.values() for ch in name if ch != "/" and
               not any(r[0] <= ord(ch) <= r[-1] for r in held)}
    if missing:
        sys.exit(f"{font} has no {' '.join(sorted(missing))}")


def main():
    font = sys.argv[1] if len(sys.argv) > 1 else FONT
    check_font(font)
    unit, shear = x_height(font), LEAN - own_lean(font)
    marks, place = {}, []
    x = y = row = 0
    tmp = tempfile.TemporaryDirectory()
    for tail, (name, size, ahead, up, rise, colour, *kills) in JETS.items():
        png = f"{tmp.name}/{tail}.png"
        w, h = draw(font, unit, shear, name, size, rise, png)
        if x + w > WIDTH:
            x, y, row = 0, y + row, 0
        row = max(row, h)
        place += [png, "-geometry", f"+{x}+{y}", "-composite"]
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
    magick("-size", f"{WIDTH}x{height}", "xc:#fff0", *place, "-strip", f"PNG32:{DIR}/names.png")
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
