# Shared Blender helpers for adding a plane (docs/adding-a-plane.md): rigging a downloaded model for the game, its
# skin and markings, and modelling / rendering a cockpit panel with the game's cockpit camera. Plane-specific data
# lives in the plane's own scripts (e.g. tools/f35i/rig.py, tools/f35i/cockpit3d.py), which import this:
#
#   sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "plane")); import kit
#
# Coordinates are Blender's (Z up, nose +Y, metres); the glTF export turns them into the game's (+Y up, nose -Z).
import json
import math
import os

import bmesh
import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Euler, Matrix, Vector


def scene():
    return bpy.context.scene


def deselect():
    for x in bpy.context.selected_objects:
        x.select_set(False)


# --- import and cut a model ----------------------------------------------------------------------------------

def normalise(src, length, nose_minus_y=True):
    """Import a glTF, flatten its hierarchy and bake every mesh to world coordinates: `length` m long, nose +Y,
    wheels on z = 0, centred. Returns {mesh name without "Object_": object}."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in scene().objects if o.type == 'MESH']
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
    for o in [o for o in scene().objects if o.type != 'MESH']:
        bpy.data.objects.remove(o)
    pts = [o.matrix_world @ v.co for o in meshes for v in o.data.vertices]
    mn, mx = Vector(map(min, *pts)), Vector(map(max, *pts))
    k = length / (mx.y - mn.y)
    turn = Matrix.Rotation(math.pi, 4, 'Z') if nose_minus_y else Matrix.Identity(4)
    m = Matrix.Scale(k, 4) @ turn @ Matrix.Translation((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z))
    for o in meshes:
        o.data.transform(m @ o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    return {o.name.removeprefix("Object_"): o for o in meshes}


def import_ac(path, matrix=None, prefix="", groups=None, lines_out=None):
    """An AC3D file (FlightGear's model format) as one Blender mesh object per AC `poly` object (named `prefix` +
    its AC name), in Blender's frame: AC x aft, y up, z left -> Blender x right, y forward (nose +Y), z up, then
    `matrix`. Materials per (AC material, texture): the texture as base colour (looked up next to the file),
    two-sided surfaces (flag 0x20) without backface culling, smooth surfaces (0x10) smooth with the object's crease
    angle. Lines are skipped. Returns {AC name: object} (a later object of the same name replaces the earlier);
    `groups`, a dict, gets {AC name: [the AC names of the meshes in it and under it]}; `lines_out`, a dict, gets
    {AC name: its two points} of each object that is a line alone (FlightGear's axis objects), in the same frame."""
    to_b = Matrix(((0, 0, -1, 0), (-1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
    if matrix is not None:
        to_b = Matrix(matrix) @ to_b
    lines = open(path, encoding="latin-1").read().split("\n")
    mats = [ln for ln in lines if ln.startswith("MATERIAL")]
    folder = os.path.dirname(path)
    cache, out = {}, {}

    def material_for(mi, tex, two_sided):
        key = (mi, tex, two_sided)
        if key not in cache:
            tok = mats[mi].split() if mi < len(mats) else []
            rgb = tuple(float(x) for x in tok[tok.index("rgb") + 1:tok.index("rgb") + 4]) if "rgb" in tok else (1, 1, 1)
            trans = float(tok[tok.index("trans") + 1]) if "trans" in tok else 0.0
            img = None
            if tex:
                f = os.path.join(folder, tex)
                img = bpy.data.images.load(f, check_existing=True) if os.path.exists(f) else None
            m = material(f"ac_{os.path.basename(tex or 'plain')}_{mi}{'_2s' if two_sided else ''}", rgb,
                         image=img, alpha=(1 - trans) if trans > 0 else None)
            m.use_backface_culling = not two_sided
            cache[key] = m
        return cache[key]

    i = 0

    def read_object(parent_mw):
        nonlocal i
        i += 1
        name, tex, loc, rot, crease = "", None, Vector(), Matrix.Identity(3), 30.0
        verts, faces = [], []
        while i < len(lines):
            tok = lines[i].split()
            i += 1
            if not tok:
                continue
            k = tok[0]
            if k == "name":
                name = lines[i - 1].split('"')[1]
            elif k == "data":
                i += 1  # one line of data (as written by the exporters)
            elif k == "texture":
                tex = lines[i - 1].split('"')[1]
            elif k == "loc":
                loc = Vector(map(float, tok[1:4]))
            elif k == "rot":
                rot = Matrix([list(map(float, tok[1 + r * 3:4 + r * 3])) for r in range(3)]).transposed()
            elif k == "crease":
                crease = float(tok[1])
            elif k == "numvert":
                n = int(tok[1])
                verts = [Vector(map(float, lines[i + j].split()[:3])) for j in range(n)]
                i += n
            elif k == "numsurf":
                for _ in range(int(tok[1])):
                    flags = int(lines[i].split()[1], 16)
                    i += 1
                    mi = 0
                    while not lines[i].startswith("refs"):
                        if lines[i].startswith("mat"):
                            mi = int(lines[i].split()[1])
                        i += 1
                    n = int(lines[i].split()[1])
                    refs = [lines[i + 1 + j].split() for j in range(n)]
                    i += 1 + n
                    if flags & 0xF == 0 and n >= 3:
                        faces.append(([int(r[0]) for r in refs], [(float(r[1]), float(r[2])) for r in refs],
                                      material_for(mi, tex, bool(flags & 0x20)), bool(flags & 0x10)))
            elif k == "kids":
                mw = parent_mw @ Matrix.Translation(loc) @ rot.to_4x4()
                if faces:
                    out[name] = _ac_mesh(prefix + name, verts, faces, to_b @ mw, crease)
                elif lines_out is not None and len(verts) == 2:
                    lines_out[name] = [to_b @ mw @ v for v in verts]
                under = [name] if faces else []
                for _ in range(int(tok[1])):
                    under += read_object(mw)
                if groups is not None:
                    groups[name] = under
                return under
        return []

    while i < len(lines) and not lines[i].startswith("OBJECT"):
        i += 1
    read_object(Matrix.Identity(4))
    return out


def _ac_mesh(name, verts, faces, mw, crease):
    bm = bmesh.new()
    bv = [bm.verts.new(mw @ v) for v in verts]
    uv = bm.loops.layers.uv.new("UVMap")
    slots = []
    for idx, uvs, mat, smooth in faces:
        if len(set(idx)) < 3:
            continue
        try:
            f = bm.faces.new([bv[j] for j in idx])
        except ValueError:  # a duplicate face
            continue
        for loop, t in zip(f.loops, uvs):
            loop[uv].uv = t
        if mat not in slots:
            slots.append(mat)
        f.material_index = slots.index(mat)
        f.smooth = smooth
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in slots:
        me.materials.append(m)
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    me.set_sharp_from_angle(angle=math.radians(crease))
    return o


def bisect(objs, region, co, no):
    """Cut the faces of `objs` whose centre passes `region` with the plane (co, no)."""
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        faces = [f for f in bm.faces if region(f.calc_center_median())]
        if faces:
            geom = list({v for f in faces for v in f.verts}) + list({e for f in faces for e in f.edges}) + faces
            bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no)
        bm.to_mesh(o.data)
        bm.free()


def extract(objs, test, name):
    """A new object of the faces of `objs` whose centre passes `test` (removed from `objs`)."""
    parts = []
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        sel = [f for f in bm.faces if test(f.calc_center_median())]
        if not sel:
            bm.free()
            continue
        for f in bm.faces:
            f.select = f in sel
        bm.to_mesh(o.data)
        bm.free()
        bpy.context.view_layer.objects.active = o
        deselect()
        o.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.separate(type='SELECTED')
        bpy.ops.object.mode_set(mode='OBJECT')
        parts += [x for x in bpy.context.selected_objects if x is not o]
    return join(parts, name)


def extract_loose(objs, test, name):
    """A new object of the loose parts (connected pieces) of `objs` whose bounds (min, max) pass `test` (removed from
    `objs`); None when none does."""
    parts = []
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bm.verts.ensure_lookup_table()
        keep, seen = set(), set()
        for v in bm.verts:
            if v.index in seen:
                continue
            island, stack = [], [v]
            seen.add(v.index)
            while stack:
                a = stack.pop()
                island.append(a)
                for e in a.link_edges:
                    b = e.other_vert(a)
                    if b.index not in seen:
                        seen.add(b.index)
                        stack.append(b)
            cos = [a.co for a in island]
            if test(Vector(map(min, *cos)), Vector(map(max, *cos))):
                keep.update(a.index for a in island)
        sel = [f for f in bm.faces if all(v.index in keep for v in f.verts)]
        for f in bm.faces:
            f.select = f in sel
        bm.to_mesh(o.data)
        bm.free()
        if not sel:
            continue
        bpy.context.view_layer.objects.active = o
        deselect()
        o.select_set(True)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.separate(type='SELECTED')
        bpy.ops.object.mode_set(mode='OBJECT')
        parts += [x for x in bpy.context.selected_objects if x is not o]
    return join(parts, name) if parts else None


def cavity(name, doors, depth, m):
    """The bay behind `doors` (cut skin): their faces raised `depth` as its roof, walls down to the hole's edge."""
    bm = bmesh.new()
    for d in doors:
        bm.from_mesh(d.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    floor = list(bm.faces)
    out = bmesh.ops.extrude_face_region(bm, geom=floor)
    bmesh.ops.translate(bm, vec=(0, 0, depth), verts=[v for v in out["geom"] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.delete(bm, geom=floor, context='FACES_ONLY')  # the doors themselves close the bay
    for f in bm.faces:
        f.material_index = 0
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    o.data.materials.append(m)
    return o


def join(objs, name):
    objs = [o for o in objs if o is not None]
    if not objs:
        raise SystemExit(f"no geometry for {name}")
    deselect()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


def bake_transforms(objs):
    """Apply object transforms so the meshes are in world coordinates (primitives keep theirs on the object)."""
    for o in objs:
        deselect()
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def decimate(o, ratio):
    d = o.modifiers.new("dec", 'DECIMATE')
    d.ratio = ratio
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="dec")


# --- materials and images ------------------------------------------------------------------------------------

def material(name, colour, metallic=0.0, roughness=0.5, image=None, clip=False, grain=0.0, holdout=False, alpha=None,
             wear=0.0, coat=0.0, emission=None):
    """A Principled material; `image` drives the colour (and with `clip` the alpha cutout); `grain` a fine paint
    bump; `holdout` a transparent hole in renders; `alpha` blended glass; `wear` mottled roughness / colour and
    rubbed-light edges (Cycles pointiness); `coat` a clear coat (display glass); `emission` (rgb, strength)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    if holdout:
        nt.nodes.clear()
        nt.links.new(nt.nodes.new("ShaderNodeHoldout").outputs[0], nt.nodes.new("ShaderNodeOutputMaterial").inputs[0])
        return m
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*colour, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = roughness
    if alpha is not None:
        b.inputs["Alpha"].default_value = alpha
        m.blend_method = 'BLEND'
    if image is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = image
        nt.links.new(tex.outputs["Color"], b.inputs["Base Color"])
        if clip:
            nt.links.new(tex.outputs["Alpha"], b.inputs["Alpha"])
            m.blend_method = 'CLIP'
        nt.nodes.active = tex
    if coat:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.03
    if emission is not None:
        b.inputs["Emission Color"].default_value = (*emission[0], 1.0)
        b.inputs["Emission Strength"].default_value = emission[1]
    if wear and image is None:
        # Mottled roughness and colour (a large noise), and edges rubbed lighter (convex pointiness).
        mot = nt.nodes.new("ShaderNodeTexNoise")
        mot.inputs["Scale"].default_value = 18.0
        mot.inputs["Detail"].default_value = 6.0
        rr = nt.nodes.new("ShaderNodeMapRange")
        rr.inputs["To Min"].default_value = roughness - 0.12 * wear
        rr.inputs["To Max"].default_value = min(1.0, roughness + 0.12 * wear)
        nt.links.new(mot.outputs["Fac"], rr.inputs["Value"])
        nt.links.new(rr.outputs["Result"], b.inputs["Roughness"])
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        edge = nt.nodes.new("ShaderNodeMapRange")
        edge.inputs["From Min"].default_value = 0.52
        edge.inputs["From Max"].default_value = 0.62
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = 'RGBA'
        mix.inputs["A"].default_value = (*[c * (0.92 + 0.0 * wear) for c in colour], 1.0)
        mix.inputs["B"].default_value = (*[min(1.0, c * (1.0 + 2.2 * wear) + 0.03 * wear) for c in colour], 1.0)
        nt.links.new(geo.outputs["Pointiness"], edge.inputs["Value"])
        nt.links.new(edge.outputs["Result"], mix.inputs["Factor"])
        nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
    if grain:
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 900.0
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = grain
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def painted_metal(name, colour, rough, wear, k, blotch=0.6, image=None):
    """A cockpit's worn paint for a baked atlas: black-grey paint in patches of more and less wear, fine scratches, the edges
    rubbed to the metal, dust on what faces up; `blotch` how
    far the patches differ. `k` the model's scale to its real size under the baking. `image`: the paint is this picture (a
    drawn panel, on the UV layer f35i/cockpit3d.py bake_atlas keeps as "page") times `colour`."""
    m = material(name, colour, roughness=rough)
    nt = m.node_tree
    new, link, bsdf = nt.nodes.new, nt.links.new, nt.nodes["Principled BSDF"]

    def noise(scale, detail=6.0, stretch=None):
        t = new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value, t.inputs["Detail"].default_value = scale, detail
        src = geo.outputs["Position"]
        if stretch:
            v = new("ShaderNodeVectorMath")
            v.operation = 'MULTIPLY'
            v.inputs[1].default_value = stretch
            link(src, v.inputs[0])
            src = v.outputs["Vector"]
        link(src, t.inputs["Vector"])
        return t.outputs["Fac"]

    def ramp(x, a, b, lo=0.0, hi=1.0):
        t = new("ShaderNodeMapRange")
        for i, val in zip(("From Min", "From Max", "To Min", "To Max"), (a, b, lo, hi)):
            t.inputs[i].default_value = val
        link(x, t.inputs["Value"])
        return t.outputs["Result"]

    def op(kind, x, y):
        t = new("ShaderNodeMath")
        t.operation = kind
        for i, val in enumerate((x, y)):
            if isinstance(val, (int, float)):
                t.inputs[i].default_value = val
            else:
                link(val, t.inputs[i])
        return t.outputs["Value"]

    def mix(f, a, b):
        t = new("ShaderNodeMix")
        t.data_type = 'RGBA'
        link(f, t.inputs["Factor"])
        for i, val in (("A", a), ("B", b)):
            if isinstance(val, tuple):
                t.inputs[i].default_value = (*val, 1.0)
            else:
                link(val, t.inputs[i])
        return t.outputs["Result"]

    geo, bev = new("ShaderNodeNewGeometry"), new("ShaderNodeBevel")
    bev.samples, bev.inputs["Radius"].default_value = 8, 0.0016 / k
    dot = new("ShaderNodeVectorMath")
    dot.operation = 'DOT_PRODUCT'
    link(bev.outputs["Normal"], dot.inputs[0])
    link(geo.outputs["Normal"], dot.inputs[1])
    edge = op('MULTIPLY', ramp(dot.outputs["Value"], 0.985, 0.86), ramp(noise(70 * k), 0.46, 0.64))
    patch = noise(11 * k, 8.0)
    scratch = op('MULTIPLY', op('MULTIPLY', ramp(noise(1.0, 2.0, (900 * k, 60 * k, 130 * k)), 0.70, 0.78), ramp(patch, 0.50, 0.66)), 0.45)
    chips = ramp(noise(160 * k, 3.0), 0.735, 0.76)
    bare = op('MULTIPLY', op('MAXIMUM', op('MAXIMUM', edge, scratch), op('MULTIPLY', chips, 0.5)), wear)
    lo, hi = (tuple(c * (1 + q * blotch) for c in colour) for q in (-0.35, 0.45))
    if image is not None:
        tex, page = new("ShaderNodeTexImage"), new("ShaderNodeUVMap")
        tex.image, tex.extension, page.uv_map = image, 'EXTEND', "page"
        link(page.outputs["UV"], tex.inputs["Vector"])
        tones = []
        for tone in (lo, hi):
            v = new("ShaderNodeVectorMath")
            v.operation = 'MULTIPLY'
            v.inputs[1].default_value = tone
            link(tex.outputs["Color"], v.inputs[0])
            tones.append(v.outputs["Vector"])
        lo, hi = tones
    paint = mix(ramp(patch, 0.32, 0.68), lo, hi)
    sep = new("ShaderNodeSeparateXYZ")
    link(geo.outputs["Normal"], sep.inputs["Vector"])
    dust = op('MULTIPLY', op('MULTIPLY', ramp(sep.outputs["Z"], 0.2, 1.0, 0.25, 1.0), ramp(noise(26 * k), 0.45, 0.72)), 0.28 * wear * blotch)
    link(mix(bare, mix(dust, paint, (0.085, 0.080, 0.070)), (0.170, 0.172, 0.178)), bsdf.inputs["Base Color"])
    link(op('SUBTRACT', ramp(patch, 0.3, 0.7, rough + 0.08, rough - 0.08), op('MULTIPLY', bare, 0.22)), bsdf.inputs["Roughness"])
    return m


# The light a face open to the whole canopy takes, of bake_canopy_fill's sky: the fill's 1.0 in the game.
FILL_OPEN = 0.55
FILL_SAMPLES = 128
FILL_SOFT = 0.8  # the shade as the eye sees it: at 1.0 half the panel falls under a seventh of the open sky's light


def bake_canopy_fill(objs, px, k):
    """The daylight through the canopy on `objs`' shared atlas (their one material; `px` its size, `k` the model's scale
    to its real size), baked in Cycles with the scene's other objects as its shade: the sky's light, brighter overhead
    than at the horizon and dim from the ground. Its product with the paint (the material's image `cockpit_colour`) is
    the material's emission."""
    sc, m = scene(), objs[0].data.materials[0]
    nt = m.node_tree
    world = bpy.data.worlds.new("canopy")
    world.use_nodes = True
    wn = world.node_tree
    at, sep, ramp = (wn.nodes.new("ShaderNode" + t) for t in ("TexCoord", "SeparateXYZ", "ValToRGB"))
    wn.links.new(at.outputs["Generated"], sep.inputs["Vector"])
    half = wn.nodes.new("ShaderNodeMapRange")  # the direction's height -1 to 1 along the ramp
    half.inputs["From Min"].default_value = -1.0
    wn.links.new(sep.outputs["Z"], half.inputs["Value"])
    wn.links.new(half.outputs["Result"], ramp.inputs["Fac"])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.46, (0.22, 0.22, 0.22, 1)
    e[1].position, e[1].color = 1.0, (1.25, 1.25, 1.25, 1)
    mid = e.new(0.54)
    mid.color = (0.75, 0.75, 0.75, 1)
    wn.links.new(ramp.outputs["Color"], wn.nodes["Background"].inputs["Color"])
    world_, sc.world = sc.world, world
    b = nt.nodes["Principled BSDF"]
    bev = nt.nodes.new("ShaderNodeBevel")
    bev.samples, bev.inputs["Radius"].default_value = 8, 0.0018 / k
    nt.links.new(bev.outputs["Normal"], b.inputs["Normal"])
    light = bpy.data.images.new("cockpit_light", px, px, is_data=True, float_buffer=True)
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = light
    nt.nodes.active = n
    deselect()
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    sc.cycles.samples, sc.cycles.diffuse_bounces = FILL_SAMPLES, 2
    _cycles_gpu(sc)
    bpy.ops.object.bake(type='DIFFUSE', pass_filter={'DIRECT', 'INDIRECT'})
    irr = np.array(light.pixels[:], dtype=np.float32).reshape(px, px, 4)[:, :, :1] / FILL_OPEN
    lit = irr[irr > 0]
    print("FILL of open sky, p5 25 50 75 95:", np.percentile(lit, (5, 25, 50, 75, 95)).round(2), flush=True)
    irr = np.maximum(irr, 0.0) ** FILL_SOFT
    colour = next(x.image for x in nt.nodes if x.type == 'TEX_IMAGE' and x.image.name.startswith("cockpit_colour"))
    c = np.array(colour.pixels[:], dtype=np.float32).reshape(px, px, 4)
    lin = np.where(c[..., :3] <= 0.04045, c[..., :3] / 12.92, ((c[..., :3] + 0.055) / 1.055) ** 2.4) * irr
    c[..., :3] = np.where(lin <= 0.0031308, lin * 12.92, 1.055 * np.minimum(lin, 1.0) ** (1 / 2.4) - 0.055)
    fill = bpy.data.images.new("cockpit_fill", px, px)
    fill.pixels.foreach_set(c.ravel())
    fill.pack()
    nt.links.remove(b.inputs["Normal"].links[0])
    nt.nodes.remove(bev)
    n.image = fill
    nt.links.new(n.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 1.0
    sc.world = world_


def spread(objs, worth=lambda o, island: 1.0):
    """More of the atlas for what the pilot faces: each island whose faces look aft or up takes the scale `worth` gives it
    (its own by default), the others get 0.4 of it."""
    for o in objs:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        uv = bm.loops.layers.uv.active
        left = set(bm.faces)
        while left:
            island, todo = [], [left.pop()]
            while todo:
                f = todo.pop()
                island.append(f)
                for a in f.loops:
                    for b in a.edge.link_loops:
                        if b.face in left and (a[uv].uv - b.link_loop_next[uv].uv).length_squared < 1e-12:
                            left.remove(b.face)
                            todo.append(b.face)
            seen = sum(f.calc_area() * (f.normal.y < -0.4 or f.normal.z > 0.6) for f in island)
            q = 0.4 if seen < 0.5 * sum(f.calc_area() for f in island) else worth(o, island)
            if q != 1.0:
                for f in island:
                    for a in f.loops:
                        a[uv].uv *= q
        bm.to_mesh(o.data)
        bm.free()


def own_node(doc, names, end, of=""):
    """In each mesh whose node's name ends with `of`: the faces of the materials `names` in a node of their own (its
    name + `end`) under it."""
    mine = [i for i, m in enumerate(doc["materials"]) if m["name"].split(".")[0] in names]
    for node in list(doc["nodes"]):
        prims = doc["meshes"][node["mesh"]]["primitives"] if "mesh" in node and node["name"].endswith(of) else []
        own = [p for p in prims if p["material"] in mine]
        if own and len(own) < len(prims):
            doc["meshes"][node["mesh"]]["primitives"] = [p for p in prims if p["material"] not in mine]
            doc["meshes"].append({"name": node["name"] + end, "primitives": own})
            doc["nodes"].append({"name": node["name"] + end, "mesh": len(doc["meshes"]) - 1})
            node.setdefault("children", []).append(len(doc["nodes"]) - 1)


def one_sided(doc, two_sided):
    """Every material of glTF `doc` but those of `two_sided` draws its front faces only."""
    for m in doc["materials"]:
        if m["name"].split(".")[0] not in two_sided:
            m.pop("doubleSided", None)


def image(name, rgba):
    """A packed image from an (h, w, 4) float array (rows top to bottom)."""
    h, w = rgba.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(np.ascontiguousarray(rgba[::-1]).ravel().astype(np.float32))
    img.pack()
    return img


def low_vis(path, dark=0.15, span=0.45, clear_below=None):
    """An emblem (RGBA file) in low-visibility greys: luminance mapped to dark .. dark + span, alpha kept; with
    `clear_below`, the parts darker than that luminance turn clear (a dark ground left off, the skin showing)."""
    src = bpy.data.images.load(path)
    w, h = src.size
    px = np.array(src.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]
    lum = px[..., :3] @ np.array([0.30, 0.59, 0.11])
    g = dark + span * lum
    a = px[..., 3] if clear_below is None else px[..., 3] * _ramp((clear_below - 0.04, clear_below + 0.04), lum)
    return np.dstack([g, g * 1.02, g * 1.05, a])


def _ramp(edge, x):
    return np.clip((x - edge[0]) / (edge[1] - edge[0]), 0.0, 1.0)


def roundel_cover(px, py, aa, big_r=0.78, width=0.13, solid=False):
    """The IAF roundel's coverage at points (px, py) in disc radii from its centre, antialiased over `aa` radii:
    (disc, star) 0..1. The star is a Magen David of two triangle outlines, circumradius `big_r`, stroke `width`
    (`solid`: the triangles filled)."""
    disc = _ramp((1.0, 1.0 - aa), np.hypot(px, py))
    star = np.zeros_like(px, dtype=np.float64)
    for rot in (-math.pi / 2, math.pi / 2):
        d = np.full(px.shape, np.inf)
        for k in range(3):
            a = rot + k * 2 * math.pi / 3
            d = np.minimum(d, big_r / 2 - (px * math.cos(a) + py * math.sin(a)))
        stroke = 1.0 if solid else _ramp((width + aa, width - aa), d)
        star = np.maximum(star, _ramp((-aa, aa), d) * stroke)
    return disc, star


def roundel(star_rgb, disc_rgb, n=512, big_r=0.78, width=0.13, solid=False):
    """The IAF roundel as an RGBA array: roundel_cover's star in `star_rgb` on a disc of `disc_rgb`. With `star_rgb`
    None the star is clear: the low-visibility roundel, whose star is the skin's own grey."""
    ys, xs = np.mgrid[0:n, 0:n]
    px = (xs + 0.5) / n * 2 - 1
    py = 1 - (ys + 0.5) / n * 2
    disc, star = roundel_cover(px, py, 2.0 / n, big_r, width, solid)
    if star_rgb is None:
        return np.dstack([np.broadcast_to(np.array(disc_rgb, float), px.shape + (3,)), disc * (1 - star)])
    rgb = np.array(disc_rgb) * (1 - star[..., None]) + np.array(star_rgb) * star[..., None]
    return np.dstack([rgb, disc])


def value_noise(p, seed):
    """Smooth value noise in 3D (lattice spacing 1) at the points p [n, 3]."""
    table = np.random.default_rng(seed).random(1 << 16).astype(np.float32)
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * (3 - 2 * f)
    out = np.zeros(len(p), dtype=np.float32)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                hsh = ((i[:, 0] + dx) * 73856093) ^ ((i[:, 1] + dy) * 19349663) ^ ((i[:, 2] + dz) * 83492791)
                wgt = (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1])
                wgt = wgt * (u[:, 2] if dz else 1 - u[:, 2])
                out += table[hsh & 0xFFFF] * wgt
    return out


# --- skin: our textures with baked ambient occlusion ---------------------------------------------------------

def bake_skin(objs_sizes, colour, no_ao=(), keep_prefixes=("skin_",)):
    """Every object of {object: texture size} gets a fresh UV atlas and an image of `colour` shaded by ambient
    occlusion baked from the model (coincident twin surfaces hidden while baking; `no_ao`: thin parts left
    unshaded); any other material still showing a downloaded image becomes plain `colour` (so no download image
    is exported)."""
    sc = scene()
    sc.render.engine = 'CYCLES'
    sc.cycles.samples = 96
    sc.render.bake.margin = 8
    if sc.world is None:
        sc.world = bpy.data.worlds.new("bake")
    sc.world.light_settings.distance = 0.6
    col = np.array(colour)

    def box(o):
        vs = [v.co for v in o.data.vertices]
        return Vector(map(min, *vs)), Vector(map(max, *vs))

    meshes = [o for o in sc.objects if o.type == 'MESH']
    for o, size in objs_sizes.items():
        deselect()
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
        bpy.ops.object.mode_set(mode='OBJECT')
        name = "skin_" + o.name.removeprefix("Object_")
        img = bpy.data.images.new(name, size, size)
        o.data.materials.clear()
        o.data.materials.append(material(name, tuple(col), metallic=0.15, roughness=0.55, image=img))
        a, b = box(o)
        twins = [x for x in meshes if x is not o and (box(x)[0] - a).length < 0.02 and (box(x)[1] - b).length < 0.02]
        for x in twins:
            x.hide_render = True
        if o in no_ao:
            ao = np.ones((size, size))
        else:
            bpy.ops.object.bake(type='AO')
            ao = np.array(img.pixels[:], dtype=np.float32).reshape(size, size, 4)[..., 0]
        for x in twins:
            x.hide_render = False
        rgb = np.clip(col[None, None, :] * (0.5 + 0.5 * ao)[..., None], 0, 1)
        img.pixels.foreach_set(np.dstack([rgb, np.ones((size, size))]).astype(np.float32).ravel())
        img.pack()
    plain = material("skin_plain", tuple(col * 0.85), metallic=0.15, roughness=0.55)
    for o in [o for o in sc.objects if o.type == 'MESH']:
        for i, m in enumerate(o.data.materials):
            if m and m.use_nodes and any(nd.type == 'TEX_IMAGE' and nd.image and not nd.image.name.startswith(keep_prefixes)
                                         for nd in m.node_tree.nodes):
                o.data.materials[i] = plain
    eng = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in eng else 'BLENDER_EEVEE'


# --- decals --------------------------------------------------------------------------------------------------

def _hit(origin, direction):
    dg = bpy.context.evaluated_depsgraph_get()
    ok, loc, nor, *_ = scene().ray_cast(dg, Vector(origin), Vector(direction).normalized())
    if not ok:
        raise SystemExit(f"decal ray {origin} -> {direction} hit nothing")
    nor = Vector(nor)
    if nor.dot(Vector(direction)) > 0:
        nor = -nor
    return loc, nor.normalized()


def decal(name, mat, origin, direction, w, h, right, grid=8):
    """`mat` on the first surface hit from `origin` along `direction`, its image's x along `right`: an N x N grid
    whose vertices are each projected onto the skin (it follows curved panels), 8 mm off it."""
    loc, n = _hit(origin, direction)
    r = (Vector(right) - n * n.dot(Vector(right))).normalized()
    up = n.cross(r)
    dg = bpy.context.evaluated_depsgraph_get()
    vs, uvs = [], []
    for j in range(grid + 1):
        for i in range(grid + 1):
            u, v = i / grid, j / grid
            p = loc + r * (u - 0.5) * w + up * (v - 0.5) * h
            ok, hit, hn, *_ = scene().ray_cast(dg, p + n * 0.4, -n, distance=0.8)
            if ok:
                hn = Vector(hn) if Vector(hn).dot(n) > 0 else -Vector(hn)
                p = Vector(hit) + hn.normalized() * 0.008
            else:
                p = p + n * 0.008
            vs.append(p)
            uvs.append((u, v))
    faces = [(j * (grid + 1) + i, j * (grid + 1) + i + 1, (j + 1) * (grid + 1) + i + 1, (j + 1) * (grid + 1) + i)
             for j in range(grid) for i in range(grid)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(vs, [], faces)
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            uv.data[li].uv = uvs[me.loops[li].vertex_index]
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    return o


def text_decal(name, body, mat, origin, direction, height, right, off=0.014, curve=None, line=None):
    """Text (Blender's built-in font) as a flat mesh on the surface hit from `origin`, `off` above it. `curve`: the
    segments of a letter's curve (Blender's 12 when left out); `line`: the lines' pitch (m), the text then centred by
    its letters' outline."""
    loc, n = _hit(origin, direction)
    r = (Vector(right) - n * n.dot(Vector(right))).normalized()
    up = n.cross(r)
    bpy.ops.object.text_add()
    t = bpy.context.active_object
    t.data.body = body
    t.data.align_x = 'CENTER'
    t.data.align_y = 'CENTER'
    t.data.size = height
    if curve:
        t.data.resolution_u = curve
    if line:
        t.data.space_line = line / height
    bpy.ops.object.convert(target='MESH')
    o = bpy.context.active_object
    o.name = name
    if line:
        vs = [v.co for v in o.data.vertices]
        o.data.transform(Matrix.Translation(-(Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2))
    o.data.transform(Matrix.Translation(loc + n * off) @ Matrix((r, up, n)).transposed().to_4x4())
    o.matrix_world = Matrix.Identity(4)
    o.data.materials.clear()
    o.data.materials.append(mat)
    return o


# --- the game's frame: root, parts, helpers, export ------------------------------------------------------------

class Rig:
    """The model as the game reads it (docs/adding-a-plane.md §2): one root (the body) at `origin`, each moving part
    a child with its origin on its hinge, the `<part>1/2` hinge helpers and the named points as empties."""

    def __init__(self, root, parts, origin):
        self.root, self.parts, self.origin = root, parts, Vector(origin)
        shift = Matrix.Translation(-self.origin)
        for o in [root, *parts.values()]:
            o.data.transform(shift)

    def place(self, name, pivot):
        o = self.parts[name]
        p = Vector(pivot) - self.origin
        o.data.transform(Matrix.Translation(-p))
        o.location = p
        o.parent = self.root

    def place_centre(self, name):
        """A part that does not turn (doors, crew): its origin on its own centre."""
        vs = [v.co for v in self.parts[name].data.vertices]  # (bound_box is stale after data.transform)
        self.place(name, (Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2 + self.origin)

    def nest(self, name, parent):
        """A part that rides on another (a wheel on its leg): a child of `parent`, its origin on its own centre."""
        o, par = self.parts[name], self.parts[parent]
        vs = [v.co for v in o.data.vertices]
        c = (Vector(map(min, *vs)) + Vector(map(max, *vs))) / 2
        o.data.transform(Matrix.Translation(-c))
        o.location = c - par.location
        o.parent = par

    def empty(self, name, p):
        e = bpy.data.objects.new(name, None)
        scene().collection.objects.link(e)
        e.location = Vector(p) - self.origin
        e.parent = self.root
        e.empty_display_size = 0.05

    def hinge(self, name, pivot, axis):
        """`<name>1` / `<name>2` on the hinge line, ordered so the game's axis (nearer -> farther from the origin)
        is `axis`."""
        d = Vector(axis).normalized()
        q = Vector(pivot) - self.origin
        t = max(0.0, -q.dot(d) + 0.05)  # along the line the distance to the origin grows past t = -q·d
        self.empty(name + "1", Vector(pivot) + d * t)
        self.empty(name + "2", Vector(pivot) + d * (t + 1.0))

    def part(self, name, pivot, axis):
        self.place(name, pivot)
        self.hinge(name, pivot, axis)

    def export(self, path):
        tree = {self.root, *self.root.children_recursive}
        for o in scene().objects:
            o.select_set(o in tree)
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLTF_SEPARATE', export_yup=True, use_selection=True,
                                  export_apply=True, export_texture_dir="textures")
        return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in scene().objects if o.type == 'MESH')


def pilot(eye, colour=(0.25, 0.27, 0.2), helmet=None, head_r=0.16):
    """A stand-in pilot (helmet + torso) for a model without one: ejection throws one seat per pilot part."""
    eye = Vector(eye)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=head_r, location=eye + Vector((0, 0, 0.02)))
    head = bpy.context.active_object
    bpy.ops.mesh.primitive_cube_add(size=1, location=eye + Vector((0, -0.1, -0.35)))
    torso = bpy.context.active_object
    torso.scale = (0.45, 0.3, 0.55)
    bake_transforms([head, torso])
    suit = material("pilot", colour)
    torso.data.materials.append(suit)
    head.data.materials.append(material("helmet", helmet, roughness=0.35) if helmet else suit)
    return join([head, torso], "pilot")


# --- cockpit panels: modelled in metres around the eye, rendered with the game's cockpit camera ---------------

def box(name, centre, size, m, rot=(0, 0, 0), bevel=0.004):
    bpy.ops.mesh.primitive_cube_add(size=1, location=centre, rotation=[math.radians(a) for a in rot])
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        b = o.modifiers.new("bevel", 'BEVEL')
        b.width = bevel
        b.segments = 3
        b.limit_method = 'ANGLE'
        b.harden_normals = True
        bpy.ops.object.shade_smooth()
    o.data.materials.append(m)
    return o


def cyl(name, centre, r, depth, m, rot=(90, 0, 0), verts=24):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=centre,
                                        rotation=[math.radians(a) for a in rot])
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    bpy.ops.object.shade_smooth()
    return o


def arch(name, m, width, rise, y0, y1, z, thickness, steps=32):
    """An arched hood (a glareshield): across x in ±width/2, its top at z + rise·(1 − (2x/width)²) from y0 (rear,
    toward the pilot) to y1, `thickness` deep; smooth-shaded."""
    bm = bmesh.new()
    rows = []
    for zoff in (0.0, -thickness):
        for y in (y0, y1):
            rows.append([bm.verts.new((x, y, z + zoff + rise * (1 - (2 * x / width) ** 2)))
                         for x in np.linspace(-width / 2, width / 2, steps + 1)])
    top_r, top_f, bot_r, bot_f = rows
    for i in range(steps):
        for a, b in ((top_r, top_f), (bot_f, bot_r), (bot_r, top_r), (top_f, bot_f)):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    for row in (lambda r: r[0], lambda r: r[-1]):
        bm.faces.new((row(top_r), row(bot_r), row(bot_f), row(top_f)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.use_smooth = True
    b = o.modifiers.new("bevel", 'BEVEL')
    b.width = 0.006
    b.segments = 3
    return o


def sweep(name, m, profile, path, bevel=0.0, smooth=True, ref=(0, 0, 1)):
    """A closed `profile` [(u, v)] (metres; u across, v up) swept along `path` [(x, y, z)], capped: u stays level
    (square to the path in plan), v leans with the path's climb. Rails, sills, hoods. `ref` is the up the profile
    keeps square to (an arch in a vertical plane: (0, 1, 0), u then along its radius and v fore and aft)."""
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(path):
        a, b = Vector(path[max(i - 1, 0)]), Vector(path[min(i + 1, len(path) - 1)])
        t = (b - a).normalized()
        side = t.cross(Vector(ref)).normalized()
        up = side.cross(t).normalized()
        rings.append([bm.verts.new(Vector(p) + side * u + up * v) for u, v in profile])
    n = len(profile)
    for r0, r1 in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    o.data.materials.append(m)
    for poly in o.data.polygons:
        poly.use_smooth = smooth
    if bevel:
        bv = o.modifiers.new("bevel", 'BEVEL')
        bv.width = bevel
        bv.segments = 3
        bv.limit_method = 'ANGLE'
        bv.harden_normals = True
    return o


def canopy_section(glass, y, axis_z, body=None, dy=0.0, step=math.radians(1.0)):
    """A canopy's glass (a BVH tree) at station y seen from its axis (0, y, axis_z): per side (+1 right, -1 left)
    (hits, hidden): the hits [(angle from the top, point)] from the top down to the glass's lower edge, and the index
    of the first one the airframe (`body`, a BVH tree in the same frame) hides seen from straight outside (len(hits):
    none hidden). `dy`: each hit the mean of the glass dy ahead and behind (across a slot between two transparencies)."""
    o = Vector((0.0, y, axis_z))
    out = {}
    for s in (1, -1):
        pts, hidden = [], None
        for a in np.arange(0.0, math.pi, step):
            d = Vector((s * math.sin(a), 0.0, math.cos(a)))
            hits = [glass.ray_cast(o + Vector((0, e, 0)), d, 2.0)[0] for e in ((-dy, dy) if dy else (0.0,))]
            hits = [h - Vector((0, h.y - y, 0)) for h in hits if h is not None]
            if not hits:  # past the lower edge, or through a slot
                continue
            h = sum(hits, Vector()) / len(hits)
            out_d = (h - o).normalized()
            if hidden is None and body is not None and body.ray_cast(h + out_d * 1.5, -out_d, 1.49)[0] is not None:
                hidden = len(pts)
            pts.append((a, h))
        out[s] = (pts, len(pts) if hidden is None else hidden)
    return out


def canopy_frame(name, m, glass, axis_z, ys, width, off=0.004, depth=0.02, body=None, below=None, aft_w=0.0,
                 skirt=None, k=4, smooth_n=5):
    """A canopy's opaque frame as one solid on its glass (a BVH tree; the canopy's axis at height axis_z over the
    centre line), sampled at the stations `ys` (rear to front): along each side the band from `width(y)` above the
    glass's visible lower edge (where `body` starts to hide it, else the glass's own edge) down to the glass's own
    edge (at most `below` past the visible edge), so the glass the airframe hides when shut is frame when the canopy is
    up; over the rear `aft_w` the whole
    arch, sill to sill; `skirt(y)` (m) its foot carried on straight down under the glass's edge. Its outer face `off`
    proud of the glass, `depth` deep inward; each side's rows smoothed over `smooth_n` stations (the rays' steps showed
    as waves)."""
    bm = bmesh.new()
    sides = {1: [], -1: []}
    aft = []
    for y in ys:
        sec = canopy_section(glass, y, axis_z, body)
        if not sec[1][0] or not sec[-1][0]:
            continue
        o = Vector((0.0, y, axis_z))
        for s, (pts, vis) in sec.items():
            arc = np.cumsum([0.0] + [(pts[i + 1][1] - pts[i][1]).length for i in range(len(pts) - 1)])
            foot = arc[max(vis - 1, 0)]
            at = np.linspace(max(0.0, foot - width(y)), arc[-1] if below is None else min(arc[-1], foot + below), k)
            row = [pts[min(int(np.searchsorted(arc, t)), len(pts) - 1)][1] - o for t in at]
            if skirt is not None:
                row.append(row[-1] - Vector((0, 0, max(skirt(y), 0.002))))
            sides[s].append((o, row if s == 1 else row[::-1]))
        if y < ys[0] + aft_w:  # each side down to the band's foot
            half = {}
            for s, (pts, vis) in sec.items():  # top to foot
                arc = np.cumsum([0.0] + [(pts[i + 1][1] - pts[i][1]).length for i in range(len(pts) - 1)])
                end = arc[-1] if below is None else arc[max(vis - 1, 0)] + below
                half[s] = [p - o for (_a, p), t in zip(pts, arc) if t <= end]
            aft.append((o, half[-1][::-1] + half[1]))  # left foot over the top to the right foot

    def solid(rows):
        """The outer and inner faces, the long edges and the ends of a band of rows [(axis point, [radials])]."""
        n = min(len(r) for _o, r in rows)
        rows = [(o, r if len(r) == n else r[:n // 2] + r[len(r) - (n - n // 2):]) for o, r in rows]
        outer = [[bm.verts.new(o + v + v.normalized() * off) for v in r] for o, r in rows]
        inner = [[bm.verts.new(o + v - v.normalized() * depth) for v in r] for o, r in rows]
        for a in range(len(rows) - 1):
            b = a + 1
            for c in range(n - 1):
                bm.faces.new((outer[a][c], outer[a][c + 1], outer[b][c + 1], outer[b][c]))
                bm.faces.new((inner[a][c], inner[b][c], inner[b][c + 1], inner[a][c + 1]))
            for c in (0, n - 1):
                bm.faces.new((outer[a][c], outer[b][c], inner[b][c], inner[a][c]))
        for r in (0, len(rows) - 1):
            for c in range(n - 1):
                bm.faces.new((outer[r][c], outer[r][c + 1], inner[r][c + 1], inner[r][c]))

    h = smooth_n // 2
    for rows in sides.values():
        if len(rows) > 1:
            solid([(rows[i][0], [sum((rows[j][0] + rows[j][1][c] for j in js), Vector()) / len(js) - rows[i][0]
                                 for c in range(len(rows[i][1]))])
                   for i in range(len(rows)) for js in [range(max(0, i - h), min(len(rows), i + h + 1))]])
    if len(aft) > 1:
        solid(aft)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    me.materials.append(m)
    return o


def loft(name, m, rings, n=20, power=2.5):
    """A smooth closed solid through horizontal `rings` [(x, y, z, rx, ry_front, ry_back)], bottom to top: each a
    superellipse (`power` 2 an ellipse, higher squarer) of half-widths rx across and ry_front / ry_back ahead of and
    behind its centre; capped. Grips, head boxes."""
    bm = bmesh.new()
    rings_v = []
    for x, y, z, rx, ryf, ryb in rings:
        ring = []
        for k in range(n):
            a = 2 * math.pi * k / n
            c, s = math.cos(a), math.sin(a)
            u = math.copysign(abs(c) ** (2 / power), c)
            v = math.copysign(abs(s) ** (2 / power), s)
            ring.append(bm.verts.new((x + rx * u, y + (ryf if v > 0 else ryb) * v, z)))
        rings_v.append(ring)
    for r0, r1 in zip(rings_v, rings_v[1:]):
        for k in range(n):
            bm.faces.new((r0[k], r0[(k + 1) % n], r1[(k + 1) % n], r1[k]))
    bm.faces.new(list(reversed(rings_v[0])))
    bm.faces.new(rings_v[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene().collection.objects.link(o)
    o.data.materials.append(m)
    for poly in o.data.polygons:
        poly.use_smooth = True
    return o


def loft_point(rings, z, a, out=0.0):
    """The point on loft(rings)'s ellipse-ish surface at height `z` and angle `a` (rad: 0 = +x, pi/2 = ahead), `out`
    m along its outward normal (horizontal), and that normal: where to stand a button on a grip."""
    for r0, r1 in zip(rings, rings[1:]):
        if r0[2] <= z <= r1[2]:
            t = (z - r0[2]) / (r1[2] - r0[2])
            x, y, _, rx, ryf, ryb = (p + (q - p) * t for p, q in zip(r0, r1))
            break
    else:
        raise ValueError(f"z {z} outside the loft")
    ry = ryf if math.sin(a) > 0 else ryb
    nrm = Vector((math.cos(a) / rx, math.sin(a) / ry, 0)).normalized()
    return Vector((x + rx * math.cos(a), y + ry * math.sin(a), z)) + nrm * out, nrm


def rounded_rect(w, h, r, steps=4):
    """A rounded rectangle's outline [(u, v)] centred on (0, 0), counter-clockwise (a sweep profile)."""
    pts = []
    for cx, cy, a0 in ((w / 2 - r, -h / 2 + r, -90), (w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90),
                       (-w / 2 + r, -h / 2 + r, 180)):
        for k in range(steps + 1):
            a = math.radians(a0 + 90 * k / steps)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


# The game's cockpit camera (cockpit.gd focal_length / projection_centre; docs/cockpit.md "3D view").
FOCAL = 686.242  # px: 320 / tan 25 deg
LOOK_DOWN = 5.5  # deg below the nose
PANEL_W, PANEL_H, ART = 1920, 352, 4  # the panel strip, panel px, and art px per panel px


def cockpit_camera(centre_row):
    """The game's cockpit camera at the eye (the origin, looking +Y): its projection centre at panel x 960 and
    panel row `centre_row` (measure it in the game: cockpit.projection_centre() - panel_top(), for the cockpit's
    MainOffsetY)."""
    sc = scene()
    cam = bpy.data.objects.new("eye", bpy.data.cameras.new("eye"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.rotation_euler = Euler((math.radians(90 - LOOK_DOWN), 0, 0), 'XYZ')
    sc.render.resolution_x, sc.render.resolution_y = PANEL_W * ART, PANEL_H * ART  # (the projection uses the aspect)
    c = cam.data
    c.sensor_fit = 'HORIZONTAL'
    c.sensor_width = 36.0
    c.lens = FOCAL * 36.0 / PANEL_W
    c.clip_start = 0.01
    c.shift_y = -(PANEL_H / 2 - centre_row) / PANEL_W
    bpy.context.view_layer.update()  # matrix_world for world_to_camera_view
    return cam


def panel_px(cam, p):
    """A point (metres, eye frame) -> panel px."""
    v = world_to_camera_view(scene(), cam, Vector(p))
    return Vector((v.x * PANEL_W, (1 - v.y) * PANEL_H))


def panel_world(night=False, sky=(0.55, 0.62, 0.75), sun_energy=3.0):
    """The panel render's light: by day a bright sky and a sun from above, behind; at night a dark sky (lamps and
    backlit labels are the cockpit's own emitters). Call again to switch."""
    sc = scene()
    w = sc.world or bpy.data.worlds.new("sky")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (*((0.004, 0.005, 0.009) if night else sky), 1)
    bg.inputs[1].default_value = 0.9
    sun = bpy.data.objects.get("sun")
    if sun is None:
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", 'SUN'))
        sun.data.angle = math.radians(4)
        sun.rotation_euler = Euler((math.radians(-35), math.radians(15), 0), 'XYZ')  # from above, behind
        sc.collection.objects.link(sun)
    sun.data.energy = 0.0 if night else sun_energy


def _cycles_gpu(sc):
    """Cycles on the GPU when one is there (Metal / OptiX / CUDA / HIP), else the CPU."""
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("METAL", "OPTIX", "CUDA", "HIP"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        gpus = [d for d in prefs.devices if d.type != 'CPU']
        if gpus:
            for d in prefs.devices:
                d.use = d.type != 'CPU'
            sc.cycles.device = 'GPU'
            return
    sc.cycles.device = 'CPU'


def render_panel(path, samples=128, crop=None, file_format='PNG', quality=92):
    """Render the panel strip: transparent where the world shows (holdouts too), Cycles, denoised. `crop` (x0, y0,
    x1, y1 panel px) renders only that part (a lamp's frames); `file_format` 'WEBP' (lossy, `quality`) keeps the
    big strip small."""
    sc = scene()
    if sc.world is None:
        panel_world()
    sc.render.engine = 'CYCLES'
    _cycles_gpu(sc)
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = 'Standard'
    r = sc.render
    r.use_border = r.use_crop_to_border = crop is not None
    if crop is not None:
        x0, y0, x1, y1 = crop
        r.border_min_x, r.border_max_x = x0 / PANEL_W, x1 / PANEL_W
        r.border_min_y, r.border_max_y = 1 - y1 / PANEL_H, 1 - y0 / PANEL_H
    r.filepath = path
    r.image_settings.file_format = file_format
    r.image_settings.color_mode = 'RGBA'
    if file_format == 'WEBP':
        r.image_settings.quality = quality
    bpy.ops.render.render(write_still=True)


# The F-16's lamps and gear lever in its converted lights bitmap (cockpits/f16 lights4: [LIGHTnnn] Left, Top,
# Right, Bottom of frame 0). A cockpit borrows them with "Shared": "f16" (never committed) and places them itself.
F16_LAMPS = {"LIGHT000": (21, 0, 74, 53), "LIGHT001": (21, 106, 62, 148), "LIGHT003": (0, 258, 18, 263),
             "LIGHT004": (0, 268, 21, 273), "LIGHT005": (21, 255, 43, 260), "LIGHT006": (43, 230, 60, 235),
             "LIGHT008": (21, 220, 33, 225), "LIGHT009": (0, 0, 21, 86), "SLIGHT000": (43, 190, 55, 201),
             "SLIGHT001": (21, 190, 32, 200), "SLIGHT002": (32, 190, 42, 200), "SLIGHT003": (21, 230, 43, 235)}
F16_LIGHTSON = {"FileName": "Lights4.bmp", "Height": 278.0, "Width": 74.0,
                "NightRScale": 1.0, "NightGScale": 1.0, "NightBScale": 2.0}


def lamp_sections(centres, scale=None):
    """[LIGHTnnn] / [SLIGHTnnn] / [LIGHTSON] for the F-16's lamps centred on panel px `centres` {key: (x, y)};
    lamps not given are off. `scale` {key: k} draws a lamp k times its art size (ours: `Scale`)."""
    scale = scale or {}
    sec = {"LIGHTSON": dict(F16_LIGHTSON)}
    for key in ["LIGHT%03d" % i for i in range(10)] + ["SLIGHT%03d" % i for i in range(4)]:
        if key not in centres or key not in F16_LAMPS:
            sec[key] = {"Active": 0.0}
            continue
        l, t, r, b = F16_LAMPS[key]
        c = centres[key]
        k = scale.get(key, 1.0)
        e = {"Active": 1.0, "Left": float(l), "Top": float(t), "Right": float(r), "Bottom": float(b),
             "OffsetX": round(c[0] - k * (r - l) / 2, 1), "OffsetY": round(c[1] - k * (b - t) / 2, 1)}
        if k != 1.0:
            e["Scale"] = float(k)
        if key == "LIGHT001":
            e["Blink"] = 1.0
        if key == "LIGHT009":
            e.update({"AnimFrames": 3.0, "AnimTime": 100.0})
        sec[key] = e
    return sec


def portals(x0, x1, y_top, pages):
    """[MFD] Portals: the MFD pages edge to edge across x0..x1 from row y_top, as one display (an MFD node is 164 px:
    its 132 px page and 16 px transparent bezels, which overlap the neighbours)."""
    k = round((x1 - x0) / (len(pages) * 132.0), 4)
    return [[round(x0 + i * 132 * k, 2), round(y_top, 2), k, p] for i, p in enumerate(pages)], k


def update_cockpit_json(path, sections, hud_rows=None, main_offset_y=None):
    """Merge `sections` into the cockpit.json at `path` (lamp sections replaced as a whole)."""
    c = json.load(open(path))
    for k in [k for k in c if k.startswith(("LIGHT", "SLIGHT"))]:
        del c[k]
    c.update(sections)
    if hud_rows:
        c["HUD"].update(hud_rows)
    if main_offset_y is not None:
        c["PANEL"]["MainOffsetY"] = float(main_offset_y)
    json.dump(c, open(path, "w"), indent=1)


# --- arming screen front view --------------------------------------------------------------------------------

# The arming art's look (menu bmp/arm/jets): a shaded front view in greens, dark green shadows to pale highlights.
ARM_DARK, ARM_LIGHT = (0.03, 0.08, 0.02), (0.42, 0.7, 0.36)
ARM_SIZE = (454, 357)  # the arming art, menu px (the converted art is x4)


def arm_front_view(gltf, out_png, px_per_m, centre, art=4, samples=64, mirror=True, stores=()):
    """The plane's glTF (gear down, its rest pose) rendered from the front, orthographic, in the arming art's greens,
    transparent around it: `px_per_m` menu px per metre, the aircraft origin at menu px `centre`. Returns the
    projected points {empty name: (x, y) menu px} (its Station* empties: where the leader lines end). `mirror`: as
    the original's arming art, which puts station A (the left wing) on the image's left. `stores`: (glTF, station
    empty, offset in m) drawn hung on the jet, as the original art shows missiles on the wingtips."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=gltf)
    for path, station, offset in stores:
        at = bpy.data.objects[station].matrix_world.translation + Vector(offset)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        for o in set(bpy.data.objects) - before:
            if o.parent is None:
                o.location += at
    sc = scene()
    w, h = ARM_SIZE
    sc.render.resolution_x, sc.render.resolution_y = w * art, h * art
    cam = bpy.data.objects.new("front", bpy.data.cameras.new("front"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = w / px_per_m
    cam.location = (0, 40, 0)
    cam.rotation_euler = Euler((math.radians(90), 0, math.radians(180)), 'XYZ')  # looking -Y (at the nose)
    cam.data.shift_x = (centre[0] - w / 2) / w * -1
    cam.data.shift_y = (centre[1] - h / 2) / w
    cam.data.clip_end = 100
    bpy.context.view_layer.update()
    pts = {}
    for o in sc.objects:
        if o.type == 'EMPTY' and o.name.startswith("Station"):
            v = world_to_camera_view(sc, cam, o.matrix_world.translation)
            x = v.x * w
            pts[o.name] = (round(w - x if mirror else x, 1), round((1 - v.y) * h, 1))
    eng = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in eng else 'BLENDER_EEVEE'
    sc.render.film_transparent = True
    sc.view_settings.view_transform = 'Standard'
    wd = bpy.data.worlds.new("w")
    sc.world = wd
    wd.use_nodes = True
    wd.node_tree.nodes["Background"].inputs[1].default_value = 0.35
    sun = bpy.data.objects.new("key", bpy.data.lights.new("key", 'SUN'))
    sun.data.energy = 4.0
    sun.rotation_euler = Euler((math.radians(-55), math.radians(-30), math.radians(160)), 'XYZ')  # upper left, front
    sc.collection.objects.link(sun)
    tmp = out_png + ".raw.png"
    sc.render.filepath = tmp
    sc.render.image_settings.color_mode = 'RGBA'
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(tmp)
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h * art, w * art, 4)[::-1]
    lum = np.clip((px[..., :3] @ np.array([0.30, 0.59, 0.11])) * 2.0, 0, 1) ** 1.1
    rgb = np.array(ARM_DARK) * (1 - lum[..., None]) + np.array(ARM_LIGHT) * lum[..., None]
    if mirror:
        rgb, px = rgb[:, ::-1], px[:, ::-1]
    save = bpy.data.images.new("arm_front", w * art, h * art, alpha=True)
    save.pixels.foreach_set(np.ascontiguousarray(np.dstack([rgb, px[..., 3]])[::-1]).astype(np.float32).ravel())
    save.filepath_raw = out_png
    save.file_format = 'PNG'
    save.save()
    os.remove(tmp)
    return pts
