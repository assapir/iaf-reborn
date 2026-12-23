"""Blender: the F-15E/I front panel from panel_data.json (FO-3), flat (the drawing's frame) or folded, + renders.
argv after --: data.json tex.png mode(flat|fold) out.glb|- [render.json ...]
render.json: {"out":png, "ortho":[x0,y0,x1,y1 page px, px_per_page_px], or camera {"pos","yaw","pitch","roll","f_px","cx","cy","w","h"},
              "fg":bool, "ext":bool, "color":"TEXTURE"|"OBJECT", "hide_fg": [regex]}"""
import bpy, bmesh, sys, json, math, os, re
import numpy as np
from mathutils import Vector, Matrix, Euler
a = sys.argv[sys.argv.index("--") + 1:]
D = json.load(open(a[0])); TEX = a[1]; MODE = a[2]; OUT = a[3]; RENDERS = a[4:]
S, CX = D["scale"], D["cx"]
FG_DIR = os.environ.get("FG_DIR", "assets/converted/own/planes/f15i")  # renders over the setup's FlightGear cockpit only
Z0, PY0, Y0 = 1.0371, 552.0, 5.9983  # page row PY0 at height Z0; the face at Blender y Y0 (glTF z -Y0)
TILT = -5.14  # the main face leans back (its top away from the pilot) about row PY0
# Y0, Z0, TILT, FOLD["U"], fitL.json and the two photos' cameras are one solve (research step, 2026-12-17): P1's MPD
# corners, UFC display and keypad, lower gauges, MPCD corners and the windscreen arch's inner edge, P2's MPCD buttons
# and arch; the arch is setup's FlightGear canopy (fixed). P1's camera lands at the descriptor's eye (3 cm behind it).
# P1 rms: MPDs 5.9 px, UFC 3.8, gauges 5.5, MPCD 5.9, arch 1.4 / 2.6 (left / right); P2: buttons 12.2, arch 7.4 of 2810.
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
img = bpy.data.images.load(TEX)
def mat(name, rgb=None, tex=False):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Roughness"].default_value = 0.7
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage"); t.image = img; t.interpolation = 'Linear'
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = (*rgb, 1)
    m.diffuse_color = (*(rgb or (0.05, 0.05, 0.05)), 1)
    return m
M_FACE = mat("f15e_panel_face", tex=True)
M_SIDE = mat("f15e_panel_side", (0.035, 0.035, 0.037))
M_SCREEN = mat("f15e_screen", (0.004, 0.006, 0.005))
# The MPDs' lit area: 94.2 % of FO-3's opening across and down, about its centre. P1 (F-15e_cockpit.jpg) shows the lit
# green inside a dark rim: green / opening 0.952 and 0.930 across, 0.947 and 0.940 down (left, right MPD), a ratio the
# camera does not change. The MPCD's black face shows no rim: its screen is the opening.
M_KNOB = mat("f15e_knob", (0.30, 0.30, 0.30))  # P1: the UFC's knobs bright metal; their skirts and caps black
M_KNOB_CAP = M_SIDE  # the skirts and caps: the panel's own black (no material more to draw)
M_INDEX = M_KNOB  # the index line: the body's metal on the black cap
# The instruments the F-15E shares with the F-15C (FO-3 and P1 show the same dials): their faces are FlightGear's photo
# atlas (all-interior-0.jpg, GPL 2.0 only: made at setup, never in the repo). Here only the decals' UVs into it; the
# material "fg_photo" has no image in the glb, cockpit3d.gd gives it the shell's (cockpit_fg.glb, the same jpg).
# FG_ATLAS (a research render's input only, never with an export) shows it in Blender.
M_FG = mat("fg_photo", (0.5, 0.5, 0.5))
# the fuel quantity indicator's photo face dimmed: the F-15C photo's case is grey, P1's face 21-35 of 255 round the dial
# (ours 48-60; review 29): its colour multiplies the atlas (cockpit3d.gd keeps the colour of an fg_photo_* material)
M_FG_DIM = mat("fg_photo_dim", (0.40, 0.40, 0.40))
if os.environ.get("FG_ATLAS") and a[3] == "-":
    t = M_FG.node_tree.nodes.new("ShaderNodeTexImage"); t.image = bpy.data.images.load(os.environ["FG_ATLAS"])
    M_FG.node_tree.links.new(t.outputs["Color"], M_FG.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
M_HOOD = mat("f15e_glareshield", (0.0125, 0.0105, 0.006))  # P1: warm near black (30/24/10 of 255; 0.012 grey read a cool 33/35/36)
M_UFC_TOP = mat("f15e_ufc_top", (0.10, 0.10, 0.14))
M_HOOD_SHADE = mat("f15e_glareshield_shade", (0.004, 0.004, 0.0045))
_b = M_HOOD_SHADE.node_tree.nodes["Principled BSDF"]  # matte: no sheen of the sunlit floor below it
_b.inputs["Roughness"].default_value = 1.0; _b.inputs["Specular IOR Level"].default_value = 0.0
M_HOOD_LIT = mat("f15e_glareshield_lit", (0.06, 0.06, 0.07))  # the left lobe's sky-lit top edge (P1 84-149 of 255: 0.10 read 129, 0.03 56-77); its faces take the tone image below
M_HOOD_MID = mat("f15e_glareshield_mid", (0.010, 0.009, 0.007))  # the lobes between their dark inboard and their outboard (below)
_b = M_HOOD_MID.node_tree.nodes["Principled BSDF"]; _b.inputs["Roughness"].default_value = 1.0; _b.inputs["Specular IOR Level"].default_value = 0.0
def _matte(m_):
    b_ = m_.node_tree.nodes["Principled BSDF"]; b_.inputs["Roughness"].default_value = 1.0; b_.inputs["Specular IOR Level"].default_value = 0.0; return m_
# the lobes' tones from inboard out, between M_HOOD_SHADE's and M_HOOD's (M_HOOD_MID the third)
M_LOBE_1 = _matte(mat("f15e_glareshield_lobe1", (0.0055, 0.005, 0.0042)))
M_LOBE_2 = _matte(mat("f15e_glareshield_lobe2", (0.0075, 0.0068, 0.0055)))
M_LOBE_4 = _matte(mat("f15e_glareshield_lobe4", (0.0112, 0.0098, 0.0068)))
# the lobes' outer ends: M_HOOD's colour, matte (its sheen in the game's sun lit each big triangle of the nose
# differently, brown facets where P1 shows one smooth curve; review 28)
M_LOBE_5 = _matte(mat("f15e_glareshield_lobe5", (0.0125, 0.0105, 0.006)))
M_LOBE_END = _matte(mat("f15e_glareshield_lobe_end", (0.005, 0.0045, 0.0035)))
# the left lobe's inboard body (|x| 0.30-0.435 m): P1 40-60 of 255 along its front edge at its (235-310, 470-640),
# M_LOBE_1 read 20 there (review 30); the right lobe's keeps M_LOBE_1
M_LOBE_L1 = _matte(mat("f15e_glareshield_lobe1_l", (0.024, 0.022, 0.020)))
M_HUD_LOW = _matte(mat("f15e_hud_lower_bars", (0.06, 0.058, 0.068)))  # P1's bars 85-105 of 255 (review 32), 0.075 read a flat 110
M_HUD_BASE = _matte(mat("f15e_hud_base", (0.035, 0.035, 0.038)))  # (0.05 read 56, 0.08 read 114; 0.065 a flat 104-112 where P1 grades 90 -> 65, 0.052 lit to 0.085 96-119; review 30: lit toward the rim by the tone image below)
M_GLASS = mat("f15e_hud_glass", (0.25, 0.3, 0.28))
M_UFC_BAR = mat("f15e_ufc_bar", (0.011, 0.008, 0.008))  # the UFC's bars between its windows (P1 ~38/28/28 of 255)
W_, H_ = 1205, 1612
# the left MPD's top under the left lobe's lit nose (item 9L, below): its shade's tone with a lit left end, by page x
TOPL_X, TOPL_C = [0, 205, 222, 236, W_], np.array([(0.06, 0.06, 0.068)] * 2 + [(0.02, 0.02, 0.022)] + [(0.004, 0.004, 0.0045)] * 2)
M_TOPL = _matte(mat("f15e_mpd_top_lit", (0.004, 0.004, 0.0045)))
_x = (np.arange(301) + 0.5) / 301 * W_; _c = np.stack([np.interp(_x, TOPL_X, TOPL_C[:, ch]) for ch in range(3)], 1)
_c = np.where(_c <= 0.0031308, _c * 12.92, 1.055 * _c ** (1 / 2.4) - 0.055)
_im = bpy.data.images.new("f15e_mpd_top_lit", 301, 1); _im.pixels = np.c_[_c, np.ones(301)].ravel().tolist(); _im.pack()
_t = M_TOPL.node_tree.nodes.new("ShaderNodeTexImage"); _t.image = _im; _t.extension = 'EXTEND'
M_TOPL.node_tree.links.new(_t.outputs["Color"], M_TOPL.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
def flat(px, py, d=0.0):
    """page px -> Blender (flat): d proud of the face toward the pilot."""
    return Vector(((px - CX) * S, Y0 - d, Z0 - (py - PY0) * S))
def uv(px, py): return (px / W_, 1 - py / H_)
OBJ = {}  # name -> (object, group)
def prism(name, pts, d0, d1, group, front=M_FACE, side=M_SIDE):
    """pts: page px polygon; extruded from d0 to d1 (m proud of the face); the front textured by page UV."""
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap")
    if sum((pts[i][0] - pts[i - 1][0]) * (pts[i][1] + pts[i - 1][1]) for i in range(len(pts))) < 0: pts = pts[::-1]
    f = [bm.verts.new(flat(x, y, d1)) for x, y in pts]; b = [bm.verts.new(flat(x, y, d0)) for x, y in pts]
    ff = bm.faces.new(f[::-1]); 
    for l in ff.loops: l[uvl].uv = uv(pts[f.index(l.vert)][0], pts[f.index(l.vert)][1])
    ff.material_index = 0
    for i in range(len(pts)):
        s = bm.faces.new((f[i], f[i - 1], b[i - 1], b[i])); s.material_index = 1
    bk = bm.faces.new(b); bk.material_index = 1  # closed: the booleans need a manifold
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # the outline's points on a straight run (traced every 3-4 px) merged: the same shape, a fraction of the triangles
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.5), verts=bm.verts[:], edges=bm.edges[:], delimit={'MATERIAL'})
    me = bpy.data.meshes.new(name); bm.normal_update(); bm.to_mesh(me); bm.free()
    me.materials.append(front); me.materials.append(side)
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); OBJ[name] = (o, group); return o
def rect(r): x, y, X, Y = r; return [(x, y), (X, y), (X, Y), (x, Y)]
def circ(c, n=40): cx, cy, r = c; return [(cx + r * math.cos(2 * math.pi * k / n), cy + r * math.sin(2 * math.pi * k / n)) for k in range(n)]
def shape(s): return s["p"] if "p" in s else rect(s["r"]) if "r" in s else circ(s["c"])
# the face plates
FL = json.load(open(D.get("fitL", "fitL.json")))  # the lower main panel's own face (fitL.py: P1's gauge centres)
HROW = FL["hinge"]
FIRE, FIRE_ROW, FIRE_OUT, FIRE_TILT = ("8", "E3"), 697.0, 0.004, -12.5  # the fire panel: its items, hinge row, top's stand-off (m), tilt (deg, foot toward the pilot)
UTOP = 540.0  # page row: the top of the UFC column's backing (behind item 5, whose top is 494.6)
# The lower panel's right group (FO-3 items 14-19: the clock, cabin altitude, engine monitor, fuel quantity, JFS and the
# strip over them) stands higher in P1 than the drawing puts it: P1 has it 14-26 px of 1420 x 950 higher and 5-17 px
# left (the bar under it at 899-906, ours 914-921) where the left gauges and the MPCD agree within 3-7 px: its own place,
# RDX / RDY page px from the lower panel's, with its face right of page x RX0 (review 23)
RGRP, RDX, RDY, RX0 = {"14", "15", "16", "17", "18", "19"}, -9.0, -19.0, 662.0
def clip(p, keep_below, row=None):
    """the polygon's part below (page y >= row) or above the row (the hinge row by default; Sutherland-Hodgman on one line)"""
    row = HROW if row is None else row
    ins = (lambda q: q[1] >= row) if keep_below else (lambda q: q[1] <= row); out = []
    for i in range(len(p)):
        a, b = p[i - 1], p[i]
        if ins(b) != ins(a): t = (row - a[1]) / (b[1] - a[1]); out.append((a[0] + t * (b[0] - a[0]), row))
        if ins(b): out.append(b)
    return out
def clipx(p, x0, keep_right):
    """the polygon's part right of (page x >= x0) or left of column x0 (Sutherland-Hodgman on one line)"""
    ins = (lambda q: q[0] >= x0) if keep_right else (lambda q: q[0] <= x0); out = []
    for i in range(len(p)):
        a, b = p[i - 1], p[i]
        if ins(b) != ins(a): t = (x0 - a[0]) / (b[0] - a[0]); out.append((x0, a[1] + t * (b[1] - a[1])))
        if ins(b): out.append(b)
    return out
for g, polys in D["faces"].items():
    for i, p in enumerate(polys):
        p = [tuple(q) for q in p]
        if g == "M" and MODE == "fold":
            # the lower face left of RX0; right of it the right group's face (RGRP's place), its top RDY under the hinge
            # so it ends there once moved, over the lower face's edge by its move (1 mm proud); under its foot the
            # recess shows, dark (P1)
            prism(f"face_M{i}", clip(p, False), -0.03, 0.0, "M"); prism(f"face_L{i}", clipx(clip(p, True), RX0, False), -0.03, 0.0, "L")
            xs_ = [q[0] for q in clip(p, True) if abs(q[1] - HROW) < 1e-6]; STEP = (min(xs_), max(xs_))
            pr = clipx(clip(p, True, HROW - RDY), RX0, True)
            if len(pr) > 2: prism(f"face_R{i}", pr, -0.03, 0.0, "R")
        # The UFC column's backing starts under the UFC's own top (UTOP): above it, it stood over the HUD's foot as a
        # second slab (review 19; P1 shows the HUD's dark foot, then one pale band, the UFC housing's top)
        elif g == "U" and MODE == "fold": prism(f"face_{g}{i}", clip(p, True, UTOP), -0.03, 0.0, g)
        # the knee panels' edges stand in the dark recess under the lower panel (P1 (455-640, 925-950): 9-12 of 255)
        elif g in ("WL", "WR"): prism(f"face_{g}{i}", p, -0.03, 0.0, g, side=M_SCREEN)
        else: prism(f"face_{g}{i}", p, -0.03, 0.0, g)
# items
def grp(k, it):
    if MODE != "fold" or it["group"] != "M": return it["group"]
    if k == "20": return "C"
    if k in FIRE: return "F"
    if k == "E1": return "M0"  # the EMIS LMT housing: trimmed to P1's box about its lens (cockpit3d.py, M0 too)
    # the hydraulic gauges' plate: unturned it lands its three dials within 1-6 px of P1's, turned 8-15 px up and left
    # (review 25; its decals and cockpit3d.py's needles on M0 too)
    if k == "12": return "M0"
    sh = it["shape"]; ys = [q[1] for q in sh["p"]] if "p" in sh else [sh["r"][1], sh["r"][3]] if "r" in sh else [sh["c"][1]]
    return ("R" if k in RGRP else "L") if (min(ys) + max(ys)) / 2 > HROW else "M"
for k, it in D["items"].items():
    kd, d, g = it["kind"], it["depth"], grp(k, it)
    if g == "F":  # from behind the face, so its tilt opens no gap; its sides near black (M_SIDE renders mid grey)
        prism(f"item{k}", shape(it["shape"]), -0.05, d, g, side=M_SCREEN); continue
    if kd == "hud":
        p = it["shape"]["p"]; n = len(p); cx_ = sum(q[0] for q in p) / n; cy_ = sum(q[1] for q in p) / n
        for j in range(n):  # the frame: one bar per edge, 11 px deep inward (the drawing's double line)
            (ax, ay), (bx, by) = p[j - 1], p[j]
            ex, ey = bx - ax, by - ay; L = math.hypot(ex, ey); nx, ny = -ey / L, ex / L
            if nx * (cx_ - ax) + ny * (cy_ - ay) < 0: nx, ny = -nx, -ny
            prism(f"item4_hud_frame{j}", [(ax, ay), (bx, by), (bx + nx * 11, by + ny * 11), (ax + nx * 11, ay + ny * 11)], 0.0, 0.012, g)
        prism("HUD_glass", p, 0.004, 0.005, g, front=M_GLASS, side=M_GLASS)
        continue
    if kd in ("display", "ufc"):
        sname = {"9L": "MPD_L", "9R": "MPD_R", "20": "MPCD", "5": "UFC"}[k]; s = D["screens"][sname]
        o = prism(f"item{k}", shape(it["shape"]), 0.0, d, g)
        sp = [tuple(q) for q in D.get("screens_p", {}).get(sname, rect(s))]
        if k == "5":  # the top window's edge 3.5 px higher (P1's top window from its y 436, ours read from 440; review 29)
            sp = [(x, y - 3.5 if y < 520 else y) for x, y in sp]
        cut = prism("_cut", sp, 0.006 if kd == "display" else d - 0.004, d + 0.01, g); OBJ.pop("_cut")
        bo = o.modifiers.new("hole", 'BOOLEAN'); bo.operation = 'DIFFERENCE'; bo.object = cut; bo.solver = 'EXACT'
        bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier="hole"); bpy.data.objects.remove(cut)
        # the up-facing walls in shade: the MPDs' tops under the hood's lip and their wells' floors (P1 25-52 of 255),
        # the MPCD's well floor (P1 8-12; M_SIDE read 76-110 in the sky's light); every wall of the wells too (review 24:
        # their side walls read 76-97 inside the screens' edges, P1 8-24)
        if k in ("9L", "9R", "20"):
            o.data.materials.append(M_HOOD_SHADE); sh_ix = len(o.data.materials) - 1; zt = max(v.co.z for v in o.data.vertices)
            hx = [(q[0] - CX) * S for q in sp]; hz = [Z0 - (q[1] - PY0) * S for q in sp]
            def in_well(c): return min(hx) - 0.0015 < c.x < max(hx) + 0.0015 and min(hz) - 0.0015 < c.z < max(hz) + 0.0015
            for f in o.data.polygons:
                if f.material_index == 1 and (in_well(f.center) or f.normal.z > 0.9 and (k != "20" or f.center.z < zt - 0.005)):
                    f.material_index = sh_ix
            if k == "9L":  # its top's left end under the left lobe's lit nose (P1 146-187 of 255 at its (322-338, 466), ours read
                # ~50; review 31): a tone image along page x, lit at that end and the shade's tone from page x 236
                o.data.materials.append(M_TOPL); tl_ix = len(o.data.materials) - 1; uvt = o.data.uv_layers["UVMap"].data
                for f in o.data.polygons:
                    if f.material_index == sh_ix and f.normal.z > 0.9 and not in_well(f.center):
                        f.material_index = tl_ix
                        for li in f.loop_indices: uvt[li].uv = ((o.data.vertices[o.data.loops[li].vertex_index].co.x / S + CX) / W_, 0.5)
        if k == "5":  # P1: the UFC housing's top a pale grey-lilac shelf under the HUD (138-173 of 255), in the sky's light
            o.data.materials.append(M_UFC_TOP); top_ix = len(o.data.materials) - 1
            o.data.materials.append(M_HOOD_SHADE); lug_ix = len(o.data.materials) - 1
            # the top face only (review 23: normal.z > 0.5 took the lugs' slanted sides too, pale where P1 is 35-65)
            ztop = max(v.co.z for v in o.data.vertices)
            hx = [(q[0] - CX) * S for q in sp]; hz = [Z0 - (q[1] - PY0) * S for q in sp]
            for f in o.data.polygons:
                if f.material_index == 1 and f.normal.z > 0.9 and f.center.z > ztop - 0.002: f.material_index = top_ix
                # the window's walls in shade (review 29: its top wall read a pale line at P1's y 438-439, where P1's
                # top window starts at 436)
                elif f.material_index == 1 and min(hx) - 0.0015 < f.center.x < max(hx) + 0.0015 and min(hz) - 0.0015 < f.center.z < max(hz) + 0.0015:
                    f.material_index = lug_ix
                elif f.material_index == 1 and f.normal.z > 0.5: f.material_index = lug_ix  # the lugs' slanted sides: P1 37-50
        lit = sp  # the MPDs' glass fills the opening (P1: the left MPD's green 357-567 x 496-705 of 1420 x 950)
        # the UFC's glass 3 mm under its bezel (P1: near flush; a deeper well showed its floor as a grey band)
        prism("UFC_LCD" if k == "5" else sname, lit, 0.0, 0.0065 if kd == "display" else d - 0.003, g, front=M_SCREEN,
              side=M_SCREEN); continue  # (its sides near black: M_SIDE read a pale 1-2 px rim, P1 <= 40 of 255)
    if kd == "grille":
        prism(f"item{k}", shape(it["shape"]), 0.0, 0.002, g); continue
    # (P1: no pale rim on the lamps, nor round the hydraulic plate's gauges: its traced notches' sides read 140-160)
    prism(f"item{k}", shape(it["shape"]), 0.0, d, g, side=M_SCREEN if kd == "lamp" or k == "12" else M_SIDE)
# buttons (their host's depth + 4 mm), knobs
for i, (x, y, X, Y, host) in enumerate(D["buttons"]):
    if host == "10": continue  # the HUD control panel's knobs' index marks, traced as buttons: the knobs draw their own
    # (their sides near black: the UFC's tilted face shows their up-facing sides, M_SIDE read pale wedges, P1's face 45-50)
    hd = D["items"][host]["depth"]; prism(f"btn{i}_{host}", rect([x, y, X, Y]), hd, hd + 0.004, grp(host, D["items"][host]), side=M_SCREEN)
# the MPDs' BRT / CONT rockers (P1: dark rockers at their bottom corners)
for i, (x, y, X, Y, host) in enumerate(D.get("rockers", [])):
    hd = D["items"][host]["depth"]; prism(f"rocker{i}_{host}", rect([x, y, X, Y]), hd, hd + 0.003, grp(host, D["items"][host]), side=M_SCREEN)
# Each display's power rocker at its top right corner, ON up (TO Fig 1-24; FO-3 draws all three, MPCD included), the
# size of the bottom ones: the switches the 3D cockpit works (tools/f15i/cockpit3d.py PWR_*), their page place and
# group handed on in PLACES. FO-3 at 150 dpi: the left MPD's 17 px in from its bezel's right edge and 27 px under its
# top, the right MPD's 14 / 26 px, the MPCD's 13 / 30 px (the drawing's own asymmetry kept).
POWER = {"MPD_L": (418.8, 653.7, "9L"), "MPD_R": (924.2, 652.5, "9R"), "MPCD": (656.7, 871.5, "20")}
POWER_PLACE = {}
for n_, (x, y, host) in POWER.items():
    hd, g_ = D["items"][host]["depth"], grp(host, D["items"][host])
    prism(f"pwr_{n_}", rect([x - 3.5, y - 9, x + 3.5, y + 9]), hd, hd + 0.003, g_, side=M_SCREEN)
    POWER_PLACE[n_] = [x, y, hd, g_]
def knob(i, x, y, r, g, hd, t):
    """P1: a black skirt, a knurled metal body t tall, a black cap with a white index line; its base hd proud"""
    prism(f"knob{i}_skirt", circ((x, y, r * 1.25), 20), hd, hd + 0.003, g, front=M_KNOB_CAP, side=M_KNOB_CAP)
    knurl = [(x + r * (1 if k % 2 else 0.9) * math.cos(math.pi * k / 12), y + r * (1 if k % 2 else 0.9) * math.sin(math.pi * k / 12)) for k in range(24)]
    prism(f"knob{i}_body", knurl, hd + 0.003, hd + 0.003 + t, g, front=M_KNOB, side=M_KNOB)
    prism(f"knob{i}_cap", circ((x, y, r * 0.8), 20), hd + 0.003 + t, hd + 0.005 + t, g, front=M_KNOB_CAP, side=M_KNOB_CAP)
    prism(f"knob{i}_index", rect([x - 0.6, y - r * 0.75, x + 0.6, y - r * 0.1]), hd + 0.005 + t, hd + 0.0054 + t, g, front=M_INDEX, side=M_INDEX)
# The HUD control panel (item 10; TO Fig 1-21): its black face 26 mm proud, under the knobs' bases, between its two feet
# (FO-3's outline: the feet's tops at page y 804.6, their inner edges at x 488.7 and 637.8); cockpit3d.py hud_panel
# prints its legends and builds its switches.
M_HUD_PANEL = _matte(mat("f15e_hud_panel", (0.011, 0.010, 0.010)))  # P1: near black, as the UFC's face over it
prism("hud_panel_face", [(454.5, 760), (673.5, 760), (673.5, 804.6), (637.8, 804.6), (637.8, 822), (488.7, 822), (488.7, 804.6), (454.5, 804.6)],
      0.0041, 0.026, "U", front=M_HUD_PANEL, side=M_SCREEN)
for i, (x, y, r) in enumerate(D["knobs"]):
    if i in (6, 7): continue  # the HUD panel's SYM and DAY / AUTO / NIGHT toggles (cockpit3d.py hud_panel)
    # the UFC's: on its body (item 5, 30 mm proud) above its foot; the row under it on the HUD panel, its bases 26 mm proud
    # (P1: their caps at its y 700-705 of 1420 x 950); the volume knobs (the two columns by the keypad) 2 cm tall
    knob(i, x, y, r, "U", 0.03 if y < 760 else 0.026, 0.008 if y not in (692.5, 742) else 0.020)
# the fuel quantity indicator's selector (FO-3's round knob at the foot of item 18, 18 px up to where P1 shows it among
# the photo face's labels: a tall chrome knob)
knob(len(D["knobs"]), 959, 1040, 10, grp("18", D["items"]["18"]), D["items"]["18"]["depth"], 0.020)
# The UFC's display: six windows, one a row of option buttons, divided by the bezel's dark bars (P1: ~16 px tall of a
# 28 px pitch, ~38/28/28 of 255, their top edges ~54; at P1's y 452-579 through the U fold, reviews 24, 25), from the
# glass to 1 mm proud of the bezel
ux0, uy0, ux1, uy1 = D["screens"]["UFC"]
for j, yy in enumerate((532.0, 557.0, 582.4, 606.5, 634.8)):
    # 11 px, near flush on the glass (P1: windows ~13 px, bars ~15 px; 14 px read 18 against windows of 8-10 at its y 436-565; 4 mm proud, their up-facing sides
    # covered the windows to ~8 px and read as wide slats, review 28)
    prism(f"ufc_row_bar{j}", rect([ux0, yy - 5.5, ux1, yy + 5.5]), 0.027, 0.0275, "U", front=M_UFC_BAR, side=M_UFC_BAR)
# (The UFC's top shelf is one band: P1 shows only a faint dip at its y 388, no step; review 25)
# its front edge a darker lip (P1: the pale band 380-404 of 1420 x 950, then ~77 of 255 to 412; the whole 30 mm shelf
# read pale to 410): a strip 2 page px high over its front 6 mm
M_UFC_LIP = mat("f15e_ufc_lip", (0.022, 0.022, 0.026))  # P1 65-76 of 255 at its y 402-411; 0.045 read 95
prism("ufc_shelf_lip", rect([453, 489.6, 670, 491.6]), 0.024, 0.0305, "U", front=M_UFC_LIP, side=M_UFC_LIP)
# FG_DECALS: item -> page box <- atlas box (px of the 4096 px jpg); the boxes centre the dial on its needle's pivot
# (cockpit3d.py main_panel), the needles' scales read off these dials.
def decal(name, pb, ab, d, g, ring=0.0, m=None):
    x0, y0, x1, y1 = pb; u0, v0, u1, v1 = ab
    bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap")
    def q(px, py): return (u0 + (px - x0) / (x1 - x0) * (u1 - u0)) / 4096, 1 - (v0 + (py - y0) / (y1 - y0) * (v1 - v0)) / 4096
    if ring:  # an annulus: the hole shows what is behind (the attitude ball)
        cx, cy, n, r = (x0 + x1) / 2, (y0 + y1) / 2, 32, DISCS.get(name[len("fgdecal_"):], DISC)
        outer = [(cx + (x1 - x0) / 2 * r * math.cos(2 * math.pi * k / n), cy + (y1 - y0) / 2 * r * math.sin(2 * math.pi * k / n)) for k in range(n)]
        inner = [(cx + ring * math.cos(2 * math.pi * k / n), cy + ring * math.sin(2 * math.pi * k / n)) for k in range(n)]
        vo = [bm.verts.new(flat(*p_, d)) for p_ in outer]; vi = [bm.verts.new(flat(*p_, d)) for p_ in inner]
        for k in range(n):
            f = bm.faces.new((vo[k], vo[k - 1], vi[k - 1], vi[k]))
            for l in f.loops:
                p_ = (outer + inner)[(vo + vi).index(l.vert)]; l[uvl].uv = q(*p_)
        # black out to the box's edge: the photo's bezel is cut away, and the ball (larger than the dial) must not show
        # (to a square: P1's standby attitude indicator has a square black case round its round bezel; review 25)
        def sq(k):
            a_ = 2 * math.pi * k / n; m_ = max(abs(math.cos(a_)), abs(math.sin(a_))); return math.cos(a_) / m_, math.sin(a_) / m_
        vb = [bm.verts.new(flat(cx + (x1 - x0) / 2 * sq(k)[0], cy + (y1 - y0) / 2 * sq(k)[1], d)) for k in range(n)]
        for k in range(n): bm.faces.new((vb[k], vb[k - 1], vo[k - 1], vo[k])).material_index = 1
    else:
        if name[len("fgdecal_"):] in ROUND:  # the dial alone: the photo's grey case left out, the panel's black shows
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            r = DISCS.get(name[len("fgdecal_"):], DISC)
            P = [(cx + (x1 - x0) / 2 * r * math.cos(-2 * math.pi * k / 32), cy + (y1 - y0) / 2 * r * math.sin(-2 * math.pi * k / 32)) for k in range(32)]
        else: P = [(x0, y0), (x0, y1), (x1, y1), (x1, y0)]
        vs = [bm.verts.new(flat(px, py, d)) for px, py in P]
        f = bm.faces.new(vs)
        for l in f.loops: l[uvl].uv = q(*P[vs.index(l.vert)])
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(m or M_FG)
    if ring: me.materials.append(M_SCREEN)  # near black: M_SIDE renders mid grey here (as the UFC row bars did)
    o = bpy.data.objects.new(name, me); sc.collection.objects.link(o); OBJ[name] = (o, g); return o
# The round gauges' photo faces cut to their black dial (DISC of the box's half size, 0.86 unless DISCS gives the dial's
# own edge in the photo): FlightGear's F-15C photos carry grey cases and bezel rings, P1's F-15E cases are black.
ROUND, DISC = {"23", "21", "28", "29", "16", "15", "22", "12a", "12b", "12c"}, 0.86
DISCS = {"23": 0.80, "28": 0.73, "29": 0.82, "16": 0.80, "22": 0.60}  # airspeed, AoA, VVI, cabin altitude, attitude (to the ball: the F-15C photo's pale bezel left out)
def gauge_box(c, h): return [c[0] - h, c[1] - h, c[0] + h, c[1] + h]
FG_DECALS = {  # name: (page box, atlas box, depth m, ring radius page px)
    "23": (gauge_box((234.5, 961), 31), gauge_box((3445, 1787), 255), 0.0128, 0),   # airspeed (KNOTS x100)
    "21": (gauge_box((396, 960), 36), gauge_box((1885, 1778), 245), 0.0128, 0),   # altimeter
    "28": (gauge_box((232, 1038), 37), gauge_box((2802, 885), 122), 0.0128, 0),   # angle of attack
    "29": (gauge_box((312, 1038), 36.5), gauge_box((3315, 2677), 125), 0.0128, 0),  # vertical velocity
    "16": (gauge_box((741.5, 1048), 38), gauge_box((2532, 885), 120), 0.0128, 0),   # cabin pressure altitude
    "15": (gauge_box((734, 960), 38), gauge_box((2928, 3307), 128), 0.0128, 0),   # clock
    "18": ([915, 956, 1011, 1085], [2675, 1535, 3055, 2050], 0.0128, 0),           # fuel quantity
    "22": (gauge_box((308, 962), 45), gauge_box((128, 3150), 125), 0.0128, 25),   # standby attitude: its bezel and roll scale, ball behind
    "26": ([170, 1146, 224, 1226], [2975, 2560, 3180, 2850], 0.0048, 0),          # pitch ratio
    "12a": (gauge_box((979, 785), 19), gauge_box((2330, 1798), 62), 0.0048, 0),   # hydraulic pressure: UTL
    "12b": (gauge_box((959, 837), 17), gauge_box((2330, 1798), 62), 0.0048, 0),   # PC1
    "12c": (gauge_box((1001, 837), 17), gauge_box((2330, 1798), 62), 0.0048, 0),   # PC2
}
for k, (pb, ab, d, ring) in FG_DECALS.items():
    decal(f"fgdecal_{k}", pb, ab, d, grp(k[:2], D["items"][k[:2]]), ring, M_FG_DIM if k == "18" else None)
# the glareshield: the panel's top edge (from the face polygons) carried forward to the windscreen
top = {}
for g in ("M", "U"):
    for p in D["faces"][g]:
        for x, y in p:
            if y < 700 and (round(x) not in top or y < top[round(x)]): top[round(x)] = y
xs = sorted(top); lip = [(x, top[x]) for x in xs[::6]] + [(xs[-1], top[xs[-1]])]
bm = bmesh.new(); rows = []
CF = D.get("coaming", "coaming_fit.json")
if MODE == "fold" and CF:  # P1's coaming silhouette (coamfit.py), already in the jet's frame: the hood's rim
    rim = [Vector((x, -z, y)) for x, y, z in json.load(open(CF))["rim"]]
    # The left lobe's end as P1 draws it (the symmetric rim averages it with the right one, P1's left is its own): a
    # rounded nose up to 2 cm further out at its middle (P1 (117-157, 640-760) of 1420 x 950)
    import numpy as np
    # The right lobe's own (P1 (1333-1384, 640-740)): a narrower nose, 1-2 cm further in. Offsets: m, + toward the centre.
    LOBE_H = [0.745, 0.757, 0.770, 0.784, 0.797, 0.810, 0.820, 0.830, 0.840]
    LOBE_DX = [0.008, 0.008, -0.004, -0.012, -0.018, -0.020, -0.018, -0.010, 0.0]
    RLOBE_DX = [0.044, 0.042, 0.038, 0.030, 0.020, 0.015, 0.012, 0.008, 0.0]
    def w(p): return min(1.0, max(0.0, (abs(p.x) - 0.42) / 0.04))  # 0 inboard of 0.42 m, 1 at the lobe's end
    def side(p): return 1.0 if p.x < 0 else -1.0  # toward the centre
    rim = [p + Vector((side(p) * float(np.interp(p.z, LOBE_H, LOBE_DX if p.x < 0 else RLOBE_DX)) * w(p), 0, 0))
           for p in rim]
    # P1's right coaming top stands 8-17 px over the symmetric rim between its x 1000 and 1250 of 1420 (review 24; the
    # left matches): those rim points lifted (m, by the rim's x; 0.735 mm a px at 0.67 m)
    # (and its crown right of the HUD's right post, x 970-1010, 3-5 px more: review 32)
    RLIFT_X = [0.136, 0.153, 0.170, 0.186, 0.203, 0.220, 0.236, 0.253, 0.269, 0.286, 0.302, 0.316, 0.329, 0.340, 0.351, 0.360, 0.369]
    RLIFT = [0.0, 0.0035, 0.005, 0.0059, 0.0074, 0.0081, 0.0088, 0.0088, 0.0088, 0.0085, 0.0085, 0.0095, 0.010, 0.0075, 0.004, 0.001, 0.0]
    rim = [p + Vector((0, 0, float(np.interp(p.x, RLIFT_X, RLIFT)) if p.x > 0 else 0.0)) for p in rim]
    # P1's left coaming top between its x 340 and 400 of 1420 stands 6-9 px under ours (review 29: its rounded top's
    # pale band starts at 439 / 433 / 430 at x 350 / 370 / 390, our edge 433 / 427 / 421): those rim points lowered
    LDROP_X = [-0.335, -0.31, -0.29, -0.27, -0.25, -0.225]
    LDROP = [0.0, 0.0035, 0.0050, 0.0062, 0.004, 0.0]
    rim = [p - Vector((0, 0, float(np.interp(p.x, LDROP_X, LDROP)) if p.x < 0 else 0.0)) for p in rim]
    # P1's left crown, from there to the HUD's left post (its x 460-560 of 1420), stands 3-18 px over ours (review 32;
    # rays: rim points 24-29): those rim points lifted (m, by the rim's x)
    LLIFT_X = [-0.235, -0.218, -0.203, -0.187, -0.17, -0.153, -0.136, -0.102]
    LLIFT = [0.0, 0.002, 0.006, 0.0095, 0.0105, 0.0125, 0.0065, 0.0]
    rim = [p + Vector((0, 0, float(np.interp(p.x, LLIFT_X, LLIFT)) if p.x < 0 else 0.0)) for p in rim]
    # and its flank above the lobe 5-19 px further in (P1 (1277-1338, 560-640)): pulled in, m by the rim's height
    RIN_H = [0.837, 0.845, 0.856, 0.868, 0.881, 0.894, 0.907, 0.921, 0.936]
    RIN = [0.0, 0.009, 0.013, 0.011, 0.0074, 0.0051, 0.0037, 0.002, 0.0]
    rim = [p - Vector((float(np.interp(p.z, RIN_H, RIN)) if p.x > 0.3 else 0.0, 0, 0)) for p in rim]
    # The hood's top runs forward from the rim along P1's line of sight (P1's camera, r_p1.json, Blender frame): seen
    # from the seat its silhouette is the rim, P1's traced edge. Rows: (m ahead, m below that line).
    P1_EYE = Vector((-0.0125, 5.3276, 1.1613))
    # Its outer lobes (P1 (87-123, 333-370)) are solid black down to the sill: under the outer 15 cm of the rim the hood
    # deepens from 6 to 18 cm, its ends closed; no lower than the canopy rail they sit on (RAIL_Z: P1's lobe feet,
    # (152, 752) and (1355, 752), cast onto the shell's rail: 0.71-0.72 m), or they hang past the rail over the sills.
    RAIL_Z = 0.715
    def deep(p, dz): return dz * (1 + 2 * min(1.0, max(0.0, (abs(p.x) - 0.33) / 0.15))) if dz < -0.03 else dz
    # each lobe's foot drawn in toward the panel under its nose (P1's edges lean in from y 700 to 750)
    for dy, dz in ((0.0, 0.0), (0.06, 0.0), (0.26, 0.0), (0.26, -0.06), (0.05, -0.06), (-0.004, -0.012)):
        row = []
        for p in rim:
            v = p + (p - P1_EYE) * (dy / (p - P1_EYE).y) + Vector((0, 0, deep(p, dz)))
            if dz < -0.03:
                v += Vector((side(p) * (0.06 if p.x < 0 else 0.20) * w(p), 0, 0)); v.z = max(v.z, min(p.z, RAIL_Z))
            row.append(bm.verts.new(v))
        rows.append(row)
    # the lobes' front rounded (P1: one smooth curve from the rim down to the foot; two flat strips read as hard facets
    # in the game, review 28): three rows between the foot row and the one under the rim, bowed toward the seat by
    # 15 % of their chord at the middle
    A_, B_ = rows[4], rows[5]; mid_rows = []
    for t in (0.25, 0.5, 0.75):
        row = []
        for va, vb in zip(A_, B_):
            ch = vb.co - va.co; m_ = va.co.lerp(vb.co, t); tw = P1_EYE - m_
            pp = tw - ch * (tw.dot(ch) / max(ch.length_squared, 1e-9))
            row.append(bm.verts.new(m_ + pp.normalized() * 0.6 * ch.length * t * (1 - t) if pp.length > 1e-6 else m_))
        mid_rows.append(row)
    rows = rows[:5] + mid_rows + rows[5:]
    lip = rim
else:
  for dy, dz in ((0.0, 0.004), (-0.02, 0.012), (0.06, 0.02), (0.26, -0.03), (0.26, -0.06), (0.0, -0.01)):
    rows.append([bm.verts.new(flat(x, y) + Vector((0, dy, dz))) for x, y in lip])
# P1's left lobe catches the sky on its rounded top edge: a pale lavender band (118-157 of 255) from its nose up to
# (230, 595) of 1420 x 950; the right lobe's stays dark (57). Here the strip just under the rim (the last row back to
# the rim) over rim points 3-10, which P1's camera puts on that band.
LIT = range(3, 10) if MODE == "fold" and CF else range(0)  # (the tone image below takes these faces over)
# (P1's coaming top between its x 310 and 400 of 1420 catches the sky: from the seat that band falls on the panel face's
# top band, in front of the hood (rays), so tex.py paints it; a lit strip under the rim read as a white streak)
# UVs: u the rim point (0 at the left end), v the row (0 the rim, 1 the rim again after the strip under it); the left
# nose's tone image (below) reads them
uvg = bm.loops.layers.uv.new("UVMap"); NR, NL = len(rows), len(lip) - 1
for j, (r0, r1) in enumerate(zip(rows, rows[1:] + rows[:1])):
    for i in range(len(lip) - 1):
        f = bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i]))
        for lo, (ui, vj) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))): lo[uvg].uv = (ui / NL, vj / NR)
        f.material_index = int(j == len(rows) - 1 and i in LIT)
        # P1's lobes darken toward the panel on both sides, smoothly: 40-48 of 255 at their outer ends, 14-21 inboard
        # (rays: |x| ~0.50 and ~0.42 m); flat they read 39-56 with a hard step where the foot faces took the shade
        # (review 25). Three tones by the face's |x|.
        ax_ = abs(f.calc_center_median().x)
        # its front between the HUD's lower bar and the UFC's shelf, seen over the shelf (rays: the front strips): P1 the
        # HUD's base, grey 77-103 of 255 at its (660-860, 366-378), ours read 35-47 (review 28)
        if MODE == "fold" and CF and j >= 4 and ax_ < 0.13: f.material_index = 7
        # (five tones, review 28: three read as hard-edged facets in the game; P1's body 18-63 of 255, p50 28)
        if MODE == "fold" and CF and f.material_index == 0 and ax_ > 0.30:
            f.material_index = 4 if ax_ < 0.435 else 5 if ax_ < 0.450 else 3 if ax_ < 0.465 else 6 if ax_ < 0.48 else 8
            # (its upper part only: below 0.86 m, P1's y ~600 by rays, P1 reads 13-36 and M_LOBE_1 matches)
            if f.material_index == 4 and f.calc_center_median().x < 0 and f.calc_center_median().z > 0.86: f.material_index = 10
# The hood's sky-lit rims (P1): the left lobe's rounded top from its end round its nose and down its flank (118-157 of
# 255 at its end, 120-180 over 6-8 px at its y 480-520; reviews 30, 31), the coaming's top right of the HUD (90-220 at
# its (960-1040, 378-386), review 30), the HUD's base between its posts (P1 ~90 at the rim to 61-73 at its (650-870,
# 376), ours a flat 104-112; review 30). The strip under the rim there takes a tone image by the UVs above: each face's
# own tone, lit toward the rim (v) and faded in and out along it (u), so no lit band ends on a hard edge.
# Knots along the rim: (rim point, how lit, its linear colour at the rim), linear between them; the left lobe's flank
# brighter than its end (P1 140-166 at its outer edge, rows 482-506; review 30)
# The left crown between the lobe and the HUD's post (rim points 22-29): P1 lit 100-190 at its edge to ~50 within 8 px
# of 1420 x 950, ours a flat 35 (review 32's crown)
_e, _f, _h, _r, _c = (0.12, 0.12, 0.14), (0.20, 0.20, 0.23), (0.06, 0.06, 0.066), (0.10, 0.10, 0.12), (0.09, 0.09, 0.09)
TONE_RIMS = [(0, 0, _e), (2, 1, _e), (9, 1, _e), (12, 1, _f), (15, 1, _f), (19, 0, _f), (20, 0, _c), (22, 1, _c),
             (29, 1, _c), (30.9, 0, _c), (31, 0, _h), (33, 1, _h),
             (44, 1, _h), (45.9, 0, _h), (46, 0, _r), (48, 1, _r), (54, 1, _r), (57, 0, _r)] if MODE == "fold" and CF else []
def rim_lit(u):
    if not TONE_RIMS: return 0.0, None
    k_ = [t[0] for t in TONE_RIMS]; w_ = float(np.interp(u, k_, [t[1] for t in TONE_RIMS], left=0, right=0))
    return w_, tuple(float(np.interp(u, k_, [t[2][c] for t in TONE_RIMS])) for c in range(3))
if TONE_RIMS:
    TONE = bpy.data.materials.new("f15e_glareshield_rim_lit"); TONE.use_nodes = True; _matte(TONE)
    base_ = {}
    for f in bm.faces:
        if len(f.loops) == 4 and abs(f.loops[0][uvg].uv.y - (NR - 1) / NR) < 1e-6:
            i_ = round(f.loops[0][uvg].uv.x * NL)
            if rim_lit(i_ + 0.5)[0] > 0 or rim_lit(i_)[0] > 0 or rim_lit(i_ + 1)[0] > 0:
                base_[i_] = f.material_index; f.material_index = 11
    TW, TH = NL * 4, NR * 8; px_ = np.zeros((TH, TW, 4)); px_[..., 3] = 1
    mats_ = (M_HOOD, M_HOOD_LIT, M_HOOD_SHADE, M_HOOD_MID, M_LOBE_1, M_LOBE_2, M_LOBE_4, M_HUD_BASE, M_LOBE_5, M_LOBE_END, M_LOBE_L1)
    for tx in range(TW):
        uf = (tx + 0.5) / TW * NL; m_ = mats_[base_.get(min(int(uf), NL - 1), 0)]
        m_ = M_LOBE_5 if m_ is M_HOOD_LIT else m_  # (the lobe's end under its old lit strip)
        bc = np.array(m_.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value[:3])
        w_, col = rim_lit(uf)
        for ty in range(TH):
            sv = min(1.0, max(0.0, (ty + 0.5) / TH * NR - (NR - 1)))  # 0 at the row under the rim, 1 at the rim
            c_ = bc + (np.array(col) - bc) * w_ * sv * sv if col else bc
            px_[ty, tx, :3] = np.where(c_ <= 0.0031308, c_ * 12.92, 1.055 * np.power(np.maximum(c_, 0), 1 / 2.4) - 0.055)
    im_ = bpy.data.images.new("f15e_glareshield_rim_lit", TW, TH); im_.pixels = px_.ravel().tolist(); im_.pack()
    t_ = TONE.node_tree.nodes.new("ShaderNodeTexImage"); t_.image = im_; t_.interpolation = 'Linear'; t_.extension = 'EXTEND'
    TONE.node_tree.links.new(t_.outputs["Color"], TONE.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
if MODE == "fold" and CF:
    for f_ in (bm.faces.new([r[0] for r in rows]), bm.faces.new([r[-1] for r in rows][::-1])): f_.material_index = 9  # the lobes' outer ends (darker: they face the sky, 0.0125 read as a pale facet at the nose)
me = bpy.data.meshes.new("glareshield"); bm.to_mesh(me); bm.free()
# shaded smooth (P1's lobes are round, flat facets read as pale planes at their noses; at 35 deg the game still showed
# them faceted, review 25), only edges over 80 deg kept sharp
for f_ in me.polygons: f_.use_smooth = True
me.set_sharp_from_angle(angle=math.radians(100))  # (the lobes' end caps smooth into their fronts too, review 28)
for m_ in (M_HOOD, M_HOOD_LIT, M_HOOD_SHADE, M_HOOD_MID, M_LOBE_1, M_LOBE_2, M_LOBE_4, M_HUD_BASE, M_LOBE_5, M_LOBE_END, M_LOBE_L1) + ((TONE,) if TONE_RIMS else ()): me.materials.append(m_)
o = bpy.data.objects.new("glareshield", me); sc.collection.objects.link(o); OBJ["glareshield"] = (o, "G" if MODE == "fold" and CF else "M")
# folding: each group's rigid move (Blender frame)
def about_x(py_hinge, deg, dy=0.0):
    h = flat(CX, py_hinge); return Matrix.Translation(Vector((0, dy, 0))) @ Matrix.Translation(h) @ Matrix.Rotation(math.radians(deg), 4, 'X') @ Matrix.Translation(-h)
FOLD = {"U": about_x(833, 28.8, -0.030),  # the UFC column: its display's rows and keypad rows on P1's (render through r_p1.json)
        "WL": about_x(1175, 32.0), "WR": about_x(1205, 32.0), "P": about_x(1100, 6.0),
        # the lower main panel: hinged under the MPDs, 7 cm deeper (fitL.py); the MPCD stands off it in its housing
        "L": about_x(HROW, FL["angle"], FL["dy"]),
        # the fire panel (item 8 and its label strip E3) stands proud of the face, its foot more than its top (P1: its
        # right side wall shows, its foot 18 px below the drawing's place where the MPD's buttons beside it agree)
        "F": about_x(FIRE_ROW, FIRE_TILT, -FIRE_OUT)}
FOLD["C"] = FOLD["L"] @ about_x(FL["mpcd_row"], FL["mpcd_angle"], -FL["mpcd_standoff"])
FOLD["R"] = FOLD["L"] @ Matrix.Translation(Vector((RDX * S, -0.001, -RDY * S)))  # in the lower face's plane, 1 mm proud
for g in ("WL", "WR", "P"): FOLD[g] = FOLD["R" if g == "WR" else "L"] @ FOLD[g]  # the knee panels and the pedestal hang from the lower panel (the right knee panel from its right group)
# The upper face (group M: both MPDs) turned about P1's camera centre. P1's camera (r_p1x2.json) was solved with the
# setup's canopy arch, which P1 does not show; the fitted groups (U, L, C, the P1-cast parts) took its error up, the
# level M did not: P1's MPD buttons sat 1.2 deg turned against ours (L+R buttons 12.4 px rms). Re-solving the camera's
# yaw / pitch / roll on the MPDs' 31 buttons alone gives P1_FIX (2.3 px rms); M is moved by Ro Rn^T about the camera,
# which puts it where that camera would see it (review 24, session 24).
P1_CAM = ((-0.012498, 1.161288, -5.327646), 1.978095, -16.411494, -0.260425)  # glTF pos, yaw, pitch, roll (deg)
P1_FIX = (-0.476703, -0.314115, -0.741789)
def cam_r(yaw, pitch, roll):  # work/h/cam.py's R (glTF): Ry Rx Rz
    return (Matrix.Rotation(math.radians(yaw), 3, 'Y') @ Matrix.Rotation(math.radians(pitch), 3, 'X')
            @ Matrix.Rotation(math.radians(roll), 3, 'Z'))
_Ro = cam_r(*P1_CAM[1:]); _Rn = cam_r(*(a + b for a, b in zip(P1_CAM[1:], P1_FIX)))
_A = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))  # glTF -> Blender
_C = _A @ Vector(P1_CAM[0])
QM = Matrix.Translation(_C) @ (_A @ _Ro @ _Rn.transposed() @ _A.transposed()).to_4x4() @ Matrix.Translation(-_C)
FOLD["M"] = about_x(PY0, TILT).inverted() @ QM @ about_x(PY0, TILT)  # the fold loop applies TILT after FOLD
if MODE == "fold" and os.environ.get("PLACES"):  # each group's page -> airframe move, for tools/f15i/cockpit3d.py
    MU0 = about_x(PY0, TILT)
    json.dump({"S": S, "CX": CX, "Y0": Y0, "Z0": Z0, "PY0": PY0, "HROW": HROW,
               "power": POWER_PLACE,
               "groups": dict({g: [list(r) for r in (MU0 @ FOLD.get(g, Matrix.Identity(4)))] for g in ("M", "U", "L", "R", "C", "WL", "WR", "P", "F")},
                          M0=[list(r) for r in MU0])},  # M0: the upper face unturned (parts placed at P1's pixels)
              open(os.environ["PLACES"], "w"))
if MODE == "fold":
    import numpy as np
    # The canopy bow's inner edge (x, y up, z ahead), a research render's input only (FG_BOW: sampled from the
    # setup's canopy, never committed). Without it items 1-3 are left out: cockpit3d.py hangs them on its own bow.
    bow = np.load(os.environ["FG_BOW"]) if os.environ.get("FG_BOW") else None
    for name, (o, g) in OBJ.items():
        if g in FOLD: o.matrix_world = FOLD[g] @ o.matrix_world
        if g not in ("B", "H", "G"): o.matrix_world = about_x(PY0, TILT) @ o.matrix_world
        if g == "B" and bow is None:
            o.hide_render = True; o.hide_viewport = True; continue
        if g == "B":  # on the canopy's bow: the item's page x scaled to the bow (0.75, the drawing's arc is wider), at that bow point
            vs = [o.matrix_world @ v.co for v in o.data.vertices]; c = sum(vs, Vector()) / len(vs)
            bx = c.x * 0.75; up = bow[bow[:, 1] > 1.0]; j = int(np.argmin(abs(up[:, 0] - bx))); P = up[j]
            # on the bow's frame, outside its inner edge (P1 shows the edge's top out of frame, so items 1-3 are too):
            # the item's centre moved out from the arch's centre by its half size (its foot on the edge), 2 cm toward the pilot
            ext = max(max(v.x for v in vs) - min(v.x for v in vs), max(v.z for v in vs) - min(v.z for v in vs)) / 2
            rd = Vector((P[0], 0, P[1] - 0.95)).normalized()
            tgt = Vector((P[0], -P[2] - 0.02, P[1])) + rd * ext
            o.matrix_world = Matrix.Translation(tgt - c) @ o.matrix_world
        if g == "H": o.hide_render = True; o.hide_viewport = True  # FO-3 draws the HUD at another scale: the combiner is hud.py's
    a_, b_ = flat(STEP[0], HROW), flat(STEP[1], HROW); MU = about_x(PY0, TILT); MLo = MU @ FOLD["L"]; MU = MU @ FOLD["M"]
    st = bpy.data.meshes.new("face_step"); st.from_pydata([MU @ a_, MU @ b_, MLo @ b_, MLo @ a_], [], [(0, 1, 2, 3)]); st.materials.append(M_SIDE)
    o = bpy.data.objects.new("face_step", st); sc.collection.objects.link(o)
    # the combiner from the photos (hudfit.py: P1's frame outline on the plane that also lands it on P2's), glTF -> Blender
    HO = [Vector((x, -z, y)) for x, y, z in json.load(open(D.get("hud", "hud_fit.json")))["outline"]]
    n = len(HO); c = sum(HO, Vector()) / n; nrm = (HO[1] - HO[0]).cross(HO[3] - HO[0]).normalized()
    if nrm.y > 0: nrm = -nrm  # toward the pilot
    # P1's frame: a thin wire up the upper sides (1.6 mm: P1 2-3 px of 1420 x 950), the top bar 6 mm, the posts 10-11 mm
    # (P1 15-16 px left, 18-20 right), the bottom 10-12 mm; each edge offset inward by its own width, the inner corners
    # where the offset edges meet. 8 mm deep.
    WID = [0.0016, 0.006, 0.006, 0.006, 0.0016, 0.011, 0.012, 0.010, 0.012, 0.010]  # edge (j-1, j), hud_fit.json's order
    # each edge's bar from the outline at its two ends (m, + inward): the lower bars hang below the outline at the
    # middle (P1: its lower edge 11 px under the fitted outline), on it at the corners (5, 8: P1's lower corners)
    # (at the lower corners 6 mm inward: P1's lower edge there 8 px over ours at its x 960-1000 and 520-535; review 32)
    ENDS = {6: (0.006, -0.008), 7: (-0.008, -0.008), 8: (-0.008, 0.006)}
    # P1's lower bars are grey channels 22-25 px deep running down into the HUD's base (core 85-120 of 255, a lit
    # lilac-grey inner face); ours were 13 px at 38 with the scene under them (review 29): they grow outward (m, at
    # their two ends; their inner edges and the glass stay), the extra hidden behind the UFC's shelf, in their own grey
    DROP = {6: (0.0, 0.045), 7: (0.045, 0.045), 8: (0.045, 0.0)}  # (none at the lower corners: there it stood out past the posts' feet as grey wedges)
    ex_ = (HO[1] - HO[0]).normalized(); ey_ = nrm.cross(ex_).normalized()
    P2 = [((p - c).dot(ex_), (p - c).dot(ey_)) for p in HO]
    OFF = [w + sum(ENDS.get(j, (0.0, 0.0))) / 2 for j, w in enumerate(WID)]  # each bar's inner edge (its mean, below)
    def offl(j):  # edge (j-1, j) moved inward to its bar's inner edge: point, direction
        (ax, ay), (bx, by) = P2[j - 1], P2[j]; dx, dy = bx - ax, by - ay; L = math.hypot(dx, dy); nx, ny = -dy / L, dx / L
        if nx * -ax + ny * -ay < 0: nx, ny = -nx, -ny
        return (ax + nx * OFF[j], ay + ny * OFF[j]), (dx / L, dy / L)
    INN = []
    for j in range(n):  # vertex j: edges (j-1, j) and (j, j+1)
        (p1, d1), (p2, d2) = offl(j), offl((j + 1) % n)
        den = d1[0] * d2[1] - d1[1] * d2[0]; t = ((p2[0] - p1[0]) * d2[1] - (p2[1] - p1[1]) * d2[0]) / den
        q = (p1[0] + d1[0] * t, p1[1] + d1[1] * t); w = max(WID[j], WID[(j + 1) % n])
        if math.hypot(q[0] - P2[j][0], q[1] - P2[j][1]) > 2.5 * w:
            # two nearly straight edges of different widths (the sides' wire meeting the posts): their miter runs far
            # off the frame as a thin rod; the glass steps there with the frame: each edge's inner point at the vertex
            for e_ in (j, (j + 1) % n):
                (pp, _) = offl(e_); INN.append(c + ex_ * (P2[j][0] + pp[0] - P2[e_ - 1][0]) + ey_ * (P2[j][1] + pp[1] - P2[e_ - 1][1]))
            continue
        INN.append(c + ex_ * q[0] + ey_ * q[1])
    # The frame: one bar per edge at its own width (a mitred inner edge thickened the thin upper wire toward the posts);
    # the posts (edges 5, 9) inward of the wire's line, wider than it, as P1 shows them. Each bar runs on past its ends
    # by half its width, so the corners close (not past the lower corners: there the bars meet on the outline).
    bm = bmesh.new()
    # The upper wires and the top bar (edges 0-4) are one piece, its two corners rounded as P1 shows them (~8 px of
    # 1420 x 950, 6 mm outside; 2 mm inside): (outer, inner) points along it, the inner corners the offset edges' miters.
    V = [np.array(p) for p in P2]; I2 = {j: np.array(offl(j)[0]) for j in range(n)}
    def fillet(v, a, b, r):  # the corner a-v-b rounded, 9 points
        ua, ub = ((k_ - v) / np.linalg.norm(k_ - v) for k_ in (a, b))
        tl = r / math.tan(math.acos(np.clip(ua @ ub, -1, 1)) / 2)
        return [(1 - t) ** 2 * (v + ua * tl) + 2 * t * (1 - t) * v + t * t * (v + ub * tl) for t in np.linspace(0, 1, 9)]
    def miter(v):  # where the inner edges of (v-1, v) and (v, v+1) meet
        (p1, d1), (p2, d2) = offl(v), offl(v + 1)
        return np.array(p1) + np.array(d1) * ((p2[0] - p1[0]) * d2[1] - (p2[1] - p1[1]) * d2[0]) / (d1[0] * d2[1] - d1[1] * d2[0])
    M4 = [miter(v) for v in range(4)]; w0, w4 = I2[0], I2[4] + V[4] - V[3]  # (the wires' inner ends at the posts)
    line = [(V[9], w0), *zip(fillet(V[0], V[9], V[1], 0.006), fillet(M4[0], w0, M4[1], 0.002)), (V[1], M4[1]), (V[2], M4[2]),
            *zip(fillet(V[3], V[2], V[4], 0.006), fillet(M4[3], M4[2], w4, 0.002)), (V[4], w4)]
    rows_ = [[bm.verts.new(c + ex_ * q_[0] + ey_ * q_[1] + nrm * h_) for h_ in (0.0, 0.008) for q_ in pair] for pair in line]
    for r0, r1 in zip(rows_, rows_[1:]):
        for a_, b_ in ((0, 1), (1, 3), (3, 2), (2, 0)): bm.faces.new((r0[a_], r0[b_], r1[b_], r1[a_]))
    for j in range(n):
        if j < 5: continue
        (ax, ay), (bx, by) = P2[j - 1], P2[j]; L = math.hypot(bx - ax, by - ay); dx, dy = (bx - ax) / L, (by - ay) / L
        nx, ny = -dy, dx
        if nx * -ax + ny * -ay < 0: nx, ny = -nx, -ny
        # no bar runs on past the lower corners (5, 8)
        oa, ob = ENDS.get(j, (0.0, 0.0)); da, db = DROP.get(j, (0.0, 0.0))
        ea = 0.0 if (j - 1) % n in (5, 8) else WID[j] / 2; eb = 0.0 if j in (5, 8) else WID[j] / 2
        quad = [(ax - dx * ea + nx * (oa - da), ay - dy * ea + ny * (oa - da)), (bx + dx * eb + nx * (ob - db), by + dy * eb + ny * (ob - db)),
                (bx + dx * eb + nx * (ob + WID[j]), by + dy * eb + ny * (ob + WID[j])),
                (ax - dx * ea + nx * (oa + WID[j]), ay - dy * ea + ny * (oa + WID[j]))]
        a, b, ib, ia = (c + ex_ * u + ey_ * v for u, v in quad)
        z_ = 0.0012 if j in DROP else 0.0  # (the grey lower bars' ends behind the posts' feet)
        q = [bm.verts.new(p + nrm * (t - z_)) for t in (0.0, 0.008) for p in (a, b, ib, ia)]
        # (the lower bars' sides in the hood's dark: P1's bars carry a dark line along both edges, review 32)
        for fi, f in enumerate(((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0))):
            bm.faces.new([q[i] for i in f]).material_index = int(j in DROP and fi < 2)
    # P1's lower inner corners carry a gusset: the posts' inner edges end 13-14 px of 1420 x 950 over the bars' and meet
    # them by a chamfer (review 25); a triangle 16 mm up the post, 14 mm along the bar
    for v_, (la, lb) in ((5, (0.016, 0.014)), (8, (0.014, 0.016))):
        (p1, d1), (p2, d2) = offl(v_), offl((v_ + 1) % n)
        den = d1[0] * d2[1] - d1[1] * d2[0]; t = ((p2[0] - p1[0]) * d2[1] - (p2[1] - p1[1]) * d2[0]) / den
        q = (p1[0] + d1[0] * t, p1[1] + d1[1] * t)
        tri = [np.array(q), np.array(q) - np.array(d1) * la, np.array(q) + np.array(d2) * lb]
        up, bar = (1, 2) if v_ == 5 else (2, 1)
        tri[up] = tri[up] + (tri[up] - tri[bar]) * 0.25; tri[0] = tri[0] - (tri[bar] - tri[0]) * 0.25  # (its side behind the post)
        tri = [c + ex_ * u + ey_ * w for u, w in tri]
        g_ = [bm.verts.new(p + nrm * (t - 0.0024)) for t in (0.0, 0.008) for p in tri]  # (behind the bars' faces)
        for f in ((0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)): bm.faces.new([g_[i] for i in f])
    me = bpy.data.meshes.new("hud_frame"); bm.to_mesh(me); bm.free(); me.materials.append(M_HOOD); me.materials.append(M_HUD_LOW)
    gl_ = bpy.data.meshes.new("HUD_glass3"); gl_.from_pydata(INN, [], [tuple(range(len(INN)))]); gl_.materials.append(M_GLASS)  # the frame's inner edge: the HUD drawn on it stays inside the frame
    og = bpy.data.objects.new("HUD_glass3", gl_); sc.collection.objects.link(og); og.hide_render = True  # see-through: not drawn in workbench
    o = bpy.data.objects.new("hud_frame", me); sc.collection.objects.link(o)
if OUT != "-":
    if "HUD_glass3" in bpy.data.objects:  # the game's combiner is the photos' (cockpit3d.gd finds it as HUD_glass)
        bpy.data.objects.remove(bpy.data.objects["HUD_glass"]); bpy.data.objects["HUD_glass3"].hide_render = False
        bpy.data.objects["HUD_glass3"].name = "HUD_glass"
    for o in sc.objects: o.select_set(o.type == 'MESH' and not o.hide_render)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, export_yup=True)
def imp(p, hide=(), keep=None):
    before = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=p)
    for o in set(bpy.data.objects) - before:
        n = o.name + "|" + (o.parent.name if o.parent else "")
        if any(re.search(h, n) for h in hide) or (keep and not any(k in o.name for k in keep)): o.hide_render = True
for rj in RENDERS:
    R = json.load(open(rj))
    if R.get("fg") and not any(o.name.startswith("aces2") for o in bpy.data.objects):
        imp(os.path.join(FG_DIR, "cockpit_fg.glb"), R.get("hide_fg", []))
        if R.get("ext"): imp(os.path.join(FG_DIR, "f15i.glb"), keep=["canopy"])
        for o in bpy.data.objects:
            if o.type == 'MESH' and (o.name.startswith("pilot") or o.name == "cockpit"): o.hide_render = True
    cam = bpy.data.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if cam.name not in sc.collection.objects: sc.collection.objects.link(cam)
    sc.camera = cam; cd = cam.data; cd.clip_start = 0.02; cd.clip_end = 50
    if "ortho" in R:
        x0, y0, x1, y1, k = R["ortho"]; cd.type = 'ORTHO'; cd.ortho_scale = max(x1 - x0, y1 - y0) * S
        c = flat((x0 + x1) / 2, (y0 + y1) / 2); cam.location = (c.x, Y0 - 1.0, c.z); cam.rotation_euler = (math.radians(90), 0, 0)
        cd.shift_x = cd.shift_y = 0; W, H = int((x1 - x0) * k), int((y1 - y0) * k)
    else:
        cd.type = 'PERSP'; x, y, z = R["pos"]
        # cam.py's camera (glTF: R = Ry(yaw) Rx(pitch) Rz(roll), the camera's axes, looking -z) in Blender's frame
        yw, pt, rl = (math.radians(R.get(k, 0)) for k in ("yaw", "pitch", "roll"))
        Rg = Matrix.Rotation(yw, 3, 'Y') @ Matrix.Rotation(pt, 3, 'X') @ Matrix.Rotation(rl, 3, 'Z')
        C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
        cam.matrix_world = Matrix.Translation(Vector((x, -z, y))) @ (C @ Rg).to_4x4()
        if "look" in R:
            lx, ly, lz = R["look"]; q = (Vector((lx, -lz, ly)) - cam.location).to_track_quat('-Z', 'Y')
            cam.matrix_world = Matrix.Translation(cam.location) @ q.to_matrix().to_4x4()
        W, H = R["w"], R["h"]; cd.sensor_fit = 'HORIZONTAL'; cd.sensor_width = 36; cd.lens = R["f_px"] * 36 / W
        cd.shift_x = (W / 2 - R["cx"]) / W; cd.shift_y = (R["cy"] - H / 2) / W
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = W, H, 100
    sc.render.engine = 'BLENDER_WORKBENCH'; sh = sc.display.shading
    sh.light = R.get("light", 'STUDIO'); sh.color_type = R.get("color", 'TEXTURE'); sh.show_object_outline = R.get("outline", False)
    sh.show_shadows = R.get("shadows", True); sh.show_cavity = False
    sc.render.film_transparent = R.get("transparent", False)
    sc.view_settings.view_transform = 'Raw' if R.get("color") == "OBJECT" else 'Standard'
    sc.display.render_aa = 'OFF' if R.get("color") == "OBJECT" else 'FXAA'
    sc.render.dither_intensity = 0.0
    for o in R.get("hide", []):
        if o in bpy.data.objects: bpy.data.objects[o].hide_render = True
    if R.get("color") == "OBJECT":
        ids = {}
        for i, o in enumerate(sorted(OBJ)):
            c = (i + 1, (i * 7 + 1) % 256, 200); OBJ[o][0].color = (c[0] / 255, c[1] / 255, c[2] / 255, 1); ids[o] = c
        json.dump(ids, open(R["out"] + ".ids.json", "w"))
    if not sc.world: sc.world = bpy.data.worlds.new("w")
    sc.world.color = R.get("bg", (0.75, 0.78, 0.82))
    sc.render.filepath = R["out"]; bpy.ops.render.render(write_still=True)
if os.environ.get("DUMP"):  # every object's world centroid, glTF frame (x, y up, -z ahead)
    cen = {}
    for o in sc.objects:
        if o.type == 'MESH' and len(o.data.vertices):
            v = sum((o.matrix_world @ p.co for p in o.data.vertices), Vector()) / len(o.data.vertices); cen[o.name] = [v.x, v.z, -v.y]
    json.dump(cen, open(os.environ["DUMP"], "w"))
