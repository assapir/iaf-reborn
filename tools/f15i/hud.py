# The F-15I's HUD combiner, shared by the 3D cockpit (cockpit3d.py glareshield) and the exterior's parts (raam.py hud):
# measured on the F-15E photo from the seat with its camera fitted to the MPDs' screens, in metres about the eye
# (x right, +y ahead, z up).
import bpy

import kit

# The glass's outline (x, z) as measured at 0.60 m from the eye, a wide hexagon whose top rises to a shallow peak, its
# frame round it; placed at HUD_Y, 0.70 m, its outline scaled along the eye's rays (7 / 6), where its foot stands on
# the hood's lip (inferred: the depth is not in the photo).
HUD_Y = 0.70
HUD_GLASS = [(x * HUD_Y / 0.60, z * HUD_Y / 0.60) for x, z in (
    (-0.105, -0.157), (0.105, -0.157), (0.125, -0.126), (0.132, -0.070), (0.135, 0.010), (0.0, 0.024),
    (-0.135, 0.010), (-0.132, -0.070), (-0.125, -0.126))]
HUD_LEAN = 0.04  # its top this much further ahead (m)


def at_(x, z):
    """A point of the combiner's plane at (x, z): leaning HUD_LEAN ahead from its foot to its peak."""
    z0 = HUD_GLASS[0][1]
    return (x, HUD_Y + HUD_LEAN * (z - z0) / (HUD_GLASS[5][1] - z0), z)


def combiner(frame_m, glass_m, glass_name="HUD_glass"):
    """The combiner's thick frame (`hud_frame`), its two lower posts (`hud_post-1`, `hud_post1`: thicker, from the
    glass's lower corners down into the HUD's body) and its glass (`glass_name`); returns them."""
    loop = [at_(x, z) for x, z in HUD_GLASS] + [at_(*HUD_GLASS[0])]
    out = [kit.sweep("hud_frame", frame_m, kit.rounded_rect(0.014, 0.016, 0.004), loop, ref=(0, 1, 0))]
    for s in (-1, 1):
        out.append(kit.sweep(f"hud_post{s}", frame_m, kit.rounded_rect(0.024, 0.020, 0.006),
                             [at_(s * 0.149, -0.117), at_(s * 0.131, -0.175), at_(s * 0.105, -0.195)], ref=(0, 1, 0)))
    me = bpy.data.meshes.new(glass_name)
    me.from_pydata([at_(x * 0.97, z) for x, z in HUD_GLASS], [], [tuple(range(len(HUD_GLASS)))])
    me.materials.append(glass_m)
    g = bpy.data.objects.new(glass_name, me)
    kit.scene().collection.objects.link(g)
    out.append(g)
    return out
