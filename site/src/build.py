#!/usr/bin/env python3
"""Builds Modern IAF's public showcase page (GitHub Pages, .github/workflows/pages.yml) into site/_site: index.html and
he.html (the Hebrew page), the privacy page (privacy/index.html, privacy/he.html), from content.py with sitemap.xml
and robots.txt, the pictures it names from site/full and site/thumb, the logo and the font from the game's own files.
python3 site/src/build.py [RAW_DIR]   RAW_DIR (local only, needs ImageMagick): <name>.png renders, made into
full/<name>.jpg (at most 2560 wide) and thumb/<name>.jpg; a per-language picture is <name>_en.png / <name>_he.png."""
import html
import json
import os
import shutil
import struct
import subprocess
import sys

from content import ALT, HERO, SECTIONS, CREDITS, AUTHOR, META, MANUALS, PUBLISH_MANUALS, DOWNLOADS, PRIVACY

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPO = os.path.dirname(HERE)
OUT = os.path.join(HERE, "_site")
SITE = "https://moderniaf.fly/"
PAGES = {"en": "", "he": "he.html"}  # each language's page, under SITE
# The privacy page's, under SITE; privacy.moderniaf.fly redirects here (modern-iaf/docs/telemetry-plan.md §7.1).
PRIVACY_PAGES = {"en": "privacy/", "he": "privacy/he.html"}
RAW = sys.argv[1] if len(sys.argv) > 1 else ""
MAX_KB = {"full": 1024, "thumb": 320, "small": 120}  # a file over this is re-encoded smaller before it is committed
# Served path -> the repo file it is copied from (the game's own logo and font, not a second copy).
COPIES = {
    "logo/icon_small.svg": "modern-iaf/branding/icon_small.svg",
    "logo/lockup_en_dark.svg": "modern-iaf/branding/lockup_en_dark.svg",
    "logo/lockup_he_dark.svg": "modern-iaf/branding/lockup_he_dark.svg",
    "fonts/Heebo.ttf": "modern-iaf/data/fonts/Heebo-VariableFont_wght.ttf",
    "fonts/Heebo-OFL.txt": "modern-iaf/data/fonts/OFL.txt",
}
USED = set()


def jpeg_size(path):
    """(width, height) from a JPEG's start-of-frame marker."""
    with open(path, "rb") as f:
        data = f.read()
    i = 2
    while i < len(data):
        marker, length = data[i + 1], struct.unpack(">H", data[i + 2:i + 4])[0]
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            h, w = struct.unpack(">HH", data[i + 5:i + 9])
            return w, h
        i += 2 + length
    sys.exit("no frame size in " + path)


def jpg(name):
    for sub, size, q in (("full", "2560x>", 90), ("thumb", "1200x>", 80)):
        out = os.path.join(HERE, sub, name + ".jpg")
        src = os.path.join(RAW, name + ".png")
        if RAW and os.path.exists(src) and (not os.path.exists(out) or os.path.getmtime(out) < os.path.getmtime(src)):
            os.makedirs(os.path.dirname(out), exist_ok=True)
            subprocess.run(["magick", src, "-resize", size, "-strip", "-quality", str(q), out], check=True)
        if not os.path.exists(out):
            sys.exit("missing " + out)
        if os.path.getsize(out) > MAX_KB[sub] * 1024:
            sys.exit(f"{out} is over {MAX_KB[sub]} KB")
        USED.add(f"{sub}/{name}.jpg")
    # small/<name>.webp: 800 wide, what a phone or a half-width figure loads (srcset); made from the thumb.
    small, thumb = os.path.join(HERE, "small", name + ".webp"), os.path.join(HERE, "thumb", name + ".jpg")
    if shutil.which("magick") and (not os.path.exists(small) or os.path.getmtime(small) < os.path.getmtime(thumb)):
        os.makedirs(os.path.dirname(small), exist_ok=True)
        subprocess.run(["magick", thumb, "-resize", "800x>", "-strip", "-quality", "78", small], check=True)
    if not os.path.exists(small):
        sys.exit("missing " + small)
    if os.path.getsize(small) > MAX_KB["small"] * 1024:
        sys.exit(f"{small} is over {MAX_KB['small']} KB")
    USED.add(f"small/{name}.webp")


def both(en, he, tag="span", cls=""):
    c = f' class="{cls}"' if cls else ""
    return f'<{tag}{c} lang="en">{en}</{tag}><{tag}{c} lang="he" dir="rtl">{he}</{tag}>'


def img(name, lang=None, hero=False):
    jpg(name)
    la = f' lang="{lang}"' if lang else ""
    alt = html.escape(ALT[name[:-3] + "*" if lang else name][lang == "he"], quote=True)
    w, h = jpeg_size(os.path.join(HERE, "thumb", name + ".jpg"))
    # The hero is the largest paint: fetched first, full width; the rest load lazily at half width (one column on a phone).
    load = 'fetchpriority="high"' if hero else 'loading="lazy"'
    sizes = "(max-width:1240px) 100vw, 1192px" if hero else "(max-width:800px) 100vw, 600px"
    return (f'<a{la} class="pic" href="full/{name}.jpg">'
            f'<img src="thumb/{name}.jpg" srcset="small/{name}.webp 800w, thumb/{name}.jpg {w}w" sizes="{sizes}" '
            f'alt="{alt}" {load} width="{w}" height="{h}"></a>')


def figure(f):
    name, en, he = f[0], f[1], f[2]
    wide = len(f) > 3 and f[3] == "wide"
    if name.endswith("*"):  # a screen in each language
        n = name[:-1]
        pics = img(n + "_en", "en") + img(n + "_he", "he")
    else:
        pics = img(name, hero=wide)
    cls = "fig wide" if wide else "fig"
    return f'<figure class="{cls}">{pics}<figcaption>{both(en, he)}</figcaption></figure>'


def manual(link):
    """A jet's flight manual as a grid cell: its cover in a box as tall as the picture beside it, and its name."""
    url, en, he, note_en, note_he, cover = link
    USED.add(f"thumb/{cover}.jpg")
    w, h = jpeg_size(os.path.join(HERE, "thumb", cover + ".jpg"))
    return (f'<figure class="fig man"><a href="{url}" target="_blank" rel="noopener"><span class="box">'
            f'<img src="thumb/{cover}.jpg" alt="" loading="lazy" width="{w}" height="{h}"></span>'
            f'<figcaption><b>{both(en, he)}</b> · {both(note_en, note_he)}</figcaption></a></figure>')


def section(s):
    # Optional: "text" paragraphs and "list" bullets [(en, he)], "note" (en, he), "links" [(url, en, he, note_en, note_he)].
    out = f'<section id="{s["id"]}"><h2>{both(s["en"], s["he"])}</h2>'
    out += "".join(both(en, he, "p") for en, he in s.get("text", []))
    for lang, i in (("en", 0), ("he", 1)):
        if s.get("list"):
            d = ' dir="rtl"' if lang == "he" else ""
            out += f'<ul lang="{lang}"{d}>' + "".join(f"<li>{b[i]}</li>" for b in s["list"]) + "</ul>"
    if s.get("links"):
        # u is a URL, or (en_url, he_url) with c (en_cover, he_cover): then one anchor per language.
        def card(x, c, en, he, ne, nh, lg=""):
            USED.add(f"thumb/{c}.jpg")
            la = f' lang="{lg}"' if lg else ""
            return (f'<a{la} class="doc" href="{x}" target="_blank" rel="noopener"><img class="cov" src="thumb/{c}.jpg" alt="" loading="lazy" '
                    f'width="160" height="226"><b>{both(en, he)}</b>{both(ne, nh)}</a>')
        out += '<div class="links">' + "".join(
            card(u, c, en, he, ne, nh) if isinstance(u, str) else card(u[0], c[0], en, he, ne, nh, "en") + card(u[1], c[1], en, he, ne, nh, "he")
            for u, en, he, ne, nh, c in s["links"]) + "</div>"
    if s.get("note"):
        out += both(s["note"][0], s["note"][1], "p", "notyet")
    if s.get("systems"):
        out += downloads(s)
    if s.get("figs"):
        cells = [figure(f) for f in s["figs"]]
        if s.get("card"):  # the jet's manual fills the grid's last, empty cell
            if len(cells) % 2 == 0:
                sys.exit(s["id"] + ": the manual card needs an odd number of pictures beside it")
            cells.append(manual(s["card"]))
        out += '<div class="grid">' + "".join(cells) + "</div>"
    return out + "</section>"


def downloads(s):
    """DOWNLOADS: a table per language, a row per system: the system, its build's link and size, the machine tested on."""
    out = ""
    for lang, i in (("en", 0), ("he", 1)):
        d = ' dir="rtl"' if lang == "he" else ""
        out += (f'<table class="dl" lang="{lang}"{d}><thead><tr>' + "".join(f"<th>{h}</th>" for h in s["head"][i])
                + "</tr></thead><tbody>")
        for system, suffix, size, *machine in s["systems"]:
            parts = ", ".join(f"<bdi>{p}</bdi>" for p in machine[i])
            out += (f'<tr><td>{system}</td><td><a href="{s["url"]}{s["stem"]}-nightly-{suffix}">'
                    f'{s["head"][i][1]}</a> <span dir="ltr">{size}</span></td><td>{parts}</td></tr>')
        out += "</tbody></table>"
    url, en, he = s["all"]
    return out + both(*s["after"], "p") + f'<p><a href="{url}" target="_blank" rel="noopener">{both(en, he)}</a></p>'


CSS = """
@font-face{font-family:Heebo;src:url(fonts/Heebo.ttf) format("truetype");font-weight:100 900;font-display:swap}
:root{--bg:#15181d;--panel:#1d2128;--line:#2c323b;--text:#e8eaee;--dim:#9aa3ae;--accent:#5b8cff;--warn:#d9a441}
*{box-sizing:border-box}
html{background:var(--bg);color:var(--text);font:17px/1.6 Heebo,"Segoe UI",Roboto,Arial,"Noto Sans Hebrew",sans-serif}
body{margin:0}
html[data-lang=en] [lang=he],html[data-lang=he] [lang=en]{display:none}
header{position:sticky;top:0;z-index:5;background:rgba(21,24,29,.92);backdrop-filter:blur(6px);border-bottom:1px solid var(--line)}
.bar{max-width:1240px;margin:auto;display:flex;align-items:center;gap:20px;padding:10px 24px}
.brand{font-weight:700;font-size:18px;white-space:nowrap;display:flex;align-items:center;gap:10px}.brand img{width:28px;height:28px}
nav{display:flex;gap:16px;flex-wrap:wrap;flex:1;font-size:14px}
nav a{color:var(--dim);text-decoration:none}nav a:hover{color:var(--text)}
.switch{display:flex;border:1px solid var(--line);border-radius:8px;overflow:hidden}
.switch button{background:none;border:0;color:var(--dim);font:inherit;font-size:14px;padding:6px 14px;cursor:pointer}
.switch button.on{background:#3d6fe0;color:#fff}
main{max-width:1240px;margin:auto;padding:0 24px 60px}
.hero{padding:44px 0 12px}
.hero h1{font-size:54px;line-height:1.1;margin:0 0 6px}.hero h1 img{display:block;width:auto;max-width:100%;margin:0 auto 8px}.hero h1 img[lang=en]{height:min(176px,calc((100vw - 48px)*326/609))}.hero h1 img[lang=he]{height:min(176px,calc((100vw - 48px)*326/743))}
.hero .sub{font-size:22px;color:var(--dim);margin:0 0 18px;text-align:center}
.hero p{font-size:18px}
.asof{color:var(--dim);font-size:14px}
.facts{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin:26px 0 8px}
.fact{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:14px 16px}
.fact b{display:block;font-size:28px;line-height:1.2}.fact span{color:var(--dim);font-size:14px}
section{padding-top:36px;scroll-margin-top:60px}
h2{font-size:30px;margin:0 0 10px;border-top:1px solid var(--line);padding-top:26px}
section p a{color:var(--accent)}
section ul{padding-inline-start:22px;margin:6px 0 10px}
.notyet{color:var(--dim);border-inline-start:3px solid var(--warn);padding-inline-start:12px}
.notyet b{color:var(--warn)}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin-top:18px}
.fig{margin:0}figcaption{font-size:15.5px}.fig.wide{grid-column:1/-1}
.pic{display:block;border-radius:8px;overflow:hidden;border:1px solid var(--line);background:#000}
.pic img{display:block;width:100%;height:auto}
.pic:hover{border-color:var(--accent)}
.lb{position:fixed;inset:0;z-index:20;background:rgba(0,0,0,.94);display:none;overflow:auto;cursor:zoom-out}
.lb.on{display:block}
.lb img{display:block;margin:auto;max-width:100vw;max-height:100vh;cursor:zoom-in}
.lb.zoom img{max-width:none;max-height:none;cursor:zoom-out}
figcaption{color:var(--dim);font-size:14.5px;margin-top:6px}
footer{border-top:1px solid var(--line);color:var(--dim);font-size:13.5px;padding:22px 0 0;margin-top:40px}
footer p{max-width:none}footer a{color:var(--accent)}
.links{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin:18px 0}
table.dl{width:100%;border-collapse:separate;border-spacing:0;margin:18px 0 6px;background:var(--panel);border:1px solid var(--line);border-radius:10px;overflow:hidden}
.dl th,.dl td{padding:12px 16px;text-align:start;vertical-align:top;border-top:1px solid var(--line)}
.dl th{border-top:0;color:var(--dim);font-size:14px;font-weight:400}
.dl td:first-child{font-weight:700;white-space:nowrap}.dl td:nth-child(2){white-space:nowrap}
.dl a{color:var(--accent);font-weight:700}.dl span{color:var(--dim);font-size:14px}
.man>a{display:flex;flex-direction:column;height:100%;text-decoration:none}
.man .box{flex:1;position:relative;background:var(--panel);border:1px solid var(--line);border-radius:8px}
.man img{position:absolute;inset:0;margin:auto;height:88%;width:auto;border:1px solid var(--line)}
.man b{color:var(--accent)}.man a:hover .box,.man a:focus-visible .box{border-color:var(--accent)}
.doc{display:block;background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:14px 16px;color:var(--text);text-decoration:none}
.cov{display:block;width:100px;height:auto;margin-bottom:8px;border:1px solid var(--line)}
.doc:hover,.doc:focus-visible{border-color:var(--accent)}
.doc b{display:block;font-size:18px;color:var(--accent)}.doc span{color:var(--dim);font-size:14px}.doc b span{color:inherit;font-size:inherit}
html[dir=rtl] .hero h1{font-size:58px}
@media (max-width:800px){.grid{grid-template-columns:1fr}.man .box{flex:none;height:300px}.facts{grid-template-columns:repeat(2,1fr)}.links{grid-template-columns:1fr 1fr}.dl thead{display:none}table.dl,.dl tbody,.dl tr,.dl td{display:block}.dl tr+tr{border-top:1px solid var(--line)}.dl td{border:0;padding:2px 16px}.dl td:first-child{padding-top:12px}.dl td:last-child{padding-bottom:12px;color:var(--dim);font-size:15px}nav{display:none}.hero h1{font-size:40px}}
"""

JS = """
(function(){var h=document.documentElement,T=TITLES;
function set(l){h.dataset.lang=l;h.lang=l;h.dir=l==='he'?'rtl':'ltr';
document.querySelectorAll('.switch button').forEach(function(b){b.classList.toggle('on',b.dataset.l===l)});
document.title=T[l];
try{localStorage.setItem('miaf-lang',l)}catch(e){}}
var l=location.hash==='#he'?'he':location.hash==='#en'?'en':null;
if(!l&&h.lang==='he')l='he';
if(!l){try{l=localStorage.getItem('miaf-lang')}catch(e){}}
set(l==='he'?'he':'en');
document.querySelectorAll('.switch button').forEach(function(b){b.addEventListener('click',function(){set(b.dataset.l)})});
var lb=document.createElement('div');lb.className='lb';lb.innerHTML='<img alt="">';document.body.appendChild(lb);var li=lb.firstChild;
document.querySelectorAll('a.pic').forEach(function(a){a.addEventListener('click',function(e){e.preventDefault();li.src=a.getAttribute('href');li.alt=a.firstChild.alt||'';lb.classList.remove('zoom');lb.classList.add('on')})});
li.addEventListener('click',function(e){e.stopPropagation();lb.classList.toggle('zoom')});
lb.addEventListener('click',function(){lb.classList.remove('on');li.removeAttribute('src')});
document.addEventListener('keydown',function(e){if(e.key==='Escape')lb.click()});
window.addEventListener('hashchange',function(){if(location.hash==='#he'||location.hash==='#en')set(location.hash.slice(1))});
})();
"""

# Cloudflare Web Analytics (the user, 25 Nov 2026; no cookies), just before </body>; its token is public by design.
ANALYTICS = """<!-- Cloudflare Web Analytics --><script type='module' src='https://static.cloudflareinsights.com/beacon.min.js' data-cf-beacon='{"token": "8b94e3b455cf413b818a0aed5eccfeee"}'></script><!-- End Cloudflare Web Analytics -->"""


def head(lang):
    """The page's <head> extras: description, canonical, the other language, the share card, the game's JSON-LD."""
    title, desc = META[lang]
    url, e = SITE + PAGES[lang], lambda t: html.escape(t, quote=True)
    alts = "".join(f'<link rel="alternate" hreflang="{lg}" href="{SITE + p}">' for lg, p in PAGES.items())
    hero = f'{SITE}thumb/{HERO["fig"][0]}.jpg'
    w, h = jpeg_size(os.path.join(HERE, "thumb", HERO["fig"][0] + ".jpg"))
    other = "he_IL" if lang == "en" else "en_US"
    ld = {"@context": "https://schema.org", "@type": "VideoGame", "name": "Modern IAF", "alternateName": "הזרוע הארוכה",
          "description": META["en"][1], "url": SITE, "image": hero, "inLanguage": ["en", "he"],
          "author": {"@type": "Person", "name": "Assaf Sapir", "url": "https://github.com/assapir"},
          "applicationCategory": "Game", "genre": "Flight simulator", "operatingSystem": "Linux, macOS, Windows",
          "downloadUrl": DOWNLOADS["all"][0],
          "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}}
    return (f'<title>{e(title)}</title><meta name="description" content="{e(desc)}">'
            f'<link rel="canonical" href="{url}">{alts}<link rel="alternate" hreflang="x-default" href="{SITE}">'
            '<link rel="icon" href="logo/icon_small.svg" type="image/svg+xml"><link rel="preload" href="fonts/Heebo.ttf" as="font" type="font/ttf" crossorigin><meta name="theme-color" content="#15181d">'
            f'<meta property="og:type" content="website"><meta property="og:site_name" content="Modern IAF">'
            f'<meta property="og:title" content="{e(title)}"><meta property="og:description" content="{e(desc)}">'
            f'<meta property="og:url" content="{url}"><meta property="og:image" content="{hero}">'
            f'<meta property="og:image:width" content="{w}"><meta property="og:image:height" content="{h}">'
            f'<meta property="og:image:alt" content="{e(ALT[HERO["fig"][0]][lang == "he"])}">'
            f'<meta property="og:locale" content="{"en_US" if lang == "en" else "he_IL"}">'
            f'<meta property="og:locale:alternate" content="{other}">'
            '<meta name="twitter:card" content="summary_large_image"><meta name="twitter:creator" content="@meijin007">'
            f'<script type="application/ld+json">{json.dumps(ld, ensure_ascii=False)}</script>')


def page(lang):
    hero = ('<div class="hero"><h1><img lang="en" src="logo/lockup_en_dark.svg" alt="Modern IAF" width="609" height="326">'
            '<img lang="he" src="logo/lockup_he_dark.svg" alt="הזרוע הארוכה" width="743" height="326"></h1>'
            f'<p class="sub">{both(HERO["sub_en"], HERO["sub_he"])}</p>'
            + "".join(both(en, he, "p") for en, he in HERO["text"])
            + f'<p class="asof">{both(HERO["asof_en"], HERO["asof_he"])}</p>'
            f'<div class="grid">{figure(HERO["fig"])}</div></div>')
    secs = list(SECTIONS) + [DOWNLOADS] + ([MANUALS] if PUBLISH_MANUALS else [])
    nav = "".join(f'<a href="#{s["id"]}">{both(s["nav_en"], s["nav_he"])}</a>' for s in secs)
    body = "\n".join(section(s) for s in secs)
    return shell(lang, head(lang), nav, f"{hero}\n{body}", META)


def footer():
    privacy = f'<p><a href="{PRIVACY_PAGES["en"]}">{both("Privacy", "מדיניות פרטיות")}</a></p>'
    return f'<footer>{both(AUTHOR[0], AUTHOR[1], "p")}{both(CREDITS[0], CREDITS[1], "p")}{privacy}</footer>'


def privacy_page(lang):
    """The privacy page (modern-iaf/docs/telemetry-plan.md §7.1): both languages, like the main page; <base> keeps the
    main page's relative paths (logo, font) working from privacy/."""
    title, desc = PRIVACY["meta"][lang]
    e = lambda t: html.escape(t, quote=True)
    alts = "".join(f'<link rel="alternate" hreflang="{lg}" href="{SITE + p}">' for lg, p in PRIVACY_PAGES.items())
    hd = (f'<base href="../"><title>{e(title)}</title><meta name="description" content="{e(desc)}">'
          f'<link rel="canonical" href="{SITE + PRIVACY_PAGES[lang]}">{alts}'
          '<link rel="icon" href="logo/icon_small.svg" type="image/svg+xml"><meta name="theme-color" content="#15181d">')
    nav = f'<a href="{PAGES["en"] or "./"}">{both("Home", "דף הבית")}</a>'
    body = f'<section id="privacy"><h1>{both(*PRIVACY["title"])}</h1>'
    for h_en, t_en, h_he, t_he in PRIVACY["parts"]:
        body += (both(h_en, h_he, "h2") if h_en else "") + both(t_en, t_he, "p")
    return shell(lang, hd, nav, body + "</section>", PRIVACY["meta"])


def shell(lang, hd, nav, body, meta):
    """One page: the header bar with the language switch, the body, the footer and the script."""
    js = JS.replace("TITLES", json.dumps({lg: meta[lg][0] for lg in meta}, ensure_ascii=False))
    return f"""<!DOCTYPE html>
<html lang="{lang}" data-lang="{lang}" dir="{"rtl" if lang == "he" else "ltr"}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
{hd}<style>{CSS}</style></head><body>
<header><div class="bar"><div class="brand"><img src="logo/icon_small.svg" alt="">{both("Modern IAF", "הזרוע הארוכה")}</div><nav>{nav}</nav>
<div class="switch"><button data-l="he">עברית</button><button data-l="en">English</button></div></div></header>
<main>{body}
{footer()}</main><script>{js}</script>{ANALYTICS}</body></html>
"""


if __name__ == "__main__":
    texts = {p or "index.html": page(lg) for lg, p in PAGES.items()}
    texts.update({(p + "index.html" if p.endswith("/") else p): privacy_page(lg) for lg, p in PRIVACY_PAGES.items()})
    shutil.rmtree(OUT, ignore_errors=True)
    for rel in USED:
        os.makedirs(os.path.dirname(os.path.join(OUT, rel)), exist_ok=True)
        shutil.copy2(os.path.join(HERE, rel), os.path.join(OUT, rel))
    for rel, src in COPIES.items():
        os.makedirs(os.path.dirname(os.path.join(OUT, rel)), exist_ok=True)
        shutil.copy2(os.path.join(REPO, src), os.path.join(OUT, rel))
    unused = {f"{d}/{n}" for d in MAX_KB for n in os.listdir(os.path.join(HERE, d))} - USED
    if unused:
        sys.exit("pictures no figure uses (delete them): " + " ".join(sorted(unused)))
    for rel, text in texts.items():
        os.makedirs(os.path.dirname(os.path.join(OUT, rel)), exist_ok=True)
        with open(os.path.join(OUT, rel), "w") as f:
            f.write(text)
    urls = ""
    for pages in (PAGES, PRIVACY_PAGES):
        alts = "".join(f'<xhtml:link rel="alternate" hreflang="{lg}" href="{SITE + p}"/>' for lg, p in pages.items())
        urls += "".join(f"<url><loc>{SITE + p}</loc>{alts}</url>\n" for p in pages.values())
    with open(os.path.join(OUT, "sitemap.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
                'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n' + urls + "</urlset>\n")
    with open(os.path.join(OUT, "robots.txt"), "w") as f:
        f.write(f"User-agent: *\nAllow: /\nSitemap: {SITE}sitemap.xml\n")
    print(f"{OUT}: {', '.join(texts)} and {len(USED)} pictures")
