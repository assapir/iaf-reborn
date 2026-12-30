# Rendering options

This doc lists the rendering options of the flight scene, what each one sets, and what each one costs on the GPU
(graphics processor). Key facts:

- The game logic is the original's. The rendering may look better than the original's, but the original look is the
  default and every improvement is opt-in.
- Preferences → Graphics holds the original's own switches and our VSYNC (vertical sync) check. Its **MORE** button
  opens our graphics options: the Window row (framed / full screen), the rows below and the terrain imagery
  (docs/imagery.md §5). Preferences → Extras holds the rest of ours.
- The time of day (§4) follows the original's rules: the sun, light and fog colours come from the mission start time.

Code: `shared/terrain/render_options.gd` (applied by `terrain_view.gd apply_render_options()` at the start of a flight
and when the in-flight Preferences close), `terrain/terrain.gdshader`, `terrain/atmosphere.gdshader`,
`terrain/cloud_layer.gd`, `terrain/night_lights.gd`, `terrain/city_lights.gd`, `terrain/night_vision.gdshader`, `terrain/airbases.gd`, `terrain/ground_textures.gd`, `util/model_detail.gd`, `terrain/weather.gd`, `terrain/deck_floor.gdshader`, `terrain/volumetric_clouds.gd`. Tests: `tests/godot/test_graphics_prefs.gd` (switches → render
settings, save / load), `test_ui_smoke.gd` (Graphics → MORE and Extras rows in EN / HE), `test_night_lights.gd` (§4 light points, §5, §8 the goggles key), `test_city_lights.gd` (§5.1), `test_water.gd` (§1.3), `test_ground_textures.gd` (§1.4), `test_particle_effects.gd` (§6), `test_airbases.gd` (§7), `test_model_detail.gd` (§9), `test_rain.gd` (§10: the levels, the switch × mission weather rules and the cloud deck), `test_clouds.gd` (§2.1).

## 1. Options

Preferences → Graphics → MORE has our rendering rows. MSAA = multisample anti-aliasing, FXAA = fast approximate anti-aliasing,
TAA = temporal anti-aliasing, FSR = AMD FidelityFX Super Resolution.

| Graphics → MORE row | choices (first = default) | what it sets |
|---|---|---|
| Anti-aliasing | MSAA 4x / + FXAA / TAA / FSR 2 | MSAA 4x: viewport `msaa_3d` 4× (the project's setting since the start). + FXAA: also `screen_space_aa` FXAA, which softens the shader / texture edges that MSAA misses. TAA: `use_taa` in place of MSAA; it resolves sub-pixel shimmer over time (thin runway lines, distant wires), is a little softer and may ghost in fast rolls. FSR 2 (MetalFX on Metal): the temporal upscaler anti-aliases the 3D scene, in place of MSAA and TAA, at the Upscaling row's scale (§1.7) |
| Upscaling | Native / Quality / Balanced | the 3D scene's render scale: Native 1.0; Quality 0.77; Balanced 0.67 of the window. With Anti-aliasing MSAA 4x / + FXAA / TAA a spatial upscaler scales it up: MetalFX spatial on Metal, FSR 1 on other drivers (`render_options.gd upscale_mode()`), and the Anti-aliasing row still applies. With Anti-aliasing FSR 2 the temporal upscaler does it (FSR 2.2, MetalFX temporal on Metal), at Native as anti-aliasing only (§1.7). The 2D cockpit, HUD and MFDs are canvas items, drawn after the upscale at the window's resolution. The 3D cockpit is laid again at the window's resolution over the upscaled view (modern-iaf/docs/cockpit.md §6.3). Godot lowers the texture mip bias by log2(scale). Spatial saves 0.6 ms (Quality) / 1.4 ms (Balanced) at 4K today, 4.6 / 6.3 ms with SSAO + SSIL; Balanced breaks one-pixel 3D lines into dots (docs/graphics-research.md §3.10) |
| Terrain close up | Original / Detailed | 16× anisotropic filtering (default 4×) for the grazing view of the ground, and in `terrain.gdshader` detail that follows the imagery, with a weight k fading from 1 at 300 m to 0 at 1.5 km (§1.1) |
| Sky | Original / Atmospheric / Levant | Original: our gradient sky (ProceduralSkyMaterial) with the fixed fog colour. Atmospheric (by day; at night the Original sky): `atmosphere.gdshader`, a clear-day sky computed from the sun's direction and the camera's altitude. The fog takes its colour from the sky (`fog_aerial_perspective` 1, `fog_sun_scatter` 0.1) and keeps its density (the original's fog distances). The ambient light is that sky's, and a bounded auto-exposure adapts the 3D view by at most 1.25× either way (§1.2). The cloud layer shows separate clouds (§1.2). Glow / bloom is off (it cost 3 ms). Levant: the Atmospheric sky toward a dusty Levant summer, a warm haze band low on the horizon (§1.2 "Sky Levant") |
| Colour grading | Original / Natural | Natural: the imagery's albedo toward a real ground's reflectance (bright ground darkened most), a little contrast and saturation after the tone mapper, and with the Atmospheric sky an exposure target for the darker ground (§1.9). Modern IAF keeps Original |
| Night lights | Original / Detailed | Original: the original's light points (§4). Detailed: glowing lights, the home airbases lit at night, the jets' navigation lights and strobe, stars, a moon and moonlight (§5), the towns' lights from the scenery's buildings (§5.1) |
| Night vision (Shift+N) | Off / Goggles | Goggles: Shift+N in flight puts the night-vision goggles on and off: the 3D view turns into a green image-intensified picture, the cockpit stays as it is (§8) |
| Water | Original / Detailed | in `terrain.gdshader`: waves, sun glint and the sky's reflection on the sea and on lakes (§1.3) |
| Models | Original / Detailed | Detailed: our detailed aircraft and store models where one exists (the F-16D, the F-15C, the MiG-29 and the stores), parsed once and shared, with runtime LODs ([aircraft-models.md](aircraft-models.md)) |
| Model detail | Original / ambientCG | ambientCG: fine CC0 surface detail (normal, roughness and brightness: paint chips, scratches, grime, rubber grain) on the original models up close, over their own textures (§9). Greyed out ("Not downloaded") until setup has downloaded the materials. Takes effect when a model loads (the next flight) |
| Particle effects | Original / Detailed | Detailed: explosions, smoke and missile trails as GPU particles, contrails above 9000 m and a heat haze behind each engine (§6). Takes effect at the next flight |
| Rain | Off / Light / Heavy | Light / Heavy: rain as the weather: falling rain around the camera, drops on the canopy in the cockpit views, wet ground, a shorter visibility under an overcast, a dimmer sun (§10), all under a cloud deck the jet can climb above (§10.1). The original has no weather |
| Clouds | Original / Volumetric | Original: the 1998 flat cloud layer of Graphics TEXTURED SKY (§2). Volumetric: raymarched clouds in its place, fair-weather cumulus when dry and the rain's deck in the rain (§2.1). For strong GPUs; greyed out without a RenderingDevice (the Compatibility renderer) |
| Rolling wheels | Original / Rolling | the wheels of a model with wheel frames turn as the jet rolls (today the F-35I; docs/part-animation.md §2.2) |
| Airbases | Original / Detailed | in `terrain.gdshader`: near the ground, a procedural runway, taxiway and apron surface with ICAO markings over the nearest base's paved surface (§7); always on in World scale Real |
| Ground textures | Original / ambientCG | in `terrain.gdshader`: near the camera, where they resolve, CC0 photo textures of asphalt, concrete, sand, gravel, grass, soil and rock, chosen per pixel from the imagery's colour, the same material at 8× its size farther out, and a macro tint over all the ground (§1.4). Greyed out and not clickable ("Not downloaded") until setup has downloaded them; a saved ambientCG without them loads as Original |
| Roads | Original / Detailed | in `terrain.gdshader`: within 1.5 km of the camera (Modern IAF 5.5 km, §1.8), OpenStreetMap's roads (setup's road layer, [scenery.md](scenery.md) §6) drawn on the ground where the imagery is too coarse to show them: asphalt or dirt, at the road's width, with lane markings and railways up close (§1.8). With Night lights Detailed, lamps along the lit roads too (§5.1). Greyed out ("Not downloaded") until setup has made the road layer |
| Scenery | Off / On / Detailed | On: buildings and trees over the Survey of Israel 2 m photo, streamed with the ground (`terrain/scenery.gd`, `scenery.gdshader`; [scenery.md](scenery.md) §3). Detailed: the same with the facades (recessed windows, shutters, loggias, AC units), the streets' occlusion, the roof clutter and the far walls in the photo's colour (`scenery_detailed.gdshader`, `scenery_roof.gdshader`; scenery.md §3.3); it costs about 18 % more GPU time low over a town (scenery.md §3.3). The row sits under Imagery Israel. "On" and "Detailed" are greyed out until setup has made the scenery (Detailed's place reads "Not downloaded"), and while the Israel imagery picked on the page is not a Survey 2 m layer ("Needs Survey 2 m"); picking another Israel imagery turns it off. A saved On or Detailed without either loads as Off. Takes effect at the next flight |
| Far towns | Full / Light | Full (default): every building to the scenery's far end (4.5 km). Light: beyond the near model's 2.5 km a dense town (a cell of 2,000 buildings or more) draws only its buildings of 15 m or 1,000 m² and up, and the trees end at 1.2 km instead of 2 km ([scenery.md](scenery.md) §3.1). The row sits under Scenery and is greyed out until setup has made the scenery. Takes effect for the cells made from then on |
| Building colours | Photo / Palette | the scenery's wall and roof colours: Photo takes the air photo's, Palette a set of building colours ([scenery.md](scenery.md) §3.4). The row sits under Far towns |
| Shadow reach | Original / Far | Far: the sun's shadows reach 2.5 km instead of 400 m, and the scenery's near buildings cast them (§3.1 "Shadow reach") |

### 1.1 Terrain close up

The 1998 imagery has a few metres per texel, so below ≈ 500 m AGL (above ground level) the ground near the jet is a
blur. The Detailed option adds detail built from the photo's own colour, per pixel (≈ 5 texture samples). The shader
treats three kinds of ground:

- **Coloured ground** (chroma ≥ 0.05: fields, scrub, soil):
  - Patches (noise tile 420 m, ≈ 40 m features, plus the 9 m clumps) move the colour toward a deeper, more saturated
    version of itself (c²/luminance: growth, wet soil) or toward a paler, drier one (a fifth desaturated × 1.2, its
    hue kept; half-desaturated × 1.3, tried until 2026-10-28, turned pale rock and soil white). Their strength is the
    global `terrain_patches`, 1 in both projects (0 with Modern IAF's `IAF_SAFE=patches`). Modern IAF drew them at 0.4
    and in tone only (`terrain_patch_hue` 0) from 2026-11-09 to 2026-11-13; dropped when the sim took the original
    game's ground values (modern-iaf/docs/terrain.md §13, §15).
  - A grain follows (16 m tile, ≈ 1.6 m features, ± ≈ 15 %), with normal detail from the noise's normal map at the
    grain's scale.
- **Grey ground** (asphalt, concrete, rock): a faint grain only (± ≈ 4 %) and a fifth of the normal detail, so runways
  stay free of grass noise. Inside an airbase (terraintype.dat 0x10) the chroma limit is higher, because the imagery
  tints the aprons blue / purple.
- **Water** keeps the plain imagery. Water means the generated open sea and the inland water of
  terraintype.dat (0x6, island leaves excluded). To find it, `render_options.gd` asks Rust (`IafSurface`,
  `iaf_formats::terrain_types`) for terraintype.dat around the camera as a 256 × 256 texture of 96 m texels, 24.6 km
  across (global `terrain_surface`, R = water, G = airbase). It rebuilds the texture in one call when the camera is
  4 km from its centre. The Water option (§1.3) uses the same texture.

Design points:

- The noise textures are centred (mean 0.5) and every term is 0 at their mean. Distant mipmaps and the fade-out
  therefore leave the imagery's colours unchanged from afar.
- The terrain grid has no tangents. The fragment shader builds the detail normal from the world X / Z axes and leaves
  `NORMAL_MAP` unset (setting it makes Godot warn on every node).
- The scales are coarse on purpose: finer noise (the first version: ±7 % brightness at 2.4 m / 0.5 m features) is
  sub-pixel beyond ≈ 50 m.

### 1.2 Atmospheric sky

The Atmospheric sky computes the radiance L of each view direction with single scattering, plus a multiple-scattering
term (below):

`L = E · sun · [P_R(μ)·(1 − e^(−τ_R·m)) + P_M(μ)·(1 − e^(−τ_M·m))]`

- m is the air mass along the view (Kasten-Young, capped at 6).
- P_R is the Rayleigh phase function; P_M is Henyey-Greenstein (g 0.75).
- τ_R / τ_M are the optical depths of the air (per channel) and of the haze. They thin with altitude (scale heights
  8 km / 1.5 km). The shader receives the altitude in 250 m steps, so Godot re-filters the sky's radiance only when the
  step changes, not every frame.
- Multiple scattering adds an isotropic term (after Hillaire 2020's[^hillaire] isotropic multiple scattering,
  fitted, no look-up table): `E · sun · (1 − e^(−(τ_R+τ_M)·2)) · (1 − e^(−τ_R·m)) · clamp(0.25 + sin h, 0, 1)`,
  h the sun's elevation. It fills the band 90° from the sun that the Rayleigh phase leaves dark, and with a low
  sun it takes the reddened sun's colour.
- The sunlight is reddened by its air mass beyond the zenith's, with its own optical depths (0.08, 0.22, 0.4),
  closer to λ⁻⁴ than τ_R: through τ_R's strong blue a low sun turned the sky olive. Light scattered high up
  (looking up) crossed less air: the path is scaled by 1 − 0.6·√(view elevation's sine), and by
  0.2 + 0.4·(1 + μ), so the sky away from a low sun stays blue-grey (fitted for ozone's absorption of the orange
  light), capped at 6 air masses (beyond, the haze toward the sun turned a flat salmon). The sky keeps the
  reddening's hue but only part of its dimming (the red channel's transmittance to the power 0.3), so the horizon
  toward a low sun stays bright: white at noon, golden to peach at 19:30 toward the sun, blue-grey away from it.

The sky also lights the scene:

- **Ambient light** (`render_options.gd`), in place of the time of day's ambient factor (§4), in two parts:
  - the sky's radiance, a share `SKY_SHARE` 0.1 (`ambient_light_sky_contribution`). Godot takes this share at the
    sky's full radiance; `ambient_light_energy` does not scale it.
  - the rest, `ambient_light_color` × `SKY_AMBIENT` 1.0: `RenderOptions.bounce()`, the light of the sunlit ground
    and the haze, `BOUNCE` (0.64, 0.62, 0.48) × the sun's colour × its energy × √(0.64 × the sine of its
    elevation) (`BOUNCE_SIN`: equal to the sine with the sun 40° up). The diffuse light falls slower than the direct
    light as the sun goes down (inferred); by the sine alone the shade at 19:30 was black. `terrain_view.gd` sets it
    with the time of day, when it is dry. It dims and reddens with the sun.

  The shade then is about a fifth of the sunlit ground and a little cooler than it, as in photographs of daylight.
  At night the Original sky and its rules come back (§4, §5), so night is as before.
- **Haze by altitude**: the fog's density is the sea level's (0.00003, about 100 km) times the mean of the haze's
  density over the air below the camera (`haze_factor`: scale height `HAZE_HEIGHT` 1500 m, the shader's): 1 on
  the ground, 0.85 at 500 m, 0.3 at 5000 m. From altitude the ground stays clear to tens of km. `update_view`
  sets it each frame, only when it is dry (the rain's fog is a low cloud's, §10).
- **Auto-exposure**: Godot's auto-exposure on the WorldEnvironment's CameraAttributesPractical. Godot measures the
  3D scene's mean luminance (the mean of each pixel's brightest channel, ≈ 1 by day, the sky's blue) and scales
  the exposure by `EXPOSURE_REF / luminance` (1.0), the luminance clamped so the factor stays within 1/1.25 …
  1.25 (min / max sensitivity 640 / 1000 ISO). It adapts at Godot's default speed (≈ 2 s), so a glance from the
  sky to the ground or a dark panel eases in. A low sun's dimmer scene gets +25 % at most: dusk stays dusk. It is
  off with the Original sky and at night. The 2D cockpit art, the HUD and the MFDs are canvas items drawn after the
  3D view's tonemapping: their brightness never changes. Night vision (§8) has its own gain on the tonemapped
  picture.

**Daylight colour, tried and dropped (2026-10-27).** Everything on, the whole picture had a cold blue cast: navy
shadows, pale sand and limestone read as snow, fields grey-blue. A / B renders, one switch at a time (`_showcase_shot.gd`
airbase, shade under the wing):

| switch | shade (sRGB) |
|---|---|
| before (sky alone at full radiance) | 0.20, 0.31, 0.47 |
| Original gradient sky, rest as before | 0.15, 0.21, 0.29 |
| ambient energy 0 | 0.10, 0.16, 0.25 |
| reflections off | 0.11, 0.13, 0.18 |
| sky share 0 (bounce alone) | 0.09, 0.08, 0.07 |
| linear tonemap in place of AgX | 0.17, 0.21, 0.31 |
| after (this section's ambient and ground) | 0.23, 0.26, 0.31 |

The cause is the ambient: the sky's irradiance (≈ π × its mean radiance, tuned to look right as a background) was
1.8× the sun's light on level ground, and blue. `ambient_light_energy` 0.6 did not scale it, so the first try
(energy 0.6, sky share 0.15) left it blue. The tonemapper, auto-exposure and the imagery's colours are not the
cause. Scaling the sky's radiance down for the light alone does not work: the fog's aerial perspective samples the
same radiance map. The reflections of the sky on the pavement (specular 0.1, rough 0.95) still add a little blue
at grazing angles (open: terrain.gdshader's own).

The fog at altitude (5000 m, the ground a solid haze) came from the sea level's density along the whole path.

**Shots**: `tests/godot/_sky_shot.gd` (usage in its header) captures the same views at chosen hours and altitudes,
from the cockpit and outside, with a fixed cloud texture, to compare the sky before and after a change.

Tuning:

- The τ_R values (0.045, 0.13, 0.6) are tuned, not the physical λ⁻⁴ values. Plain single scattering gives a pale
  cyan zenith and a white horizon 7× brighter, which the AgX tonemapper turns grey.
- The tuned values give a deep blue zenith (≈ the gradient sky's top), a pale horizon 2–3× brighter, and a darker
  zenith at 9000 m.
- Below the horizon the shader keeps the horizon's air path in the same azimuth, and the fog over the ground takes
  that colour. Three things change there:
  - the scattering angle is the true view's, so the haze glows warm only toward the sun (the phase functions'
    forward lobe) and stays blue-grey elsewhere;
  - the optical depths fade to sea level's by 6° down: looking down from altitude, the view goes into the lower
    air and its haze (else the haze vanishes at 5000 m, whose own horizon has little of it);
  - from 6° to 30° down the colour turns to the sunlit ground's own light (`ground_albedo` (0.36, 0.33, 0.27) ×
    the sun's colour × its energy × the sine of its elevation), except in the forward glow (μ⁴). This is the light
    from below for the ambient and the reflections. Down to 6° (the far ground and sea) it stays the haze's own,
    and with the sun below about 17° all the way down: gold toward the sun, blue-grey away from it. Godot's fog
    takes a blurred level of this map, so a dim ground in it turned the sea and the land a flat mauve-brown at
    sunset (the horizon's colour darkened to 0.55, before 2026-10-27, did the same and lit the undersides blue).
- In the rain (§10) the uniform `overcast` (Weather's sky share, while `Weather.wet` > 0) turns the sky toward
  its own grey (its luminance kept) and hides the sun's disc and glare, so the reflections are an overcast's.
- The sun's disc (0.53°) has a crisp edge: the shader takes its angle from the chord, because `cos` near 1 loses the
  disc in float precision. Around it is a narrow glare (e-folding 1.5°).

The cloud layer (Graphics TEXTURED SKY, the original's) maps its texture's alpha 0.3–0.9 to 0–1 with this sky. The
result is separate clouds with clear sky between them, in place of a grey veil over the whole sky. It is also
smoothed and lit by the sun (§2). With the nearly
opaque Cloud256_5 (one mission in six) the sky stays overcast. The sun is the original's by the time of day (§4); the
sky follows `LIGHT0_DIRECTION`.

The art pipeline stays 4× Lanczos everywhere; nothing uses AI upscaling. The canopy frame and the HUD (head-up
display) are the 2D cockpit art, so the 3D anti-aliasing does not touch them.

**Sky Levant** (2026-11-09; the Sky row's third value; Modern IAF's profile takes Atmospheric; the look study's proposal 4). The
Atmospheric sky with `RenderOptions.LEVANT`'s shader values, toward a dusty Levant summer as in the study's Epic
Fury reference (a deeper blue overhead, a warm brown-grey haze low on the horizon over the far hills):

- the air's τ_R (0.025, 0.09, 0.5) in place of (0.045, 0.13, 0.6), the sky's `exposure` 0.6 in place of 1.3 and
  the air mass capped at 4 in place of 6: a deeper blue up high and a less blue-white horizon (the auto-exposure
  lifts the scene by at most 1.25×, so the sky stays darker than before against the ground; `exposure` 1.1 and 0.9, tried first, changed
  nothing visible: the auto-exposure made up for them);
- the haze thinner (τ_M 0.06) in a thinner layer (scale height `haze_height` 800 m, also `haze_factor`'s: 0.16 of
  the fog's density at 5000 m), with an air mass of its own, `1 / (sin e + 1 / haze_mass)` (`haze_mass` 40: a thin
  layer's long horizontal path), so its scattering grows steeply in the last few degrees above the horizon;
- `dust` (5.5, 4.5, 2.8): an isotropic scattering term on that haze, `0.25 · dust · (1 − e^(−τ_M·m_h))`, warm
  (the dust takes the blue), which lays a pale warm band low on the horizon in every azimuth (the Henyey-Greenstein
  term alone glows only toward the sun);
- the haze over the ground 0.3 of the sky's colour (`fog_aerial_perspective` `LEVANT_AERIAL` 0.3) and the rest the
  fog's own colour, `RenderOptions.levant_fog()`: `LEVANT_FOG_GAIN` 0.8 × the ground's warm bounce (`bounce()`), so it
  dims and reddens with the sun. `terrain_view.gd` sets it by day in place of the original's fog colours. Godot
  takes the sky's colour for the fog from its radiance blurred by the distance, so with the sky's colour alone a far
  hill's haze is the whole sky's average blue, whatever the horizon's colour (tried first, 2026-11-09: the dust term
  warmed the horizon's band but left the far land (159, 165, 186)).

All constants: no frame cost. Measured colours at the study's Shoham pose, before / after and the reference's:
[modern-iaf/docs/terrain.md §14](../modern-iaf/docs/terrain.md#14-the-sky-and-the-horizon-haze).

### 1.3 Water

The Water option shades the water in `terrain.gdshader` (global `terrain_water` = 1). Godot's lighting does the
rest: the sun's GGX highlight becomes the glint, and the sky's radiance gives the reflection with Fresnel.

**Which pixels are water:**

1. The generated open sea: the photo's colour within 0.04–0.08 of `sea_colour`, compared in sRGB.
2. The photo's water inside terraintype.dat's water (the surface raster, §1.1): blue-green pixels (green or blue at
   least 0.02–0.07 above red, sRGB luminance below 0.55–0.7). This covers lakes and the coastal shallows; beaches are
   red-dominant, so they stay land. The raster fades out over its outer 10 % (2.4 km).

With either Water choice, the vertex shader (`is_open_sea`) gives the generated open sea a flat normal, so the sea-bed
relief under the data surface does not shade the water. It takes the colour from mip level 3 and compares it in sRGB
within 0.08 of `sea_colour`, the outer edge of the fragment test above. (Compared in linear colour, no vertex
matches, and the sea bed leaves faint streaks of up to 5 / 255 on the water off Haifa and Nahariya.)

**The surface (per water pixel):**

| Part | Values |
|---|---|
| Waves | 6 cosine waves: swells of 97, 53, 31 m and wind waves of 17, 11.3, 6.1 m, steepness (amplitude · k) 0.03–0.04, within ± 0.9 rad of the wind (toward the east-north-east), deep-water speed √(g / k) |
| Crest warp | the wave positions shifted by up to ± 9 m (noise tiles of 260 m and 330 m), so the crests bend |
| Ripples | 2 scrolling layers of the detail normal map, tiles of 41.3 m and 8.9 m, slope × 0.18 |
| Wind patches | noise of 1.7 km tiles scales all slopes by 0.25–1.8 (calm and rough areas) |
| Anti-aliasing | each wave fades out between 28 and 10 pixels per wavelength (2026-10-26; between 16 and 5 its glint aliased into diagonal stripes on the water 5 km off at 3000 m; tried: 33 to 12.5, which smoothed the near sea at 120 m, 22 to 8, which left part of the stripes, and fading the ripple tiles earlier, which left the stripes); the slope variance it loses goes into the roughness (GGX α = √(0.0016 + 2 · lost variance)), so far away the glint spreads into a glitter path |
| Material | specular 0.28 (F0 ≈ 0.0125; Godot also scales the grazing reflection by 50 · F0, so the sea stays blue until near the horizon), albedo 0.75 × the photo's colour |

Every derivative is taken at the top of `fragment()`, outside the per-pixel water branch. The noise samples use
`textureGrad` with those derivatives and a trilinear sampler (global `terrain_water_noise`, the detail normal map).

**Cost** (`tests/godot/_water_shot.gd SHOT_BENCH=1`, M4 Pro, 3840 × 2160 at render scale 1.6 = 21 Mpx, mission 311's
sun, `terrain_water` switched 0 / 1 every 120 frames in one window, median of 12 pairs):

| Pose | on − off |
|---|---|
| 150 m over the sea, water over most of the view (frame 16.1 → 18.4 ms) | +2.27 ms (quartiles +2.17 / +2.37) |
| the same while other Godot processes shared the GPU (frame 28.4 → 32.5 ms) | +4.18 ms (the same +14 % of the frame) |
| 1500 m over the Tel Aviv coast, sea over half the view (shared GPU) | +2.35 ms |

That is ≈ 0.11 ms per million water pixels: ≈ 0.23 ms at 1920 × 1080 and ≈ 0.9 ms at 3840 × 2160 with water over
the whole view. The surface raster costs 0.7 ms of CPU (Rust, 65 536 lookups) once every 4 km of flight.

**At sunset** the far sea turns mauve-brown: with the specular set to 0 it stays so, so the colour is the fog's
(the Atmospheric sky's colour below the horizon, aerial perspective), not the water's reflection (checked
2026-10-26); the near sea keeps its dark blue and the glint path its warm sun.

**Shots** (local, `assets/converted/research/water/`, Original then Detailed): `ta150_*` and `ta1500_*` (the Tel Aviv
coast at 150 m and 1500 m), `glint150_*` and `glint1500_*` (towards the sun over the sea), `kin150_*` (the Kinneret at
150 m), `cmp_*.png` (the pairs stacked).

### 1.4 Ground textures

The ambientCG choice puts real ground textures under the jet. They are CC0 (public domain) photo-scanned materials from
ambientCG[^ambientcg]. The repo holds none of them: setup's optional `textures` step downloads them, from our server or
else from ambientCG (docs/setup.md). Without them the row's ambientCG choice is greyed out, cannot be picked and reads
"Not downloaded" (run `./setup` again online); a saved ambientCG then loads as Original, so the switch is never half on.

| layer | material | real size of one repeat | used for |
|---|---|---|---|
| 0 | Asphalt027C | 2.5 m (inferred: ambientCG gives none; the sibling Asphalt033 is 2.5 m) | grey ground in an airbase: runways and taxiways |
| 1 | Concrete040 | 1.4 m | the blue / purple tinted aprons in an airbase; the Detailed airbases' apron slabs |
| 2 | Ground054 | 3.5 m | pale ground: sand |
| 3 | Ground062L | 3.0 m | grey-brown ground: gravel desert, and grey ground outside airbases (towns, roads) at 60 % strength |
| 4 | Ground037 | 2.1 m | green ground: grass and fields |
| 5 | Ground109 | 2.8 m | saturated brown ground: dry soil and scrub |
| 6 | Rock045 | 2.4 m | slopes steeper than ≈ 30° |

How the shader uses them:

- **Where**: where a texture resolves; none on water. The shader takes the pixel's ground footprint gm (the geometric
  mean of its two axes, as the anisotropic filter sees it): full strength up to 0.05 m, none past 0.12 m (a repeat of
  2–3 m under ≈ 20 pixels). At 2560 × 1440 that is ≈ 100–250 m looking down, less at a grazing angle. Farther and
  grazing pixels skip the samples. The first fade (0.1–0.25 m) showed the grass layer's tiling as a lattice of
  diagonal stripes at 100 m above fields.
- **Colour**: the texture's colour divided by its own mean colour multiplies the imagery's colour. Setup stores that
  ratio, halved, in the colour map. The photo keeps its own hue and brightness; the texture adds cracks, stones and
  grass blades.
- **No grid of repeats**: the strength varies over ≈ 9 m clumps (pavement: ≈ 4 m) with the close up's noise.
- **Normal and roughness**: the material's normal map tilts the surface normal, and its roughness map sets the
  roughness (0.8–1.0 on natural ground, 0.75–1.0 on pavement).
- **Choice per pixel**: the imagery's colour picks the layer weights, compared in ≈ sRGB. In an airbase
  (terraintype.dat 0x10) grey is asphalt and the blue / purple tint is concrete. Elsewhere green is grass, bright
  (≥ 0.55) is sand, saturated brown is soil, and the rest is gravel. The slope of the terrain grid picks rock. The
  strongest layer is sampled, and the second one too where it weighs a fifth or more: two or four texture samples
  per pixel (colour, roughness + normal).
- **With Terrain close up**: the textures take the place of the close up's fine grain (the 16 m noise and its normal
  detail) up to a 0.03 m footprint, and share it up to 0.1 m. Past that a texture of a few metres no longer reads,
  and the grain reads better. The close up's patches stay at every distance.
- **With Detailed airbases** (§7): the procedural pavement takes asphalt in place of its 2.3 m aggregate grain and
  its micro relief, and its apron slabs take concrete. The markings, tyre rubber, seams and repairs are drawn as
  before, over the texture. The close up's own airbase layers are skipped there, so a pixel never samples both.
- **Scale**: the textures repeat at their real size in world metres. The imagery's colour changes every few metres
  and breaks up the repeat.
- **Farther out** (2026-11-09): the same land-cover layer at 8 times its size (`GT_FAR`; repeats of ≈ 20 m) takes
  over from a 0.05–0.12 m footprint out to 0.6–1.5 m, colour only, at 0.4 of the strength (`GT_FAR_K`). A field keeps
  its grass and a slope its rock to a few hundred metres, where the near textures no longer resolve. The land cover is
  the photo's colour (above): no class data is on disk (modern-iaf/docs/terrain.md §13).
- **Macro tint** (2026-11-09): the ground's colour varies by ±8 % (`GT_MACRO`) in tone and warmth over ≈ 300 m and
  ≈ 1.2 km patches (the close up's noise texture at 3 km and 12 km), at every distance. It breaks the photo's repeats
  and the flat areas of its sheets.

Files and loading:

- Setup (`iaf_tools::thirdparty`, `iaf-textures`) downloads `<id>_2K-JPG.zip` for each material into
  `assets/source/ambientcg` (kept, so new packing code packs again without a download), checks it against a
  pinned SHA-256, and keeps the colour, normal (OpenGL) and roughness maps in `assets/thirdparty/ambientcg/<id>/`.
  It packs them at 1024² with every mip level, compressed as the GPU reads them (texpresso, cluster fit): `albedo.bc1`
  (BC1 / DXT1, RGB: the linear colour over its mean, halved) and `nr.bc3` (BC3 / DXT5: R roughness, G normal Y, B the brightness detail Model detail reads (§9),
  A normal X). `ground.json` lists the layers in order with their sizes. The step takes ≈ 1 minute after the
  download.
- 1024² is ≈ 2.4 mm per texel on a 2.5 m repeat, finer than a pixel of the ground at 2560 × 1440 from the cockpit.
- The game (`terrain/ground_textures.gd`) reads the packed maps (≈ 15 MB, ≈ 5 ms) on a worker thread while the
  mission screens are open (`terrain_preload.gd`); the flight's start uploads them as two texture arrays. Nothing is
  decoded or compressed in the game. The switch itself is a shader uniform (`ground_tex`), so the terrain shader is
  the same with it on or off: no new shader compiles in flight.
- Video memory: 7 layers × (0.7 MB + 1.4 MB) ≈ 15 MB.

Cost on an Intel Iris Xe (TigerLake GT2) laptop at 2560 × 1440, 2026-10-22, X11 window, vsync off. The GPU column
is the median of 12 pairs switching `ground_tex` 0 / 1 in place (`tests/godot/_airbase_shot.gd`, `SHOT_BENCH=ground_tex`):

| pose | other options | frame, switch off | GPU cost of the switch |
|---|---|---|---|
| lineup on Ramat David's runway 27, cockpit | defaults | 13.5 ms (74 fps) | +1.05 ms (−7 % fps) |
| the same | Terrain close up + Detailed airbases | 20.0 ms (50 fps) | +0.92 ms (−4.5 %) |
| 300 m above the Halutza sands, looking 35° down | defaults | 17.8 ms (56 fps) | +1.61 ms (−9 %) |
| the same | Terrain close up + Detailed airbases | 20.1 ms (50 fps) | +1.18 ms (−6 %) |

Hitches (`tests/godot/_ground_tex_bench.gd`, mission 311, three runs each, the switch off / on):

- Upload at the flight's start, after the mission screens' preload: 0 / 5.5–6.4 ms.
- Mission start (scene change to the first flying frame, without the terrain preload): 37–46 s / 44–48 s before the
  loading screen's frame cap; 2.6–2.8 s now (§1.5).
- Worst frame in the first 30 s on the ground: 61–86 / 62–65 ms; average 52–59 / 55 fps.
- Worst frame in a low pass over the base (60 m, 150 m/s): 29–31 / 30–31 ms; average 55 / 53–54 fps.
- Video memory: +15.9 MB (Godot's texture memory monitor).

### 1.5 Loading the flight

Between Fly and the first flying frame the flight scene loads, builds itself and waits for its ground behind the
loading screen (`terrain_view.gd` `waiting_for_ground`). The flight starts once every terrain node in view is at full
detail and the mission's models are parsed. What runs where:

| step | where | cost on the Iris Xe laptop (mission 311, 2560 × 1440) |
|---|---|---|
| the flight scene's scripts and resources | a loader thread, while the mission screens are open (`terrain_preload.gd` `preload_scene`) | ≈ 0.85 s |
| the first frame's art: the loading screen's menu art, the cockpit art (the scene's default F-16 cockpit and the player's jet's; a file both load, as the F-35I's borrowed MFD and RWR art, serves both), the player's jet model, its cockpit-view model, the models it borrows parts from (the F-35I's F-16 pilot) and its stores' models; the effects' art (the cloud layer, the trails, the flares and chaff, the afterburner flame) | worker threads, once the scene has loaded (`prefetch_flight`: `Img.prefetch`, `Gltf.parse_file_ahead`) | ≈ 0.17 + 0.23 + 0.15 s |
| the scene's build (`_ready`) | the main thread, over six frames behind the loading screen; between them only the terrain and the loading screen run | ≤ 0.2 s a frame |
| the terrain's nodes: about 300 colour nodes (setup's BC1 `.dds`, else JPEG, mipmaps, BC1) and 50 height nodes | 4 worker threads (`terrain.gd` `max_jobs`); the texture uploads on the main thread, ≤ 4 ms a frame (`UPLOAD_MS`) | ≈ 1–3 s |
| the mission's models (every placed unit's model and its LOD copies, the AI's jets; with Models Detailed the detailed F-16D and stores) | worker threads parse the files, make their mipmapped textures, set their materials and, for a detailed model, its LODs and meshes, from the mission screens on (`TerrainPreload.mission_models`, `Gltf.parse_ahead`); the main thread takes them for ≤ 12 ms a frame (no GPU readback) | ≈ 1.5 s of worker time (the F-16D ≈ 0.4 s), done before Fly after a few seconds on the TSD; headless (the dummy renderer, whose texture store is not thread-safe) parses on the main thread instead (`Gltf.ahead`, 2026-11-12) |
| the spawn of the mission's units and the AI's jets | the main thread, the first flying frame (one parse per jet type, `Gltf.model`) | ≈ 0.25 s (mission 224) |

A release bundle's game has no encoder behind `Image.compress` (Godot's export templates leave it out): there every
BC1 compression at load goes through `Img.compress_s3tc` to `IafImage.bc1`, texpresso's range fit on the CPU (the
encoder of setup's `.dds`), on the main thread when the decode worker hands the image over; an image with alpha stays
uncompressed ([release.md](release.md) §2).

Three things made the start slow, measured 2026-10-22:

- **The GPU encoder and the loading screen's frame rate.** In a window `Image.compress` (BC1) ran on the GPU (Godot's
  Betsy encoder, ≈ 6 ms an image on an idle GPU), one image at a time. Setup's pre-compressed tiles and the CPU
  encoder (below) have since removed it. Behind the loading screen the 3D view still
  renders every frame. Uncapped (the bench turns vsync off; the X11 window presents at once) the frames took the GPU
  and each image waited ≈ 250 ms: the ground took 35–45 s. While the loading screen is up the frame rate is capped at
  30 fps (`LOADING_FPS`; a lower Max FPS stays): the images take ≈ 20 ms and the ground ≈ 2–3 s. Ground textures on
  made each of those frames ≈ 1 ms dearer, which slowed the encoder by ≈ 3 s in the uncapped bench; capped it is
  within the spread. Headless runs have no GPU encoder: the CPU encoder takes ≈ 5 ms an image.
- **Two decode threads.** The terrain's decode tasks were low-priority pool tasks, which Godot runs on 30 % of its
  threads[^wtp]: 2 of 8 here. They are high-priority now, 4 at once; 6 slowed the main and render threads, and the
  first frame of the built scene took ≈ 0.5 s instead of ≈ 0.1 s.
- **Work in one frame.** The scene load (0.85 s), its build (0.85 s: the loading screen's 2560-pixel menu art
  0.17 s, the cockpit art 0.26 s, the jet model 0.15 s, the first draw 0.1 s) and the mission's units after the ground
  (0.5 s, mostly the PNG textures of the runway model) each froze one frame.

Measured with `tests/godot/_ground_tex_bench.gd` (`GT_PRELOAD=1` does the mission screens' preload; three runs each,
the switch off / on, X11 window, vsync off):

| | before | after |
|---|---|---|
| mission start (scene change to the first flying frame) | 37–45 s / 45–47 s | 2.6–2.7 s / 2.6–2.8 s |
| stalls over 250 ms from Fly on | three each: the scene load 0.87–0.91 s, its build 0.87–0.91 s, the units' spawn 0.58–1.10 s | none |
| worst frame in the first 30 s on the ground | 52–62 / 62–64 ms | 28–61 / 49–73 ms |
| video memory at the end | 972 / 988 MB | 972 / 988 MB |

The bench's own stalls before the scene change (one of ≈ 1000 ms every ≈ 1.35 s while it waits, the scene shown as
`?`) come from the test harness under X11 (XWayland): a script with no scene, in an empty project, shows them too; the
main thread waits in the Intel Vulkan driver's present. Headless or in a Wayland window they do not occur.

#### Pre-compressed tiles and the mission screens

The terrain compresses nothing at run time when setup's `bc1` step has run (docs/setup.md): beside each colour tile
`c_<x>_<y>.jpg` lies `c_<x>_<y>.dds`, BC1 with every mip down to 1 × 1. A decode worker reads the file and hands it
to `Image.load_dds_from_buffer` (≈ 0.3 ms a node, no decode, no compression). Without the file (a setup without the
step, or `Terrain.precompressed` off) the worker decodes the JPEG, makes the mipmaps and compresses them as before.
That fallback runs on the CPU encoder: `rendering/textures/vram_compression/compress_with_gpu` is off in
`project.godot` (Godot reads it at each `Image.compress`; the project imports no VRAM-compressed textures), so the
workers no longer wait for the GPU (Betsy here, Metal's on a Mac) behind the frames. Keep it off: with it on, the
flight's start could hang for good (seen 2026-10-22 under CPU load, 2 starts in ≈ 11). Godot 4.7's Betsy encoder runs
as a worker-pool task that, while idle, yields its thread to other pool tasks (`WorkerThreadPool::yield`). The pool
gave that thread a terrain decode task, which called `Image.compress` and waited for Betsy, the loop beneath it on
the same thread's stack. The other decode tasks waited for Betsy too, and the ground never finished (a gdb backtrace
with Godot's debug symbols: `BetsyCompressor::_thread_loop` → `yield` → `_wait_collaboratively` → the decode →
`_betsy_compress_s3tc` → `push_and_ret`). The few nodes that World scale
Real patches or overlays (`_bake`, `_inset_image`) still take the JPEG path.

The `.dds` is the same picture within BC1's error: over four `mapi2015_modern` tiles the mean absolute difference to
the JPEG is 3.8–3.9 (of 255) for the `.dds` and 4.8–5.0 for Godot's CPU encoder; between the two 4.7–4.8. The test
(`test_terrain.gd`) compares a node's 64-pixel mip both ways (3.6).

What froze the mission screens: the TSD preloads the start's ground (`terrain_preload.gd`) and, since the scene
preload, the flight scene and its first frame's art. Three main-thread steps took a frame each, measured on the TSD
with the imagery layers on:

- the texture uploads: every decoded node of the frame at once, up to 233 in one frame (116 ms) once the `.dds`
  made the workers fast. Now ≤ 4 ms a frame, the rest the next frames (`_finish_jobs`; the flight's `adopt` still
  takes them all);
- the preload terrain's set-up (`_ready`: the layers' manifests, the node lists, the meshes, `terraintype.dat`;
  ≈ 80 ms). Its pure part (`prepare()`) runs on a worker thread before the node enters the tree;
- the choice of nodes (`_reselect`, ≈ 12 ms with the imagery layers) after every frame that brought data: now at
  most every 100 ms (`LOADED_RESELECT_MS`). The walk itself (the distances, the splits, the textures wanted and
  near, the unused ones dropped) runs in Rust (`IafLod`, `iaf-avionics` `lod.rs`); the script keeps the meshes and the
  texture loads.

Left on the main thread: the flight's first-frame prefetch (`prefetch_flight`, ≈ 30 ms once: the mission's files
and the jet's descriptor) and the node choice (≈ 12 ms every 100 ms while data arrives).

Measured 2026-10-23 on the Iris Xe laptop (2560 × 1440, X11 window, vsync off; other agents' headless jobs ran on the
CPU meanwhile). Imagery: Israel `mapi2015_modern`, outside `sentinel2_modern` (the latter has no `.dds` yet on this
machine, so outside Israel takes the fallback), TAA, atmospheric sky, detailed models and airbases.

TSD, 20 s from the screen's opening with a flight change every 2 s (`tests/godot/_tsd_bench.gd`); no stall over
250 ms in any run:

| | before | after, `.dds` | after, fallback |
|---|---|---|---|
| worst frame, imagery on | 179 / 81 / 234 ms | 46 / 46 / 37 ms | 81 / 55 ms |
| the start's ground loaded, imagery on | 3.9–8.1 s | 0.6–0.8 s | 2.8–3.3 s |
| worst frame, original imagery | 49 / 53 / 55 ms | 48 / 39 ms (89 ms in a run under heavy CPU load) | |
| the start's ground loaded, original imagery | 2.9–3.2 s | 0.7 s | |

Flight start and a low fast pass (600 kt at 300 m for 60 s, heading west, frozen flight model;
`tests/godot/_stream_bench.gd`), two runs each:

| | before | after, `.dds` | after, fallback |
|---|---|---|---|
| one colour node on a worker thread | 88–99 ms | 0.3 ms | 40–60 ms |
| mission start 311 / 115 | 4.1–5.8 s / 4.0–6.3 s | 4.0–5.0 s / 3.3–3.8 s | 5.5–6.5 s / 4.2–4.3 s |
| pass: node-seconds waiting (the sum over frames of the nodes queued or decoding × the frame's time) | 21–26 | 3–4 | 9–15 |
| pass: worst frame | 59–124 ms | 41–92 ms | 74–90 ms |

The mission start with these settings still shows one or two stalls of 0.5–2.8 s in the flight scene's first frames,
before and after alike (not the terrain: its nodes were loaded by then). §1.6 found them: the detailed F-16D's parse
(≈ 1.1 s; now on the mission screens, below) and the first frame's pipelines with TAA (0.6–0.75 s), and 5–11 s more on a cold shader cache. The pass's worst frames are the 3D view's
own (≈ 45 fps average); the waiting nodes drop by a factor of 6.

#### The mission's models on the mission screens

The TSD's preload also parses the models the flight's spawn will draw, once the flight scene has loaded
(`terrain_preload.gd` `prefetch_flight`): the player's jet and cockpit-view model first, then every placed unit's
model with its LOD copies and the AI's jets (`mission_models`, the same list the flight's loading screen waits for).
They parse on low-priority pool tasks, which leave the decode tasks and the menu's threads free.

- **Textures off the main thread.** A parse decodes each model's base colour image (the file beside the `.gltf`)
  and makes its mipmaps on the worker (`Gltf._own_textures`), so no texture is read back from the GPU on the main
  thread (≈ 30 ms a model, one model a frame: ≈ 3 s for mission 224's 80 models). Mission 224's 80 models finish
  inside its 0.8 s start. A model with an embedded image (a `.glb`) is parsed as Godot's import does; the textures
  that import made of the images `_own_textures` makes again are then released, so only the mipmapped (and, for the
  folders that are, compressed) copies stay in video memory (the Ra'am's 4096 px atlas: 13 MB in place of 86 MB).
- **Detailed models.** With Models Detailed the list holds the detailed model in place of the original it stands
  in for: the player's jet, the AI's jets and the parked ones (`Gltf.object`). Its parse makes the LODs and the meshes
  on the worker too, and reads its embedded KTX2 base colour images itself (`Gltf._image`), so no texture is read
  back from the GPU. The prefetch sets the flight's OBJECT DETAIL level first (`Gltf.object_level`), so the materials
  are set for it on the worker; at another level `open()` sets them again on the main thread. The F-35I (an extra
  plane, no detailed stand-in) parses ahead with its cockpit-view model (`f35i_bc.gltf` in `extra/planes`).
- **One parse per jet type.** The AI's jets parsed their model once per jet in the first flying frame (1.3–3.3 s in
  mission 224); `Gltf.model` keeps one per file and OBJECT DETAIL level, shared like the units' models.
- **One set held.** The parses are keyed by the mission, the flight and the jet. Another flight or jet drops the
  parses the new choice does not use (`Gltf.drop_ahead`); leaving the mission screens drops them all; the flight
  drops what it did not take after its spawn. A parse not finished when the flight needs it is parsed there, not
  waited for behind the queue. At exit the game waits for the parses still running (`Gltf.finish_ahead`).
- **Pool tasks at exit.** Every `WorkerThreadPool` task the game posts is waited for before the quit: the parses
  ahead, the image prefetches (`Img.finish_prefetch`), the model detail packs (`ModelDetail.finish_packs`), the
  ground textures (`GroundTextures.finish_preload`) and the preload terrain's set-up
  (`TerrainPreload.finish_prepare`) from `Settings._exit_tree`, the airbase lights' mast searches
  from `AirbaseLights._exit_tree`; the terrain and scenery wait for theirs in their own `_exit_tree`. Reason: a
  low-priority task still queued at the quit hangs Godot 4.7.2's exit for good. Godot runs 2 low-priority tasks at a
  time (8 threads) and queues the rest. `WorkerThreadPool::exit_languages_threads` (core/object/worker_thread_pool.cpp)
  waits until every worker reports idle; a worker that wakes while the low-priority queue is not empty goes back to
  sleep, and nothing wakes it again once the queue drains. The process then sits with the main thread in
  `exit_languages_threads` and every worker in `_thread_function`'s wait, after `RESULT PASS` in a test, headless or
  windowed. Measured 2026-10-28: a script that queues 6 low-priority tasks and quits hung 10 of 10 runs, 0 of 10 when
  it waited for them; a test that starts `Img.prefetch` on the F-16, F-15 and F-4 cockpit art and quits hung 16 of 16
  runs before this change, 0 of 36 after.
  Godot queues low-priority tasks of its own too: the special pipelines a mesh's first frame asks for. A quit in the
  0.1 s after a jet first drew in the Hangar with nothing in the driver's cache hung (2026-12-31, Godot 4.8: 3 of 12
  quits as a jet first drew). `Settings._exit_tree` therefore ends with one low-priority task of its own and waits for
  it: they run in order, so when it has run none is left in the queue. After it: 0 of 20 quits hung, 12 of them as a
  jet first drew, 8 in a cold warm-up. A quit in the warm-up can still take 3–13 s
  (2026-12-31, Iris Xe laptop, cold): Godot ends every compile it has queued, and a script cannot take one back. The
  longest is just after the warm-up's 16-pixel view, which queues the motion-vector variants of every shader at once.
  Modern IAF minimises its window for that time (`sim_settings.gd quit`).

  Audit of every pool task and thread in `shared/`, `iaf-reborn/` and `modern-iaf/`, 2026-11-09. Each call site keeps
  its task id, and the waiter on the quit path waits for every id it kept:

  | call site | what it does | waiter on the quit path |
  |---|---|---|
  | `shared/terrain/terrain_preload.gd` | the preload terrain's `prepare()` (node lists, meshes), one at a time | `TerrainPreload.finish_prepare` from `Settings`' quit path, new 2026-11-09 |
  | `shared/terrain/ground_textures.gd` | the Ground textures' decode, one at a time | `GroundTextures.finish_preload` from `Settings`' quit path |
  | `shared/util/gltf.gd` | a model parsed ahead, one per file | `Gltf.finish_ahead` from `Settings`' quit path |
  | `shared/util/img.gd` | an image prefetch, one per file and mipmap choice | `Img.finish_prefetch` from `Settings`' quit path |
  | `shared/util/model_detail.gd` (two sites) | a Model detail pack, one per material | `ModelDetail.finish_packs` from `Settings`' quit path; the second site waits itself at once |
  | `shared/terrain/airbase_lights.gd` | an airbase's mast search, one per base | `AirbaseLights._exit_tree` |
  | `shared/terrain/terrain.gd` | the terrain's decode tasks, up to `max_jobs` | `Terrain._exit_tree` → `_stop_jobs` |
  | `shared/terrain/scenery.gd` | the scenery's cell reads, up to `MAX_JOBS` | `Scenery._exit_tree` → `_stop_jobs` |
  | `shared/terrain/base_furniture.gd` | a parked jet, a size of shelter, the fence | `BaseFurniture.finish_jets` from `Settings`' quit path |
  | `shared/terrain/airbases.gd` | the nearest base's mask, one at a time | `Airbases.finish_mask` from `Settings`' quit path |
  | `shared/util/shader_warmup.gd` (two sites) | the marks that show the queued compiles are done, one per processor, and a step's drain | `ShaderWarmup.finish` from `Settings`' quit path |
  | `modern-iaf/menu/briefing_map.gd` | the briefing map's tile decodes, up to `TILE_JOBS` | its `_exit_tree` → `Settings.leave_tasks`, waited for on `Settings`' quit path |

  Two gaps were closed on 2026-11-09. The preload terrain's `prepare()` had no waiter: a quit from the mission
  screens while it ran left it running. A parse ahead dropped twice for the same file while still running
  (`Gltf.drop_ahead`) lost the first task's id, since `_stale` was keyed by the file; it is keyed by the task now.
  The game posts pool tasks only with `add_task`. The GDScript `Thread`s are the log's watchdog
  (`shared/util/timed_log.gd` `start_watch`, joined by `stop_watch` on `Settings`' quit path) and the bench
  `tests/godot/_stream_bench.gd`, which waits for its own. The Rust threads (setup's pipeline, the scenery, roads and
  city lights loaders) are plain OS threads outside the pool; the pool's exit waits for its own workers only.
- **The flight scene's loader thread** (2026-11-15, the user's Mac: "the godot process kept alive after I exited
  it", "6 ObjectDB instances were leaked at exit"). `TerrainPreload.preload_scene` compiles the flight's scripts on a
  loader thread, so their static initializers and their `preload`s run there. Three faults on that path, each found
  headless on Linux with `--verbose` and fixed:
  - `gltf.gd`'s `_airframe_models` called `IafAirframe.models` in its static initializer; on the loader thread gdext
    panicked ("attempted to access binding from different thread than main thread; this is UB"), the list stayed
    empty. Settings fills it on the main thread at start-up (`Gltf.read_airframe_models`).
  - A script compiled there that preloads a `.gdshader` leaks one engine-internal `RefCounted` per shader at exit
    (Godot 4.7; a shader already loaded on the main thread leaks nothing, a `.tscn` or script preload nothing): these
    are the six instances reported at the flight's quit. The shaders are loaded where they are used (`load(...)`; the
    scenery's, the cockpit's and the HUD glass's constants hold the paths, and the tests compare `resource_path`).
  - The Pilot screen made a Back button for the first pilot and never added it: one orphan node and its styles.
  `Settings.wait_for_loads` waits for that load `LOAD_WAIT_S` at most. Guard: `modern-iaf/tests/test_exit.gd` runs the
  player's path in a child Godot (`_exit_run.gd`: the front end, the mission page, the flight) and wants each quit to
  end the process within 5 s with nothing leaked. The process staying alive was not reproduced on Linux, headless or
  in a hidden real render (0.4–0.6 s from the quit to the end); it was seen once on macOS and is not pursued unless
  seen again.
- **Wayland at exit.** A real-render run on Linux could hang for good after its last line, in Godot's own Wayland
  shutdown (Godot 4.7.2, unchanged on master 2026-10-29). `WaylandThread::destroy`
  (platform/linuxbsd/wayland/wayland_thread.cpp) sets `thread_done`, sends a `wl_display_roundtrip` to wake the
  "Wayland Events" thread, then joins it. That thread checks `thread_done` only after its `poll(…, -1)` returns. When
  it is still dispatching events at that moment, the main thread's roundtrip reads the reply itself, and the events
  thread then polls a socket that gets no more data. Stack taken 2026-10-29 (gdb, Godot's dynamic symbols): the main
  thread in `memdelete<DisplayServer>` → `~DisplayServerWayland` → `Thread::wait_to_finish`, "Wayland Events" in
  `poll`, every pool worker idle. Seen in 2 of 11 runs of the F-16I guide batch (`external`, `tsd_gps`, `mfd_radar`,
  `dash_9x`), 4 of about 12 runs of `_showcase_shot.gd` (2026-10-28), 2 of 6 runs of `_preload_bench.gd`
  (2026-11-01), never headless; the game's code plays no part in it.
  `tools/godot_window.sh` avoids it: it runs Godot's X11 driver, not its Wayland one.

  Real renders on Linux (2026-12-04): `tools/godot_window.sh` starts a private GNOME compositor, `mutter --headless
  --wayland --virtual-monitor <2 × --resolution>` in its own D-Bus session (`dbus-run-session`), and runs Godot inside
  it with `--display-driver x11` on mutter's Xwayland. Godot renders with Vulkan on the GPU (the log's "Using Device
  #0: Intel - Intel(R) Iris(R) Xe Graphics (TGL GT2)"); the compositor has no screen, so no window reaches the user's
  desktop and no close request reaches Godot. WAYLAND_DISPLAY names no socket, so a failed X11 start cannot fall back to
  the desktop's Wayland: the script then exits 1 with the log. The virtual monitor is twice the window, so mutter
  neither shrinks the window nor maximizes it (a window nearly the monitor's size is maximized: 2560 × 1403 on a
  2560 × 1440 monitor). A window on the desktop is no larger than the screen: on the laptop's 1920 × 1080 screen it
  draws 1920 × 994 whatever is asked. Speed at that size (`modern-iaf/tests/_flight_bench.gd`, `BENCH_LEGS=500:150:15`,
  runs interleaved, 2026-12-04): 34.7–35.7 ms a frame hidden, 33.4–33.5 ms on the desktop, the GPU's time the same
  (24–25 ms). Hidden, the window is the size asked (2560 × 1440: 50–56 ms a frame; 3840 × 2160 starts too).

  Why the earlier Xvfb path showed on the desktop: Xvfb has no DRI3, so the Intel Vulkan driver offers no present
  queue there ("None of the devices supports both graphics and present queues"), Godot's X11 driver fails, and Godot
  falls back to Wayland. With WAYLAND_DISPLAY unset, libwayland connects to `wayland-0` under XDG_RUNTIME_DIR, the
  desktop's socket, and a close request there quit the run (`Settings.quit`; the loading watchdog reads that quit as a
  quit, not a hang: modern-iaf/docs/front-end.md §7). The guide shots (`crates/iaf-setup/src/guides.rs`) run in the
  same private mutter; where mutter is missing, under Xvfb with `MESA_VK_WSI_DEBUG=sw,linear` (below: slower, still
  out of sight and on the GPU).

  Tried and dropped (2026-12-04, Iris Xe, the bench above at 2560 × 1440 unless named):
  - Xvfb with Mesa's software present path (`MESA_VK_WSI_DEBUG=sw`): Godot starts on X11 and renders on the GPU, but
    each frame is copied to the CPU: 145 ms a frame; with `sw,linear` 80–92 ms, against 52 ms for the mutter path.
  - Godot's Wayland driver inside the headless mutter: its frames stop in the Intel driver's
    `drmSyncobjTimelineWait` (a probe project's first frame; 2026-11-25, after 1–3 s in 3 of 4 runs). With
    `MESA_VK_WSI_DEBUG=nowlts` it runs, at 50–60 ms a frame, no faster than through Xwayland.

  The workaround (2026-11-01, `crates/iaf-godot/src/exit_wake.rs`): at the extension's last deinit stage (Scene,
  after the main loop and the pool, before Godot deletes its display server) a thread starts when a "Wayland Events"
  thread runs. After 1 s it sends that thread SIGURG every 250 ms (a handler that does nothing) until the thread is
  gone, for at most 30 s. The signal makes `poll` return `EINTR`; the thread then sees `thread_done` and ends, and the
  join returns. A `poll` interrupted before `thread_done` reads no events and polls again. A clean exit has joined the
  events thread within the first second and gets no signal.

  Tests, 2026-11-01/02 (Iris Xe, xvfb-run on the Wayland desktop):
  - The race itself is rare under test: 1 hang in 37 runs of `_preload_bench.gd` (mission 311, 12 under gdb, 12
    plain, 13 through `godot_window.sh` at 2560 × 1440), the one hang in the last group. Its core was lost: a
    background job ignores SIGQUIT, so the stop signal did nothing (SIGABRT dumps a core).
  - Made deterministic with an `LD_PRELOAD` shim: once a marker file exists, the "Wayland Events" thread's `poll`
    waits on a pipe that never gets data, the end state of the race. A script that writes the marker and quits hung
    2 of 2 runs before the workaround. The core's stack (debuginfod symbols): the main thread in `Main::cleanup` →
    `finalize_display` → `~DisplayServerWayland` → `_delete_window` → `RenderingDevice::screen_free` →
    `_swap_chain_release` → the Intel Vulkan driver's `wl_display_roundtrip_queue` → `wl_display_read_events`,
    waiting in `pthread_cond_wait` for the other reader; "Wayland Events" in `poll` (`_poll_events_thread`,
    wayland_thread.cpp:3854). The swapchain's release is a second place where the main thread depends on the events
    thread. With the workaround the same script exited 4 of 4 runs.
  - With the workaround, 10 runs of `_preload_bench.gd` through `godot_window.sh` (2560 × 1440): 10 exited
    cleanly; 20 more on main on 2026-11-02 (`PB_WAIT=1 PB_FLY=3`): 20 exited cleanly. Without it the race hit about
    1 run in 37, so 30 clean runs make a natural hang unlikely but do not prove it gone; the shim test does.

  The guide shots (`crates/iaf-setup/src/guides.rs`) still stop a process 30 s after its RESULT and keep its pictures.
- **Threads at exit.** The extension's own threads build the scenery's cells (`IafScenery.prepare`, a thread each), the
  city lights' blocks and the road mask (one queue thread each). Godot unloads the library after its last deinit
  stage. A job still running then runs on in unmapped code: on Windows the quit from a flight a few seconds old ended
  in an access violation after the log's last line (exit code −1073741819, the event log's faulting module
  `iaf_godot.dll_unloaded`; 2026-11-29, one quit in three on the PC). Each job holds a `workers::Busy` while it runs
  (`crates/iaf-godot/src/workers.rs`); the last deinit stage (Scene) waits until none runs, 10 s at most, then 50 ms for
  the thread's way back into its queue. A job counts from its sending. The setup wizard's threads count too (the run,
  its background checks, the update's clean-up): a quit in the middle of a setup step cancels the run
  (`setup_wizard.gd` `_exit_tree`), and the step ends at its next item. On Windows Modern IAF's window is hidden before the
  wait (`crates/iaf-godot/src/window.rs`), so it does not stand there without answering; a setup started again meanwhile
  waits for the old one to end (`setup.lock` in the assets folder, `setup.rs` `alone`). A queue thread idle in its
  `recv` is not woken again. A job still running after the 10 s (a setup step between its items, the update's wait for the old copy to
  quit) runs in mapped code to the end: in the game, not the editor (which reloads the library), the extension pins
  itself at its Scene init (`workers::pin`: Windows `GetModuleHandleExW` with the PIN flag, Unix `dlopen` with
  `RTLD_NODELETE`), so Godot's unload leaves it mapped and the thread ends with the process. Modern IAF's telemetry sender
  (`iaf_telemetry`, modern-iaf/docs/telemetry-plan.md §6) is such a thread: it sleeps between sends, holds no `Busy`
  and ends with the process; it is not started in the editor.
- **The menus.** The preload's terrain runs 2 decode tasks (the flight's 4). A Fly while the flight scene or its
  first frame's art is still loading waits over menu frames (`ready_to_fly`), not in one frame.

Measured 2026-10-23 on the Iris Xe laptop (2560 × 1440, X11 window, vsync off, `.dds` tiles, default settings;
`tests/godot/_preload_bench.gd`: the TSD opened, `PB_WAIT` seconds there, then Fly). Three runs each, before / after:

| | before | after |
|---|---|---|
| mission 311, Fly after 6 s on the TSD | 0.95–1.04 s | 0.52–0.68 s |
| mission 224 (F-4, 7 AI jets, 80 unit models), after 6 s | 1.87–2.26 s | 0.74–0.82 s |
| mission 311, Fly in the TSD's first frame | 2.12–2.58 s | 2.04–2.60 s |
| mission 224, Fly in the TSD's first frame | 3.31–4.09 s | 2.93–3.57 s |
| mission 311, Fly after 0.5 s (one run) | 1.58 s | 1.15 s |
| stalls over 250 ms after Fly, 6 s on the TSD | 311: none; 224: the spawn 0.49–0.67 s | 311: none; 224: 0.26 s in one run of three |
| stalls over 250 ms after Fly at once | the flight's first frame 0.5–0.86 s; 224: the spawn 0.51–0.64 s | the flight's first frame 0.5–0.78 s |
| stalls after Fly at 0.5 s | 0.29 s and 0.49 s | none |
| TSD worst frame while the preload runs, 311 | 32–37 ms | 32–36 ms |
| TSD worst frame, 224 | 37–44 ms | 34–49 ms |

A Fly in the TSD's first frame is the bench's limit: the TSD's own set-up frame (0.35–0.55 s, before and after
alike, `stall … in FrontEnd / tsd`) shows as a stall `in ?`, and the flight builds everything itself. The TSD of
missions 224 and 115 runs at ≈ 30 fps with the preload off too (its map); the preload's share is a few frames over
16.7 ms.

### 1.6 Shader compiling

Godot turns each shader into GPU code in two steps: the shader source to SPIR-V (per variant group), then a pipeline
(the shader with its draw state) by the driver. Both are cached in the game's user folder, and the driver keeps its own
cache too:

| cache | where (Linux) | holds |
|---|---|---|
| Godot's shader cache | `~/.local/share/godot/app_userdata/iaf-reborn/shader_cache` (`user://`; tests with `IAF_DEFAULT_SETTINGS` use the same folder) | the SPIR-V of every shader, one file per source + defines hash and variant group |
| Godot's pipeline cache | `…/iaf-reborn/vulkan/pipelines.forward_plus.<GPU>.cache` | Vulkan's pipeline cache, saved at exit and every few MB |
| Mesa's cache | `~/.cache/mesa_shader_cache_db` | the Intel driver's compiled shaders |

Both of Godot's caches are kept between runs: a second run has no shader cache miss (`--verbose` prints each miss).
On the Mac, Godot keeps the same `shader_cache` folder (in `~/Library/Application Support/Godot/app_userdata/`), and
macOS keeps the compiled Metal pipelines in its own per-app cache (inferred; not measured on the Mac).

Our shaders hit the cache every run. The code the game builds at run time is fixed text: the night lights' glow
(`night_lights.gd`), model detail's three cull modes (`model_detail.gd`), the particles (`gpu_fx.gd`), the cloud
layer and the debris (`damage_effects.gd`). The options that switch shader paths are global uniforms
(`terrain_detail`, `terrain_water`, `ground_tex`, `terrain_airbases`), so switching them compiles nothing.

What compiles when, measured 2026-10-23 on the Iris Xe laptop (2560 × 1440, X11 window, vsync off; mission 311, Fly
in the TSD's first frame; `tests/godot/_preload_bench.gd`, which also counts Godot's pipeline compiles per frame).
Cold: Godot's two caches deleted and Mesa's off (`MESA_SHADER_CACHE_DISABLE=true`), as on a first run or after a
Godot or driver update. Warm: the next run. "Yours": the Mac list (TAA, upscaling Quality, Atmospheric sky, Detailed
night lights / water / particles / airbases / models, Terrain close up, Better cockpit, Real HUD, both ambientCG
options, Night vision).

| | defaults, cold | defaults, warm | yours, cold | yours, warm |
|---|---|---|---|---|
| launch to the main menu | 2.8 s | 1.4 s | 2.7–2.8 s | 1.4–1.5 s |
| Fly to the first flying frame | 5.4 s | 2.0–2.1 s | 14.5–15.0 s | 3.9–4.3 s |
| longest frames behind the loading screen | 2.9–3.3 s | 0.96 s | 6.4 s, 4.6–5.0 s | 1.2 s |
| pipelines compiled while drawing (these stall) | 0 | 0 | 9 | 9 |

- **At launch** Godot's Forward+ renderer compiles every built-in effect, used or not: SDFGI, VoxelGI, screen-space
  reflections, SSAO, SSIL, volumetric fog, depth of field, subsurface scattering, SMAA, besides the ones we use. Cold
  this is ≈ 1.4 s of the launch; warm they load from the cache. Godot 4.7 has no project setting that skips them, and
  none of them is switched on in our environments, so `project.godot` has nothing to turn off.
- **At the flight's start** each material's shader compiles (16 with the defaults; with TAA each also in a second group
  for the motion vectors: 124 misses in all). With the defaults Godot compiles every pipeline when the mesh enters the
  scene, in the background. With TAA it compiles 9 of them while drawing the first frames: 6.4 s and 4.6 s frames
  cold, ≈ 0.4 s warm (inferred from the same frame without TAA: 0.19 s against 0.6–0.75 s).
- **In flight**, things drawn for the first time compiled there. Two are now drawn behind the loading screen:
  - the external view: a cockpit start draws one frame from the chase camera, then returns (`terrain_view.gd`
    `_warm_views`), so the jet's exterior and the chase view's pipelines compile there;
  - the debris: both debris materials drawn once, too small to see, in front of the camera (`damage_effects.gd`
    `warm_up`, as model detail's).

The first time each shows in flight, yours (worst frame within 2 s; `PB_EVENTS=1`):

| | cold, before | cold, after | warm, before | warm, after |
|---|---|---|---|---|
| the first external view (F2) | 4.9 s | 8 ms | 18–25 ms | 8 ms |
| the first debris | 1.27 s (defaults 0.88 s) | 70 ms (defaults 26 ms) | 79 ms (with the fireball) | 69 ms |
| the first fireball and flash | 108–117 ms | 108 ms | 11 ms | 11 ms |
| the goggles on | 26 ms | 27 ms | 12–25 ms | 12 ms |

The cold start with your settings takes the moved compiles behind the loading screen: 22.9 s (one run) against
14.5–15.0 s; the warm start stays at 4.2 s, and the defaults' at 5.4 s cold and 2.1 s warm.

Left warm with your settings, Fly after 6 s on the TSD, measured 2026-10-26 (`_preload_bench.gd`, the settings above
without Night vision; other agents' Godot runs on the machine for the F-35I's second run and the spread):

| | before | after |
|---|---|---|
| F-16D, Fly to the first flying frame | 2.30–2.40 s | 1.87–1.93 s |
| F-16D, stalls over 250 ms after Fly | 0.64–0.68 s (TAA pipelines), 1.07–1.13 s (the F-16D's parse 0.37 s, its meshes 0.41 s, its shaders) | 0.97–1.02 s (TAA pipelines and the motion-vector shaders, the F-16D's among them), 0.26–0.30 s (the F-16D's pipelines) |
| F-35I (`f35i_slot=0,jet_id=0`), Fly to the first flying frame | 2.70–2.81 s | 2.29 s (one idle run) |
| F-35I, stalls over 250 ms | 0.27 s, 0.66–0.69 s, 1.26–1.28 s | 0.27 s, 1.07 s, 0.49 s |

The main thread's share of the detailed model is now its scene (≈ 1 ms). The long frames after Fly are all behind
the loading screen (the bench marks each frame "loading" or "first flying"); what was found there, measured
2026-10-26 (same settings, 3 runs each, idle GPU but for other agents' screenshots in the F-35I's "before"):

- **Pipelines for the wrong sample count.** Godot compiles a mesh's pipelines in the background when it enters the
  scene, for the sample count of the project setting `rendering/anti_aliasing/quality/msaa_3d` (4×), not the
  viewport's. With TAA or the temporal upscaler the 3D view has no MSAA, so none fitted and each pipeline compiled
  while drawing (`draw` in the counters). The setting follows the anti-aliasing choice at run time
  (`RenderOptions.sync_pipeline_samples`, from the mission screens' prefetch and `apply`; Godot reads it every frame).
- **The motion-vector shaders.** The first frame drawn with TAA (the build's fourth, once `apply_render_options` sets
  it) switches on Godot's motion-vector shader group, and `ShaderRD::enable_group` then loads that group for every
  scene shader on the calling thread, from the shader cache (≈ 1.2 s warm). It stays behind the loading screen. Drawn
  earlier (an 8-pixel TAA viewport on the mission screens) it moved there as two ≈ 150–200 ms TSD frames: each new
  scene shader then loads both groups when it is made. Not kept.

  Tried 2026-11-01 and dropped: the group switched on once at launch, from the main menu's first frame (an 8-pixel
  TAA SubViewport with a camera, drawn once, then freed). Measured warm with `_preload_bench.gd` (TAA on, mission 311,
  Fly after 6 s on the TSD, 3 runs each, a second start in the same session):

  | | before | after |
  |---|---|---|
  | launch to the main menu | 1.91–1.96 s | 2.01–3.00 s (the warm-up frame 0.58 s) |
  | worst TSD frame | 40–53 ms | 48–49 ms |
  | Fly to the first flying frame | 1.27–1.35 s | 1.19–1.51 s |
  | the long frames behind the loading screen | 57–61, 530–580, 348–375 ms | 183–234, 305–396, 360–485 ms |
  | second start: Fly to flying (longest frame) | 0.59–0.61 s (248–258 ms) | 0.61–0.69 s (257–296 ms) |

  The flight's start kept its stall: each scene shader made there loads both groups when it is made (`--verbose`:
  variants 8 and 9 load beside 0–7), so the load spreads over the build's frames in place of one. The 0.36 s frame is the jet's glTF build, not the shaders. A second start in a session
  already has every shader and pays neither way.
- **The jet's pipelines** compile in the external-view frame of `_warm_views` (≈ 0.2 s), behind the loading screen.
- **PNG decodes on the main thread** (gdb on `png_to_image`, main thread only): the F-35I's start read the F-16's MFD
  and RWR art (the default cockpit had taken the prefetched copy), parsed the F-16 model for the borrowed pilot (its
  file has the F-16D as detailed stand-in, so the list skipped it) and its two store models, and every start read the
  cloud, trail, flare, chaff and afterburner art (the afterburner once per flame and AI jet). All now decode on worker
  threads on the mission screens (§1.5 table); the afterburner art is read once. The airbase mask (Airbases
  Detailed, the nearest base) is made on a worker in flight too (§1.10). Left: two small menu images.

| | F-16D before | F-16D after | F-35I before | F-35I after |
|---|---|---|---|---|
| Fly to the first flying frame | 2.21–2.39 s | 1.96–2.12 s | 2.38–3.55 s | 2.12–2.21 s |
| pipelines compiled while drawing | 28 | 2 | 23 | 2 |
| the TAA frame (loading) | 1.30–1.46 s | 1.23–1.33 s | 1.25–1.83 s | 1.18–1.26 s |
| the jet's build frame (loading) | 0.27–0.32 s | 0.22–0.24 s | 0.48–0.65 s | 0.37–0.38 s |
| the first flying frame | 75–109 ms | 66–87 ms | 66–119 ms | 58–61 ms |
| worst flying frame, 5 s | 19–51 ms | 14–27 ms | 24–46 ms | 15–17 ms |
| TSD worst frame | 31–57 ms | 33–65 ms | 39–66 ms | 46–68 ms |

#### The first start

On a first start (and after a Godot or driver update) every material the flight draws compiles behind its loading
screen. Two things move that work out of the way (2026-11-25, gaps row 18):

- **The front end warms the flight's materials** (`shared/util/shader_warmup.gd`). The list is
  `shared/util/flight_materials/` (`000.tres`, `001.tres`…, a material each): every distinct material a flight drew,
  without its textures (a texture never changes the shader). The front ends' per-frame driver
  (`TerrainPreload.follow`) starts once the menus have drawn 120 quick frames (under 50 ms each) in a row. Then, in
  this order:
  1. the list loads on a loader thread, a file per quick menu frame: Godot makes a loaded shader on the main thread,
     in the frame after its load (tried 2026-12-14: the list in one file made one menu frame of 0.7–1.3 s on the Iris
     Xe laptop, cold);
  2. each material's shader starts compiling on Godot's worker threads, one material per quick menu frame
     (`compile_ahead`: a copy of the material makes the shader and lets it go, so no frame waits for it); when those
     compiles are done (`settled`), the materials themselves are made, one a frame;
  3. a 16-pixel view with nothing in it (`ShaderWarmUpView`) starts drawing with the flight's anti-aliasing
     (`RenderOptions.msaa`, TAA when `RenderOptions.motion_vectors`), and Clouds Volumetric's compute shaders and
     pipelines are made on a worker task (`VolumetricClouds.prepare`);
  4. with an anti-aliasing other than MSAA 4×, `PIPELINE_MSAA` goes to 4× and the 3D cockpit's materials get a 1 mm
     quad each, one at a time (below);
  5. `PIPELINE_MSAA` is the flight's again and every material gets its quad, one at a time, 100 km below the ground;
  6. the quads go; the materials stay until the flight's loading is done.

  Step 4 starts when step 3's motion-vector variants are done (`settled`: Godot tells no script when a compile ends, so
  every worker thread is watched for coming free; after 180 s the warm-up goes on without it and the log says so).
  Each of steps 5 and 6 starts when the worker threads have taken the compiles of the step before: a task queued after
  them, the frame after the step, has run (`_busy`). Godot compiles shaders and pipelines on its worker threads at
  high priority, in the order asked, and a flight's own compiles wait behind those still queued; paced, the queue
  holds one step's compiles at most. Tried 2026-12-14: every quad put in a few frames apart queued over 35 s of
  compiles on the Iris Xe laptop, cold, and a Fly 70 s after the launch waited 14–18 s in the flight scene's load
  (its sky shader behind the queue).

  Godot compiles a mesh's pipelines in the background only while some 3D view draws, and only for the passes the
  views drawn so far used. The menus draw no 3D of their own, so without the view the quads' pipelines waited for the
  flight's first loading frame. With TAA or the temporal upscaler the view's first frame switches on Godot's
  motion-vector shader group, and every shader made by then starts compiling its motion-vector variants on the
  worker threads. A shader made after that, or a quad whose shader is still compiling, makes the menu frame wait for
  it: hence the order. No camera sees the quads. Left in the world, every change of the flight's draw state (its
  anti-aliasing, its shadows) compiled them all again during its loading, so they go at the end. Nothing runs
  headless.
- **The flight draws with its anti-aliasing from its first loading frame** (`RenderOptions.apply_aa` at the start of
  `terrain_view.gd _ready`). A start without the warm-up (`--mission`, Fly before it is done) then compiles the
  motion-vector variants as each thing is made, not all in the frame that switched TAA on.
- **The bundles bake the shaders** at export ([release.md](release.md) "Baked shaders"): Godot's own, the
  `.gdshader` files and the list's materials. The warm-up still runs there: it compiles the pipelines, which are
  the driver's.

The list is recorded by `tests/godot/_flight_materials.gd` from real flights (Modern IAF's mission 2012 and Jane's
IAF reborn's 311, each with the defaults and with the graphics extras on; Modern IAF's 3112 with the Mac's settings
of 2026-12-14 and with the heavy and default settings below, and the F-35I's `f35i_ground_cockpit` heavy: 91
materials, 194 KB). Besides what the flight draws, the recorder takes the loading's warm-up scenes (model detail's,
the scenery's, the debris'), which are freed before it looks, and marks the materials drawn in an MSAA 4× view (the
3D cockpit's, `msaa_4x`). A material the list lacks still works: it compiles behind the loading screen as before. Run
the recorder again after a change that adds or changes a flight's shader or material (its header has the
commands).

Measured on the Mac (M4 Pro, Metal, a hidden window; cold: a fresh user folder and the app's own macOS Metal cache
moved aside), Modern IAF's mission 2012 with the defaults. Through the front end: the mission page open 20 s, then
Fly (`fe_probe`, a scratch script like `_preload_bench.gd`); the first world frame's time since launch is in the game
log ("loading: first world frame drawn at … (… s after launch)").

| the checkout, cold | no warm-up | warm-up (all materials at once, 2026-11-25) |
|---|---|---|
| Fly to the first world frame | 19.1 s | 7.0 s |
| launch to the first world frame | 44.5 s | 32.9 s |

The bundle started straight into the mission (`--mission 2012`, no front end; a window, its own `HOME` for `user://`,
its own bundle id for macOS's Metal cache, `IAF_ASSETS_DIR` for the data; warm: a second start with the same folders):

| the macOS bundle | unbaked | baked for macOS 13 (102 of 1670 shaders stored empty) | baked for macOS 14 (all 1670) |
|---|---|---|---|
| launch to the first world frame, cold | 41.5 s | 34.8–39.6 s (two builds) | 22.2 s |
| launch to the first world frame, warm | not measured | not measured | 14.6 s |
| the longest `stall:` frame in the loading, cold / warm | not measured | not measured | 2.35 s / 1.05 s |

The macOS 14 bundle (2026-11-26, CI run 45804097359) logs no "Failed to parse shader container" line. Baking saves
the launch's share (Godot's own shaders); the flight's materials are the rest, and the warm-up takes those (above).
An exported bundle runs no `-s` script (release.md §5), so the front-end probe runs only in the checkout. Open on the
Mac: the bundle's front-end start and the checkout's numbers with one
material at a time. With the Mac's screen locked, a bundle started by `open -g -j` waits in `CAMetalLayer
nextDrawable` and draws no frame (2026-11-26).

Measured on the Linux laptop (Intel Iris Xe, Vulkan through Mesa, `tools/godot_window.sh`, 1920 × 1080;
cold: fresh `XDG_DATA_HOME`, `XDG_CACHE_HOME`, `XDG_CONFIG_HOME` and `MESA_SHADER_CACHE_DIR` folders; warm: the
same folders again), the same mission and probe:

| the laptop's checkout | Fly to the first world frame | launch to the first world frame |
|---|---|---|
| cold, no warm-up | 22.1–23.9 s | 46.1–48.3 s |
| cold, warm-up, 20 s on the mission page | 16.0–23.1 s (nine runs) | 40.0–48.0 s |
| cold, warm-up, Fly at once | 21.1 s | 25.0 s |
| warm, second start | 4.6–4.9 s | 26.7–27.0 s |

The laptop's cold start drifts by several seconds from run to run (the same build: 16.0 s, then 22.9 s later the
same night); a pair run one after the other differs by under 0.3 s. Fly at once leaves the warm-up no time, so it starts
like a checkout without one.

**The menus' frames while the warm-up runs.** Godot makes a built-in material's shader when the material is first
used, on the main thread, and the frame waits for it. Put in all at once, the materials made one menu frame of
1.3–1.5 s on the laptop (2.3 s on the Mac). Put in one per frame from the first menu on, the first built-in
material (`StandardMaterial3D_ynv8n` in the list, the plainest; inferred: it pays for the built-in shader's first
compile) made the longest frame, 0.1–0.15 s, and the next few 0.1–0.13 s each. When the mission page's own first
frames ran beside them, that material's frame grew to 0.5–0.9 s and the load's frame to 0.6 s. Waiting for 120 quick
menu frames, and three between materials, moves both past them. The laptop's worst menu frame in the 20 s, cold:

| | no warm-up | all at once | one at a time, after 120 quick frames |
|---|---|---|---|
| worst menu frame | 0.14–0.39 s | 1.33–1.55 s | 0.13–0.40 s |
| the warm-up's own worst frame | — | 1.33–1.55 s | under 0.1 s |

The worst frames left are the menus' own (the mission page's first draw), the same with the warm-up off.

Tried 2026-11-25 and dropped: making the built-in materials' shaders on a worker task, one at a time. The main
thread waited on the renderer's lock instead: 32 menu frames over 50 ms, the worst 2.9 s, and no faster start.
Warming only the shader materials kept the menus at 1.3 s worst on the Mac but left Fly at 11.8 s. Tried 2026-11-26
and dropped: loading the list with one loader thread (`use_sub_threads` off): the load's frame stayed at 0.6 s.

**The Hangar's jet** (2026-12-30; a player's Mac stood still for 23 s after a click in the Hangar, then for over 30 s
on Godot 4.8). The Mac's hang report, read with Godot 4.8's own symbols, has the main thread in the depth pass of a 3D
view, waiting for a mesh's pipeline that a worker thread still compiles. The turntable is the only 3D view with a mesh in
the menus; that the click picked a jet is inferred from its place on the screen. Two causes, both reproduced on the Iris
Xe laptop with the player's settings (temporal anti-aliasing, FSR 2, Clouds Volumetric, Scenery Detailed):

- a jet picked while the warm-up ran waited in one frame for its own shaders behind the warm-up's queue, and its
  pipelines compiled while drawing, one after the other, as `PIPELINE_MSAA` was the flight's and the turntable draws with
  MSAA 4×;
- the jet's model was read on the main thread (the F-35I's 2–2.7 s), on every start.

Godot 4.7 has the same frames as 4.8 (14.2 s and 28.2 s for the F-35I in one run each), so the new version is not the cause.

Now a jet the run shows for the first time comes in over frames (`turntable.gd _bring_in`): it waits for the warm-up's
end, its model is read on worker threads, its shaders compile, then its pipelines for MSAA 4× with the jet in the world
but out of the camera's sight, and then it shows. Its still picture stands meanwhile (modern-iaf/docs/front-end.md §12
"The still pictures"). The end of a warm-up is written to
`user://shader_cache/warm-up.txt` with Godot's version, the GPU's driver, the anti-aliasing and the list's length, so a
later start does not wait for it. One run waits at most 240 s for the warm-up, whatever jets are picked.

A page's first use of a kind of 2D drawing also waits behind the queue: the briefing map's fills and lines held the first
mission page opened in the warm-up for 13.4 s in one frame. The warm-up draws those kinds once, clear, before its queue
(`_draw_strokes`); the same page then draws in 0.04 s.

**The mission page in the warm-up** (2026-12-31, Iris Xe laptop, cold, one run each). Two things held its frames, both
beside the eight threads that compile:

- the briefing map's first read of the theatre's roads, towns and tile list, in Rust on the main thread. It is read
  behind the start picture now, 0.3 s (`front_end.gd _loading_line`);
- leaving the page waited for the map's tile decodes and for the ground preload's tasks, which stood behind the whole
  compile queue. Both are let go without a wait now: a task that has not started ends at once when it does, and its
  node is freed when its tasks have ended (`Settings.leave_tasks`, `TerrainPreload._free_dropped`).

| the longest frame | before | after |
|---|---|---|
| the first mission page | 1.7–2.4 s (3.9 s in an earlier run) | 0.8–1.9 s |
| leaving it for the Hangar or Arming | 5.5–8.5 s | under 0.45 s |

What is left is the page's own building (0.5–0.6 s), the map (0.2–0.3 s) and the preload's start. Less needs the map
made on a thread in Rust.

Iris Xe laptop, Godot 4.8, the player's settings, one run each (`modern-iaf/tests/_menu_stall_bench.gd`). The after
column's mission page is the warm one's with the briefing map's change (below); the before column's is the cold one's:

| the longest menu frame | before | after |
|---|---|---|
| cold, the Hangar's first jet | 3.9–5.3 s | its still picture until the warm-up's end (88 s after the Hangar opened; 155 s in a run beside a build), then 0.33 s |
| cold, the warm-up's 16-pixel view | 6.1–7.2 s | 0.33 s |
| cold, the F-35I picked during the warm-up | 28.2 s | 0.7 s (the page), the still picture until the warm-up's end |
| cold, the F-35I picked after it | 3.0 s | 0.09 s, the jet 3.1 s after the click |
| warm, the F-35I picked | 2.3 s | 0.09 s, the jet 2.3 s after the click |
| the F-35I's mission page: frames over 0.1 s, the longest | 10, 1.1 s | 3, 1.2 s |
| Fly to flying, cold, after the warm-up's end | 19.4 s | 19.4 s |
| Fly to flying, cold, 77 s after the launch | 40.8 s | 39.9 s |

Memory, cold: resident 0.7 GB when the Hangar opens, 3.2 GB at the warm-up's end and the same to the
last reading at 300 s (graphics 0.25 GB); without the warm-up 0.9 GB. On this laptop the driver compiles inside the game's process and keeps what it took.

The rest of the menus' own long frames: the missions' files are read once (`section_missions`: 30–76 ms, two to seven
times a page), the briefing asks for the runway's heading without making the map, and the briefing map draws its ground
apart from its roads, which every tile that came in drew again.

Left: the briefing map zoomed out to the whole theatre draws so many roads that Godot runs out of canvas buffers
("Element limit reached", also before this change); the first page after the launch; the first briefing of a run (above); the jet and
its stores built in one frame as they come in on the Arming page, 0.5–0.6 s; one frame of 1.8 s that waited in drawing
on that page, cold (one run; not seen again in six more, three opened in the warm-up and three after it, so its cause is open); the warm-up's own frames of 0.3–0.4 s, cold (its view, its end). Not
measured: the Mac, where Metal compiles the pipelines.

**The motion-vector shaders and the pipelines in the menus** (2026-12-14; the Mac's telemetry had a 95 s load of
mission 3112 with a 30 s hang in its first TAA frame). Measured on the Iris Xe laptop, Modern IAF's front end for
70 s, then mission 3112 (a scratch probe like `_preload_bench.gd`); cold: fresh `XDG_DATA_HOME`, `XDG_CACHE_HOME`,
`XDG_CONFIG_HOME` and `MESA_SHADER_CACHE_DIR`; warm: the same folders again. Heavy: TAA, Clouds Volumetric, Scenery
Detailed, Shadow reach Far; defaults: MSAA 4×.

| | heavy, before | heavy, after | defaults, before | defaults, after |
|---|---|---|---|---|
| worst menu frame, cold | 0.64 s (the list's load) | 0.72 s (the list's load) | 0.71 s (the list's load) | 1.28 s (the list's load) |
| the warm-up's other menu frames, cold | under 0.11 s | under 0.18 s | under 0.11 s | under 0.17 s |
| worst menu frame, warm | 20 ms | 23 ms | 20 ms | 18 ms |
| loading to flying, cold | 81.8 s | 19.7 s | 28.0 s | 16.0 s |
| longest loading frames, cold | 24.7, 24.5, 13.1 s | 6.8, 4.7, 2.7 s | 15.5, 4.4 s | 5.6, 3.7 s |
| loading to flying, warm | 11.1 s | 10.6 s | 10.0 s | 9.8 s |
| longest loading frame, warm | 2.2 s | 2.3 s | 2.3 s | 2.2 s |

With TAA, 34 pipelines compiled while drawing the 3D cockpit's first frame (13.1 s cold, 0.3 s warm; none with
MSAA 4×, and the same with Scenery, Shadow reach Far or the volumetric clouds off). The cockpit's viewport draws with
MSAA 4× whatever the flight's anti-aliasing (`cockpit_origin.gd`), and Godot compiles a mesh's pipelines for the
sample count of `PIPELINE_MSAA` only. So when the flight's is another, the warm-up sets `PIPELINE_MSAA` to 4× and
puts in the 3D cockpit's materials first (`_cockpit_samples`, step 4 above): their pipelines compile for 4× in the
background, and the cockpit's frame then takes 0.25–0.35 s (22 pipelines, from the drivers' caches: its meshes are
not the quads'). The flight's own start sets `PIPELINE_MSAA` back (`RenderOptions.apply_aa`).

**The loading's frames** (2026-12-14, second pass). The loading log names every frame over 100 ms with its parts
([logs.md](logs.md)), which is how the long ones below were found. What moved out of single frames:

- the build's sub-steps a frame each (the warm-up scenes, the radio, the addon, the render options, the cockpit cut,
  the 3D cockpit), and Modern IAF's kneeboard a frame after its addon (it reads every mission's file);
- the model detail packs: their textures made on the pack's worker task, the build waits for them over frames
  (`ModelDetail.packs_ready`);
- the road layer (Roads Detailed): opened on a worker task when the flight is chosen (`GroundRoads.open_ahead`; it
  took 0.4–0.7 s of a frame);
- the flight addon's scripts: loaded on a loader thread when the flight is chosen (`Settings.load_ahead`; 0.3–1.4 s);
- the particle pools (`gpu_fx.gd`): one a frame (the five at once took 1.3 s cold);
- the helmet display's blanking (`cockpit3d.gd _sight_more`): 24 meshes a frame (each mesh is read back from the
  GPU; all at once took 0.9 s); the loading waits for the last;
- the navigation lights: found from the cockpit-view model before the 3D cockpit goes in (0.5 s less);
- the airbase furniture: one kind a frame (`BaseFurniture.build`; the whole base took 1.3 s).

Measured on the Iris Xe laptop, Modern IAF's front end, then mission 3112 (the probe as above). Fly at 70 s, as in
the first pass: "before" is main of 2026-12-14 (the first pass), "after" this pass.

| | heavy, before | heavy, after | defaults, before | defaults, after |
|---|---|---|---|---|
| worst menu frame, cold | 0.79 s (the list's load) | 0.31 s | 1.23 s (the list's load) | 0.15 s |
| worst menu frame, warm | 19 ms | 46 ms | 20 ms | 18 ms |
| loading to flying, cold | 33.8 s | 27.0 s | 16.0 s | 13.0 s |
| longest loading frame, cold | 14.3 s (the scene's load, behind the warm-up's queue) | 4.0 s | 5.5 s | 3.0 s |
| loading to flying, warm | 10.4 s | 10.0 s | 9.7 s | 8.5 s |
| longest loading frame, warm | 2.4 s | 1.3 s | 2.2 s | 1.2 s |

Cold, the warm-up takes 88 s (heavy) and 27 s (defaults) in the menus; Fly after it ends: loading 16.2 s and 14.6 s,
longest frame 3.5 s and 3.2 s.

**The loading's frames, third pass** (2026-12-14). Measured as the player starts a flight: the probe follows the
mission page (`TerrainPreload.follow` from 5 s, as the front end does), then Fly at 70 s through `Fly.prepare` and
`TerrainPreload.fly`. The passes above started the flight scene straight away, so they missed three things of this path:

- **The 3D cockpit's sample count.** The mission page's prefetch (`prefetch_flight`) set `PIPELINE_MSAA` back to the
  flight's while the warm-up drew the 3D cockpit's materials at 4×: their 4× pipelines were never made, and the
  cockpit's first frame compiled 29 of them while drawing, 10.4–11.5 s cold. `RenderOptions.sync_pipeline_samples`
  now leaves `PIPELINE_MSAA` alone while the warm-up holds it (`ShaderWarmup.holds_samples`); the flight's own start
  (`apply_aa`) still sets it. That frame: 0.08 s cold, Fly after the warm-up's end.
- **The material list.** The recorder now prepares a Modern IAF mission as the front end does (`Fly.prepare`: the
  mission's jet, loads, hour). Its key no longer counts a saved material's metadata (a copy read back from the list
  with `msaa_4x` was taken for a new material): the list held 14 duplicates and is 77 materials now, the same shaders.
- **Work moved out of single frames:**
  - the parked jets' merged mesh: made on a worker thread from the glTF file's own data (`BaseFurniture._jet_surface`,
    no scene, no GPU read), started when the mission page aims the preload (`Airbases.make_ahead`); the build adds
    them once made. 1.2–1.6 s → 13 ms. The importer's simplified copies are drawn, one near and one far
    (modern-iaf/docs/base-furniture.md §5);
  - the 3D cockpit's clickable controls: their hit areas 32 a frame (`Cockpit3d.setup_more`, each reads its mesh
    back from the GPU; all 169 in one frame took 0.35 s); its baked light's image decoded ahead by the mission page;
  - the jet's, the cockpit model's and the vapour's light spots (`NightLights.light_spots`): read from the model's
    parse in memory (`Gltf.surface_arrays`, no GPU read), once per model node (the vapour walked the same vertices
    again); the cockpit cut likewise;
  - the nearest base's first update (its mask, 3159 × 4004 at Ramon, decoded ahead by the mission page; its signs)
    and the roads' in a build frame of their own; the navigation lights a frame before the 3D cockpit's model; the
    loading screen's first frame before the start is chosen.

Iris Xe laptop, mission 3112, the mission page from 5 s, Fly at 70 s; "before" is main of 2026-12-14 (the second pass)
on the same probe:

| | heavy, before | heavy, after | defaults, before | defaults, after |
|---|---|---|---|---|
| worst menu frame, cold | 2.19 s | 2.59 s | 0.57 s | 0.33 s |
| worst menu frame, warm | 1.18 s | 1.66 s | 0.47 s | 0.21 s |
| loading to flying, cold | 23.2 s | 27.3 s | 11.3 s | 9.0 s |
| longest loading frame, cold | 10.9 s | 4.5 s | 3.3 s | 2.5 s |
| loading to flying, warm | 6.8 s | 6.2 s | 7.5 s | 5.6 s |
| longest loading frame, warm | 1.59 s | 0.39 s | 1.53 s | 0.33 s |

**The fourth pass** (2026-12-15). The probe above, with a timing of `RenderingServer.force_sync()` (the renderer's
queue of calls from other threads) and of each part of the frame:

- **The flight scene's sky.** The heavy menu frame of 1.2–2.6 s was the flight scene's own `ProceduralSkyMaterial`
  (`terrain_view.tscn`), made when the scene's load on its loader thread ends: its shader is made on the main thread
  in the next queue flush, after the warm-up's TAA view, and that frame waits until it is compiled (made before the
  view: 9 ms; after it: 0.86–1.0 s, warm). The recorder skipped built-in sky materials, so the list never held it. It
  keeps them now (`_sky`), and the list holds the scene's from a recording with `FM_PREFS=sky=original` (Modern
  IAF's default sky replaces it once the flight starts, but its load makes it whatever the setting).
- **Shaders made from code.** Each of sixteen scripts (the particles, the damage effects, Model detail, the
  scenery's variants, the cockpit's passes…) made a new `Shader` from its code at every flight start; made while TAA
  draws, each held its frame until compiled (the effects step: 2.2–5.1 s cold, no pipeline compiled in it). They take
  `ShaderWarmup.shader(code)`: one shader per code, the list's own when it holds that code (registered as the list
  loads, made and compiled in the menus with its motion-vector variants).
- **The scenery's ground check.** `Scenery.ground_ready` walked every cell of the layer (≈ 4 000), 35–45 ms a call,
  and the loading calls it three times a frame; it walks the cells around the focus now (`_around`, as `_reselect`).
- **The nearest base's and the roads' first update** a frame each (0.21 s together, warm).

Iris Xe laptop, mission 3112, the mission page from 5 s, Fly at 70 s; "before" is main of 2026-12-14 (the third
pass), the same probe. The worst menu frame leaves out the launch's first frame (1.3–1.6 s, Godot's own start):

| | heavy, before | heavy, after | defaults, before | defaults, after |
|---|---|---|---|---|
| worst menu frame, cold | 0.73 s | 0.34 s | 0.41 s | 0.36 s |
| worst menu frame, warm | 1.32 s | 0.33 s | 0.20 s | 0.24 s |
| loading to flying, cold | 22.3 s | 18.0 s | 9.3 s | 6.4 s |
| longest loading frame, cold | 3.6 s | 3.2 s | 2.4 s | 2.4 s |
| loading to flying, warm | 5.7 s | 3.4 s | 5.6 s | 3.1 s |
| longest loading frame, warm | 0.30 s | 0.27 s | 0.34 s | 0.23 s |

The same code gave a heavy cold menu frame of 0.73, 1.58 and 2.50 s in three runs before this pass: the sky's frame
grows with what the worker threads compile at that moment.

Open, frames over 0.25 s left on the laptop:

- cold, Fly before the warm-up's end (85–105 s heavy, ≈ 25 s defaults): frames of 2–3.2 s drawing (the loading's
  warm-up scenes, the effects, the bases' and the roads' first update), each waiting for the 4–12 pipelines Godot
  compiles on its worker threads for what the frame first draws. Godot tells no script when a pipeline is ready, and a
  surface it has not compiled holds the draw until it is;
- cold, menu frames of 0.25–0.36 s while the mission page's first frames and the list's materials are made together;
- warm, heavy: the first frame after the build (0.27 s, every node's first process) and one menu frame at the mission
  page's start (0.33 s, the warm-up's last quads with the page's prefetch).

Tried 2026-12-14 and dropped:

- the view from the list's load on, before the materials are made: every material made after it waited for its
  motion-vector variants, 0.6–5 s per material, 24 menu frames over 0.25 s;
- the view right after the materials, the quads from then on: each quad waited for its shader's variants still
  compiling, 0.25–0.5 s per quad and one 4.5 s frame;
- each material made eight quads ahead of its quad: the same;
- the quads before the view and the view 20 s later: the view's first frame waited for every quad's shader and
  pipelines at once, 10.7 s.
- each material drawn on a tiny mesh of every vertex format the flight draws it with (the recorder listed them), in
  place of the quad (third pass): the cockpit's 11 s frame stayed (its cause was the sample count, above), and the
  warm-up took 84–103 s cold, heavy, against 67 s, so a Fly at 70 s met more of its compiles (loading 41.7 s).
- the warm-up's quads taken out of the world when a flight starts before the warm-up's end (fourth pass): the cold
  frames of 2.5–3.75 s stayed;
- the flight's 3D view (and the 3D cockpit's) off until the ground, the models and the compiles queued meanwhile were
  in (fourth pass): the waits moved to other frames (the effects step 5.9 s), loading 26.1 s cold, heavy.

### 1.7 Temporal upscaler (Anti-aliasing FSR 2)

Anti-aliasing FSR 2 sets the viewport's `scaling_3d_mode` to `SCALING_3D_MODE_FSR2` (AMD FSR 2.2), or to
`SCALING_3D_MODE_METALFX_TEMPORAL` on Metal (cheaper there, docs/graphics-research.md §3.10; the row then reads
MetalFX). MSAA and TAA are off: the upscaler accumulates jittered frames with the motion vectors and anti-aliases
itself. The Upscaling row sets its input scale; Native (1.0) uses it as anti-aliasing only.

The look, from `tests/godot/_temporal_shot.gd` (mission 231, Iris Xe, 1920×994 window, the jet moved at a fixed step per
frame), against the default MSAA 4x, TAA and Quality spatial:

- **Distant jets.** A jet crossing at 250 m/s, 5 km away, is a dark shape of a few pixels with MSAA 4x. TAA and
  Native FSR 2 keep a faint dot; Quality FSR 2 loses it almost fully; Quality spatial keeps a soft blob. At 10 km the
  jet is under a pixel: one faint pixel with MSAA 4x, nothing with the others. The temporal methods average a
  sub-pixel object that moves across the jitter pattern away.
- **Ghosting.** No trails seen behind the jet rolling 90°/s at 60 m and 300 m/s, nor around a fireball. Quality FSR 2
  draws the ground in motion a little softer than native.
- **The cockpit, HUD, MFDs and the F-35I's panoramic display** (`cockpit/pcd.gd`, a Control) are canvas items drawn
  after the upscale: the same in every mode.

Cost (inferred, not measured on the Iris Xe): the motion-vector pass is what TAA pays already. FSR 2's own passes
cost more than TAA's resolve: on the M4 Pro at 4K, Quality FSR 2 took 11.3 ms against 8.3 ms for native TAA and
9.4 ms for Quality MetalFX temporal (§3.10 there). On the Iris Xe, expect Quality FSR 2 near native TAA (the 3D
scene at 0.59 of the pixels pays for the passes) and Native FSR 2 above it. To measure, run
`BENCH_SET=antialiasing=temporal,upscaling=quality IAF_DEFAULT_SETTINGS=1 godot --path iaf-reborn --resolution 2560x1440
-s ../tests/godot/_flight_bench.gd` against `BENCH_SET=antialiasing=taa` and the default (§3.1), on an idle machine;
or `tests/godot/_upscale_probe.gd`, which cycles the modes in one process.

Making FSR 2 the only anti-aliasing and upscaling choice was considered and rejected (2026-10-26): it fades the
distant jets above, which matter most in a flight sim. MSAA 4x stays the default.

### 1.8 Roads (Graphics → MORE "Roads" Detailed)

Detailed draws OpenStreetMap's roads on the ground near the camera (ours, docs/deviations.md §2). The data is setup's
road layer ([scenery.md](scenery.md) §6). Without it the row's Detailed reads "Not downloaded" and nothing is drawn.
Detailed also draws the lane markings and the railways up close, and adds lamps along the lit roads at night (§5.1).

**The mask** (`iaf_avionics::roads::mask`, made by `IafRoads.request_mask` on a thread of the extension's own; a plain
thread, so nothing waits at the quit). It covers 2048 × 2048 texels of 2 m (4.1 km square) around the camera, RG8
(8 MB, no mipmaps). Modern IAF (`Settings.scenery_ortho()`, `IafRoads.set_far_mask`, shader global `ground_roads` 2):
6 m texels (12.3 km square), every road drawn to 5.5 km as dark asphalt (sRGB 70 / 70 / 72), 2.5 m wider each side, the fade where the
photo shows the road capped at 30 % (modern-iaf/docs/scenery.md §7):

- R: the signed distance from the texel's centre to the nearest road's edge, 128 + 16 per metre, up to 8 m either way
  (negative on the road). Read with bilinear filtering, a distance field keeps a sharp, straight edge at any
  distance, where a coverage mask of the same size blurs over 2 m.
- G: that way's attributes: bit 7 paved, bit 6 a railway, bits 0–5 its width drawn in half metres (up to 31.5 m).
- The ways drawn: classes motorway to track, at the layer's width (OSM `width`, else lanes × 3.5 m, else by class);
  a motorway or trunk road with a 1 m paved shoulder each side (inferred: the width is mostly lanes × 3.5 m, and these
  roads have shoulders); railways as a 4.5 m ballast bed (inferred: sleepers 2.6 m, the bed wider at its foot; the
  two tracks of a double line, their centres 4–4.5 m apart, make one bed; two tracks under 6 m apart get ballast
  between them too: at 4.8 m their strips left a seam of specks). Tunnels and the pieces off the ground
  (airbases and their 1200 m ring, World scale Real's sites, the 1998 sea) are left out.

**The marking mask** (`iaf_avionics::roads::marks`, made with the road mask on its thread, the same centre, its own
rect `road_marks_rect`): 1024 × 1024 texels of 2 m (2 km square), RGBA8 (4 MB, no mipmaps), from the marked ways only:

- R: the signed offset from the nearest marked way's centreline, 128 + 16 per metre (positive on the right of its
  direction). Across a straight way it changes linearly, so bilinear filtering keeps it exact; the road mask's
  distance to the edge folds at the centreline and cannot place a centre line.
- G: the metres along the way modulo 30 m (both dash periods fit it whole), in 256ths.
- B: its markings: bits 0–3 the lanes (round(width / 3.5 m); a two-way road an even count), bit 4 one way, bit 5 no
  median line, bit 6 a railway, bit 7 edge lines.
- A: its half width in 16ths of a metre.
- The ways marked: paved motorway and trunk carriageways and ramps (edge lines, a dashed line between their lanes),
  paved two-way primary to tertiary roads of two lanes or more (a dashed line between their lanes: the centre line on
  two lanes), railways (two rails). A texel holds the way within its half width + 3 m (a motorway's or trunk road's
  3.5 m): the shader's four taps reach 2√2 m.
- A median texel holds two carriageways. A texel by a one-way carriageway's left lane edge (outside it, or less than
  0.5 m inside) with another carriageway in reach that has the texel by its left lane edge too: R and G the two's
  offsets from their left lane edges (negative into the median), the eastward-running one first; B edge lines and one
  way, no lanes. So each median line interpolates across the seam between the two carriageways' texels, as the
  railways' rails do. The two lane edges must be at least 2.7 m apart: from there every texel a median line's taps
  reach holds both. Closer (the two strips merge into one road), or beside another kind of way, the texel keeps its
  own way's values and gets bit 5: no median line.
- A railway texel holds up to two tracks, so a double line's seam serves the rails on both sides: R and G their
  offsets, A the metres along the nearer one (modulo 12 m: its sleepers). The offsets are signed toward one side for
  every way whatever its direction (the side right of the track run south-eastward), and the two are written in the
  order of their offsets: along a pair of tracks each slot holds the same track, and a texel with one track fills
  both. A way's own segments are merged first (past a bend another segment's cap gives another offset). B bit 0 says
  which slot A belongs to. The distance along runs south-eastward too, so the shader knows its direction from the
  offset's gradient.
- "South-eastward" is decided once per way, from its segments' summed direction. Decided per segment, it flipped at
  a vertex wherever a curve turned through north-east: 8325 of the layer's motorway, trunk and railway ways had such
  a vertex.

`terrain/ground_roads.gd` asks a new mask when the camera is 500 m from the last one's centre and shows it when made
(`ImageTexture.update`), its marking mask the next frame (`IafRoads.take_mask`, then `take_marks`; each mask sets its
own rect with its texture, so the frame between draws the old markings where they were). Over Tel Aviv a mask is made in 75–135 ms (block files read, every road rasterised). The
marking mask holds at least 524 m around the camera.

**The shader** (`terrain.gdshader`, global `ground_roads`): a road pixel gets the road's colour over the imagery,
before the airbases' surface and below the towns' night glow (so a lit road reads at night).

- Where: within 1.5 km of the camera (fading from 1 km), pixels up to 3–6 m across (beyond that the 2 m mask
  under-samples), off the sea and the water.
- Only where the imagery is too coarse to show the road: the strength rises from 0 to 1 as the imagery's texel grows
  from 0.25 to 0.6 of the road's width. The Survey 2 m photo shows the main roads in its own pixels and gets only the
  narrow streets and tracks; the 1998 imagery outside its insets gets every road; Sentinel-2 (10 m) every road.
- The colour: the photo blurred to ≈ 16 m gives the tone. Asphalt goes 85 % toward real asphalt's grey (albedo
  0.07); a dirt road is a paler, warmer version of the ground. Patches of ≈ 40 m and a grain of ≈ 1 m vary both. With
  Ground textures ambientCG, the asphalt or gravel texture where it resolves.
- A railway's bed: dark grey crushed stone browned by rust and brake dust (albedo ≈ 0.09, inferred), with a speckle
  of ≈ 5 cm stones; drawn at full strength over any imagery, as no photo here shows its sleepers and rails.
- The edge: the anti-aliasing width is the distance's change to the next pixels' ground (three taps of the mask, only
  near a road; one tap rejects the rest).

**Markings** (`road_paint`, on the drawn roads only): within 380–500 m of the camera and on pixels under 0.6–1.2 m.
The sizes are Israel's out-of-town ones[^il-signs] (the mask does not know a town's streets from a road's).

| Line | Where | Size, colour |
|---|---|---|
| Lane line (sign 801) | between a road's lanes (the centre line of a two-lane road) | 0.15 m, white (albedo 0.6); dashes 3 m with 12 m gaps on a dual carriageway (motorway, trunk), 2 m with 4 m gaps on a single one |
| Edge line (sign 807) | motorways and trunk roads, on the shoulder by the outer lane (a one-way carriageway its right) | 0.15 m, yellow |
| Median line (sign 803) | a one-way carriageway's left, on the shoulder by its leftmost lane | two lines of 0.1 m, 0.1 m apart, white |
| Sleepers | each track: 2.6 m long, 0.25 m wide, one every 0.6 m[^sleeper] | weathered concrete (albedo 0.18) |
| Rails | each track: its two rails at the standard gauge | 0.07 m, rust-dark steel (albedo 0.05) |

The regulations give the dashes as "gap:paint" (רווח:צבע) 300:1200 cm on a dual carriageway, 200:400 on a single one
and 100:200 in towns. That the first number is the dash is inferred: the dense warning line 805 is 100:50, so its
paint is the longer part. The regulations put sign 803 on a dual carriageway's left "also where there is a median"
(p. 369) and on "the left side of the leftmost lane of that carriageway" (p. 370). The same paint is used outside
Israel (inferred).

A median between two carriageways under 6 m (between their lane edges) is paved in the road mask (inferred: a narrow
median is paved up to its barrier; the 2 m mask under-sampled the strip of ground left between the two shoulders into
jagged specks). Its edge is where the median widens past 6 m.

Each line and dash is box-filtered over the pixel's footprint across and along the way (the offset's and the
distance's change to the next pixels, from the four taps of one `textureGather` per channel), the airbases' `ab_band`
/ `ab_train`: a far line thins into its average instead of shimmering. Four taps of two ways (a junction, two
carriageways side by side) are not mixed: their offsets or distances differ by more than 3.2 m, or change at another
rate than a metre per metre. An edge or median line reads each tap's offset from its way's lane edge (a median texel's
from the carriageway tried). A track's sleepers: each of the four taps whose distance along is this
track's (B bit 0) carries it to the pixel along the track's direction, the offset's gradient turned a right angle;
their bilinear mean places the sleeper. So a sleeper ends cleanly where the taps reach the other track's texels.

**Alignment.** Over Ramat David and Tel Aviv a drawn road lies on the photo's road: the layer is warped into the
engine frame by the scenery's georeference (scenery.md §6.1). The test checks every way's segment middles fall on road
texels, and over the Ayalon the motorway's and the railway's points on their strips and marked.

**Cost** (Intel Iris Xe, 2560 × 1440, mission 231 at 250 m over the Ayalon, `tests/godot/_airbase_shot.gd`
`SHOT_BENCH=ground_roads`, which switches the global every 120 frames, 12 pairs): GPU +0.14 ms (median; quartiles
+0.06 / +0.46). Memory: the mask texture, 8 MB. The first version sampled the mask for every pixel of the ground
(the texture without mipmaps at grazing angles): +5 ms.

Flying (`tests/godot/_flight_bench.gd`, `BENCH_BEST=1`, Night lights Detailed, `BENCH_AT=314600,536000`: north along
the Ayalon at 250 m/s, 20 s per leg; two runs each, 2026-10-29; the runs' own noise is ± 2 ms):

| Frame, ms (fps) | Roads Original | Roads Detailed |
|---|---|---|
| day, 150 m | 21.4 / 22.3 (45–47) | 22.0 / 23.7 (42–46) |
| day, 600 m | 25.2 / 29.4 (34–40) | 25.8 / 27.4 (37–39) |
| night, 150 m | 21.8 / 22.6 (44–46) | 22.9 / 22.7 (44) |
| night, 600 m | 25.8 / 26.3 (38–39) | 26.4 / 26.5 (38) |

About +0.5 ms (2–3 %), every run above 34 fps. A new mask costs the main thread 2.4–3 ms when it arrives (every
2 s at 250 m/s; made in 75–135 ms on its own thread). The worst frames (60–110 ms) come with the terrain's streaming
in both columns. Video memory: +8 MB.

With the markings, the railways and the road lamps outside Israel (the same route and settings, mission 311, day at
11:00, 2026-10-30; the window under Wayland held the frame at 60 fps, so the GPU time per frame compares the two):

| GPU, ms per frame (fps) | Roads Original | Roads Detailed |
|---|---|---|
| day, 150 m | 12.81 / 12.98 (60) | 13.38 / 13.68 (59–60) |
| day, 600 m | 16.13 / 15.98 (60) | 15.55 / 16.82 (48–58) |
| night, 150 m | 12.12 / 12.13 (60) | 12.81 / 12.62 (60) |
| night, 600 m | 15.49 / 15.41 (60) | 16.42 / 16.07 (58–59) |

About +0.6 ms of GPU (4 %). The 48 fps run had 35 ms of process time (the terrain's streaming), the other Detailed
600 m run 58 fps. Video memory: +12 MB (the 8 MB road mask and the 4 MB marking mask). Both masks shown in one frame
cost the main thread 3.3–4.8 ms on average (5–11 ms at most); shown a frame apart (2026-10-30, the same route, one run
day and night with the sleepers): the road mask 2.3 / 2.6 ms on average (2.9 / 5.8 ms at most), the marking mask the
next frame 1.0 / 1.1 ms (at most 1.8 ms), as the road mask alone before; GPU 13.3 / 12.9 ms at 150 m, 16.9 / 16.0 ms
at 600 m.

With the median lines, the paved medians and the sleepers' new ends (2026-10-30, the same route and settings, one run
each, the window under xvfb): GPU 14.82 / 18.37 ms per frame at 150 / 600 m with Roads Original, 14.71 / 17.98 ms
with Detailed: no cost above the runs' own noise. The marking mask's edge-lined ways are rasterised a second time
(their two carriageways per texel), and the road mask reads the median and track pairs too: both masks over the
Ayalon take ≈ 100 ms on the mask's own thread, were ≈ 75 ms.

Tried and dropped (2026-10-29): the road drawn at full strength over the Survey 2 m photo. Its roads already show;
a uniform grey band hid the photo's lane paint, shoulders and the trees over the streets.

Tried and dropped (2026-10-29, the markings):

- The markings drawn over the imagery where it shows the road itself (the Survey photo, Tel Aviv's kept inset): over
  the Ayalon the white dashes and yellow edges floated over a blurred ground that showed no lanes of its own to match.
  Now they are drawn only on the roads drawn.
- The edge lines from the road mask's edge distance: where two carriageways touch, the mask's tiny gaps between them
  drew yellow diamonds. Then the edge lines from the marking mask on both sides: the two carriageways' median edges,
  each from its own way's texels, broke into pieces. Then a one-way carriageway had only its right edge line, and the
  1 m shoulders closed the gaps (the median line came on 2026-10-30, below).
- A 3 m railway strip: a double line's two strips left a gap under a texel wide that wavered along the line.

Tried and dropped (2026-10-30, the railways):

- One way per marking texel: a double line's inner rails broke into dashes where the two tracks' texels met.
- The tracks' common side taken from the segment running east: a north–south line's segments fall either side of
  due north, and the slots swapped from segment to segment (rails in patches). Now south-east: only a line within a
  few degrees of north-east can swap.
- The sleepers placed by the world position along the offset's gradient: the gradient changes a little from texel to
  texel, and times a few kilometres of position the sleepers wavered into a moiré. Now by the distance along.
- The bed at the imagery's strength (half over the Survey photo): it read as a pale slab with the photo's patches.

Tried and dropped (2026-10-30, the median line and the sleepers' ends):

- The sleepers' band at its average tone where a track's four taps reached the other track's distance along: light
  triangles at the sleepers' inner ends between the two tracks.
- The median line from texels of either carriageway alone, as the right edge line: where two carriageways' strips
  touch or overlap, the offsets of both folded at the seam and passed the shader's checks in some cells: white glyphs
  between the carriageways. Then median texels only outside the lanes, with "no line" values: the texels inside the
  lanes by the seam still mixed. Now bit 5 on every texel of a carriageway by such a seam.
- A concrete barrier (0.6 m) half way across the paved median, from the median texels: a cell whose taps reach a
  carriageway's lanes mixes the two carriageways' values, and the barrier grew a saw of spikes. Without a barrier the
  median reads as a painted one (sign 815).

Open: two parallel ways running within a few degrees of north-east on the whole can still take opposite sides (their
rails or median lines break where the slots swap); the town sizes (0.1 m lines, 1 m dashes with 2 m gaps) are not
used; within 1200 m of an airbase the roads are cut off the ground by the road layer (scenery.md §6.1), so the base's own
access roads stay the imagery's.

### 1.9 Colour grading (Graphics → MORE "Colour grading" Natural)

The imagery is a photo: its colour already holds the sun's light. The terrain shader lights it again (the sun and
the ambient light), and the AgX tone mapper then pulls bright ground toward grey-white. Over Modern IAF's tan desert
(the tiles' sand 242 / 209 / 167) the picture showed pale cream at 198 / 182 / 163 (modern-iaf/docs/terrain.md §9).
Natural grades the picture in three parts (`shared/terrain/render_options.gd`, `GRADE_*`):

- **Albedo** (`terrain_grade`, the global the terrain shader reads; 0 = off): the imagery's colour c becomes
  c / (1 + GRADE × m), m the luminance of the photo's ≈ 32 m mean (its colour four mip levels coarser), at the end of
  the fragment, after the roads, airbases and ground textures. Bright ground darkens most, toward a real ground's
  reflectance; dark ground changes little; the hue and saturation stay. One factor over a neighbourhood keeps its
  local contrast: the first version, by the pixel's own luminance, flattened the Negev's wadis (its slope at sand is a
  seventh; 2026-11-09, modern-iaf/docs/terrain.md §9.1).
- **After the tone mapper**: the Environment's adjustments, contrast GRADE_CONTRAST and saturation GRADE_SATURATION,
  over the whole 3D view.
- **Exposure** (with the Atmospheric sky's auto-exposure, §1.2): the target luminance × GRADE_EXPOSURE, so the
  darker ground does not raise the exposure back.

Original (the default) leaves all three untouched: the global is 0 and the Environment keeps its own adjustments.
Modern IAF had Natural in its profile, with a gold tint on the land (`terrain_grade_tint` 0.86 / 0.78 / 0.43), from
2026-11-09 to 2026-11-13; dropped for the original game's Original (modern-iaf/docs/terrain.md §15). The values were chosen on 2026-11-09 from six sets at four poses
(modern-iaf/docs/terrain.md §9.1): GRADE 3.0, contrast 1.15, saturation 1.1, exposure 0.6. The knee costs +0.08 ms
GPU on an Iris Xe 500 m over the Negev (in-place bench, quartiles −0.03 / +0.12). The adjustments' pass is estimated
at 0.1–0.2 ms. No video memory.

Tried and dropped (2026-11-09 to 2026-11-13): the photo's detail gain (the global `terrain_photo_detail`, 2.5 then 4.5
in Modern IAF): the luminance of the band between the photo's ≈ 4 m and ≈ 32 m means raised by that factor, for the
sim's Survey photo flattened by its colour match to Sentinel-2. It turned the Judean hills' scrub into a gold-black
speckle; the user's verdict and the pictures in modern-iaf/docs/terrain.md §15.

### 1.10 A frame's cost on the Iris Xe (Modern IAF)

Measured 2026-12-27 on the laptop (Intel Iris Xe) at 1920 × 1080 with the default graphics, vsync off, no other render
running (load 1–3), with `modern-iaf/tests/_jet_cost_bench.gd`: a jet put in the air by the bench, then on autopilot at
15,000 ft for up to a minute. Combat and the floating origin's move (§11) are not measured.
`BENCH_SPIKES=<ms>` names the long frames (`DEBUGINFOD_URLS=` empty keeps a crash's backtrace from downloading 1.4 GB of
symbols); `BENCH_PROF=1` or `gpu` with `tools/gd_profile.py` names their functions or the GPU's passes. An empty project
in the same hidden window has no long frame.

**The freeze.** A base that becomes the nearest one within 32 km comes in (§7), in the bench as on any route past a
base. Built in one frame it took 558 ms: its paved mask read, mipmapped and uploaded (237 ms), the fence of 5,021 posts
(about 200 ms) and 92 signs (30 ms). Then came frames of 60–130 ms for each size of shelter and for the parked jets'
tail numbers. Now worker threads make the mask (`airbases.gd` `_mask_task`), the fence and the shelters
(`base_furniture.gd`), the signs take `SIGNS_MS` of a frame, and one parked jet a frame gets its number. While the
flight loads, the mask is waited for. Test: `modern-iaf/tests/test_base_arrival.gd`.

| flight | median | longest frame |
|---|---|---|
| F-16I, before (40 s) | 38.9 ms | 558 ms |
| F-16I, after (60 s) | 30.1 ms | 64 ms |
| F-15I, after (60 s) | 29.4 ms | 69 ms |
| F-16I at 500 ft and 600 kt, Nevatim to Hatzerim (34 km), before | 40.1 ms | 604 ms |
| the same, after | 34.7 ms | 109 ms |

Low down the GPU takes 32.1 ms a frame in place of 38.0 (medians). Hatzerim becomes the nearest base 17.3 km out; its
fence, mask, furniture and signs are all in 450 m later, at 16.8 km.

**The GPU by pass** (ms a frame, F-16I in flight; the visual profiler):

| pass | before | after |
|---|---|---|
| flight: opaque | 29.69 | 20.45 |
| flight: sky's radiance ("Setup Sky") | 2.39 | under 0.01 |
| flight: depth pre-pass | 1.32 | 2.48 |
| flight: shadows | 0.76 | 0.72 |
| flight: sky, transparent | 1.27 | 1.14 |
| flight: MSAA resolve, exposure, tonemap | 1.70 | 2.37 |
| cockpit: sky's radiance | 2.38 | 0.05 |
| cockpit: depth, opaque, transparent | 4.41 | 4.18 |
| cockpit: shadows | 1.12 | 1.06 |
| cockpit: resolve, tonemap | 0.60 | 0.58 |
| displays, final canvas, the rest | 1.0 | 0.9 |
| **all** | **46.7** | **34.0** |

The whole GPU time in the other jets went from 43.7 to 26.1 ms (F-15I) and from 42.2 to about 26 ms (F-35I).

- **The cockpit's mask** (`cockpit_mask.gdshader`, `cockpit_origin.gd` `mask()`). The cockpit is a picture laid over the
  flight's view, so the ground behind the panel was shaded and then covered. A quad at the near plane now covers the
  pixels where that picture is opaque, a margin of 0.4 % of the view (8 pixels at least) inside its edges, because the
  heat haze and the half-size clouds read there. Off with TAA, FSR 2 and MetalFX temporal, which read the depth and the
  motion under the cockpit, and with the volumetric clouds, whose history goes by the depth. Checked with the flight
  paused, mask on and off, byte for byte the same: F-15I, F-15C and F-35I ahead, down and at night, the F-35I's helmet
  video, the F-15I upscaled. The goggles have noise of their own: on and off differ about as much as two pictures with
  it on.
- **The sky's radiance.** Godot 4.8 renders it again after any write to the fog's colour or density, or a turn of the
  sun. Both were written every frame, and once a second to the cockpit's own environment, whose fog is off. They are
  written in steps too small to see: an 8-bit step of the fog's colour, 0.5 % of its density, 0.05° of the sun (12 s of
  its real path). Measured in the F-16I with the clock run at a second or two a frame, the sun from 16° up to 2° down
  at dawn and dusk, and in a climb through the haze: the picture's mean changes by at most 0.4 of 255 levels from one
  frame to the next, but for the change to the night's sky, which is the same without the steps.
- **The ground's shader** is the rest: without the terrain the opaque pass is 0.9 ms. No single part stands out: each of
  far detail, ground textures, roads, airbases, terrain close up, warm tone and water, switched off alone, gives 1.4 ms
  or less. MSAA 4× about doubles it, also with a shader that only reads the photo (5.5 → 11.8 ms). The view draws
  294,000 triangles, so the likely cause is triangles near a pixel in size, each shaded at its edges (inferred; open).
  The scenery costs nothing measurable from 15,000 ft.

**Would change the look, not built** (F-16I, flight frozen, of 33–34 ms; two runs):

| option | GPU gain |
|---|---|
| MSAA 2× in place of 4× | 4–7 ms |
| no MSAA, FXAA | 12 ms |
| no MSAA | 13 ms |
| Upscaling Quality (0.77) | 1.5–3.5 ms |
| Upscaling Balanced (0.67) | 5–7 ms |
| no shadows | 1–2 ms |

**The displays' strokes.** Every anti-aliased polyline or arc is three polygons in Godot, each with GPU buffers of its
own: about 27 µs a call on the main thread, and the displays made up to 230 such calls a frame (F-35I). `IafStrokes`
(`crates/iaf-avionics/src/strokes.rs`) collects them and draws one triangle array, with the vertices Godot's own code
makes, so the pixels are the same. The Real HUD's lines, circles and arcs (`hud.gd` `_draw_prims`), the panoramic
display's and the tactical display's strokes (`pcd_formats.gd`), the F-16's HSD and the warning displays' rings go
through it. Lines and circles that leave their window are cut in Rust in the same call, the map's fill and outlines
too (`map_clip.rs`: its polygons are split into triangles once, when the map is loaded).
`tests/godot/_strokes_shot.gd` draws random shapes with Godot and with `IafStrokes`: lines, polylines, arcs, dots and
dashed circles are the same byte for byte, all mixed within 1 level of 255 at a few pixels, clipped ones within 2
where a track crosses itself (the runs are drawn in another order).

**The switches' states** (`cockpit3d_controls.gd` `sync()`). The jet systems' switches are read in one call
(`IafFlight.switches`), each other system has its own function in a dictionary in place of a chain of 60 names, and a
switch without a state is not asked.

The scripts' time in the cockpit (`_jet_cost_bench.gd`, 12 s a run, 1920 × 1080, the Iris Xe, 27 December 2026; the
mean ms a frame, before and after in turn, on a machine with other work: single runs lie up to 4 ms off the mean):

| jet | runs each | scripts before | after | the process's CPU before | after | GPU before | after |
|---|---|---|---|---|---|---|---|
| F-15I | 2 | 22.4 | 17.6 | 35.9 | 30.4 | 27.3 | 28.0 |
| F-15C | 5 | 22.1 | 17.6 | 37.0 | 31.8 | 30.5 | 31.5 |
| F-35I | 2 | 22.4 | 14.0 | 35.3 | 24.5 | 27.6 | 27.7 |
| F-16I | 2 | 18.6 | 13.6 | 34.8 | 29.1 | 33.2 | 34.2 |
| F-16D | 4 | 18.3 | 15.7 | 34.8 | 31.6 | 33.6 | 34.1 |

The GPU sets the length of the frame (29 to 35 ms), so the mean frame stays as long; the saved time is the CPU's. The
same flight frozen, drawn before and after in all five jets (nine to twenty-one views each, their displays and the HUD):
every pixel is within 2 levels of 255, the F-35I's gun count apart, which is another number, and what two runs of the
same build differ in too (the subtitle, the frame rate and 22 pixels of one F-15C display).

**Tried and dropped.**
- A plain Godot line (`draw_line`) costs about 0.5 µs, so a run of lines alone stays Godot's lines.
- The `i_overlay` crate as the map outlines' clip changed pixels: it moves the points to a grid of its own. The cut
  against an upright rectangle needs no crate.
- Fewer points in the arcs would change their look.

**Left.** The terrain's image reading and texture compression run on worker threads, not in the frame; while four of them run,
frames are longer (not measured apart). Compressing Modern IAF's 11,000 tiles at setup would end that, for about 7.7 GB
of disk.

### 1.11 The daylight look (Modern IAF)

By day Modern IAF's light, colours, cockpits and jets follow photographs (`shared/util/real_look.gd`, on through
`Settings.real_look()`). It has no switch in Preferences; `--safe look` leaves it out. It comes in over the sun's
first 4° and is gone at night, so the night, the goggles and the 1998 game keep their own light.

**Why the picture looked painted** (30 December 2026, six fixed scenes of `modern-iaf/tests/_realism_shot.gd` beside
photographs):

1. **The light in the shade was too strong and had no direction.** On a parked Sufa's apron at noon the sunlit asphalt
   showed 4.5 times as bright as the jet's shadow, in the same neutral grey. A clear day's is about 5 to 7, and blue.
2. **The cockpit's parts gave light of their own.** Every F-16 panel, label and dial glows by its texture × 1.6 of the
   sun, whatever stands over it (`cockpit3d.gd` `FILL`): the footwell showed as bright as the panels.
   The display glass mirrored the whole sky over its pages, so a black page read navy.
3. **The jets had an even skin.** The F-15s' bodies have one roughness (0.6) from nose to tail, and no jet had enough
   shade where its parts meet: the Sufa's intake was as light as the belly beside it.

**The parts.** Each is alone on one switch for the tests (`use(flight, parts)`):

| Part | What it does | Where |
|---|---|---|
| light | the ambient light without a direction × 0.7; the sky's share stays, so shade turns bluer | `terrain_view.gd` `_update_time_of_day` |
| camera | contrast 1.05 and saturation 0.88 after the tone mapper (the Environment's adjustments, which the sharp cockpit of Upscaling follows) | `grade()` |
| cockpit | on the F-16s: 45 % of the fill from the canopy (modern-iaf/docs/cockpit.md §5.5); shade to black in the footwell and where little light gets in; printed black a little lighter and white a little darker; display glass with 0.2 specular. The F-15s and the F-35I have their own canopy light and baked shade; from the look they take the black footwell | `cockpit3d.gd` `LOOK_*`, `cockpit3d_light.gdshader` |
| surface | on the jets, a contact shade baked per vertex; on the F-16s and F-15s also Model detail's painted metal (§9) over their own maps: fine relief, uneven sheen, faint stains. A paint sheet that has its own wear says so and takes none (below). The F-35I keeps its own even coat | `dress()`, `model_detail.gd` `dressed()` |

**How much wear a jet takes** is data on its model: `wear` in the paint material's glTF `extras`, 0 (none) to 1 (the
default), times `JET_WEAR` (0.4) for every jet. The Sufa's sheet has its own stains, joints and relief
([f16i.md](f16i.md) §8.1), so its `wear` is 0 (`tools/f16/base.py`): it gets the baked shade alone, which also spares the
detail's texture reads.

A jet without the Model detail materials on disk, and the F-35I, gets the baked shade alone. A burnt jet takes its own
paint again, which the burn darkens (`undress()`).

**The baked shade** is one byte per vertex (or triangle corner) in `shared/extra/models/ao/<model>.ao`: how much of the sky and the ground a
point sees past the jet's own parts within 2 m. `tools/bake_ao.py` makes it in Blender (its header has the command); a
jet whose model changes needs a new bake. The game compares the vertex counts and draws a jet that does not fit
without the shade, with a warning in the log. The five player jets have one. Skin drawn from both sides takes the shade
of its more open side: half the F-35I's belly is wound inside out, and its inner side's shade would make it black.

**Cost** on the Iris Xe at 1920 × 1080 with every setting on, each part switched on and off in seven alternating pairs
of 60 frames (GPU time, the median difference in ms; no other render running):

| Scene | light | camera | cockpit | surface | all |
|---|---|---|---|---|---|
| parked, the jet filling the picture | +0.05 | +0.08 | +0.05 | +0.45 | **+0.69** |
| in flight at 15,000 ft, from outside | -0.06 | +0.06 | +0.07 | +0.45 | **+0.60** |
| low over a town | 0.00 | +0.05 | 0.00 | +0.31 | **+0.34** |
| in the Sufa's cockpit | +0.08 | +0.07 | +0.70 | +0.10 | **+0.26** |

`surface` costs most outside, `cockpit` in the F-16s' cockpit (its canopy light). The parts and the whole were measured
in separate runs, and some pairs spread by up to 3 ms either way (the cockpit's `surface`, the parked jet's `surface`
and all), so a whole can come out below one of its parts: count on up to about 0.7 ms.

**With the Sufa's own paint sheet** the look costs less, as that sheet skips the painted metal: seven alternating pairs, the whole
look on and off (30 December 2026; other work ran on the processor at times, so the cockpits' figures spread by up to 6 ms):

| Scene | all |
|---|---|
| the Sufa parked, filling the picture | **+0.25** |
| the Sufa from the side | **+0.36** |
| the Barak from the side | **+0.21** |
| in the Sufa's cockpit | **+0.46** |
| in the Ra'am's cockpit | **+0.07** |
| in the Adir's cockpit | **+0.02** |

The paint sheet itself takes 0.13 ms less than the one before it and 19 to 27 MB more texture memory.

**The shade against photographs** (30 December 2026). The same grey paint on each side of a cast shadow's edge, on the wing
tank, linear light from the picture as shown:

| Picture | Sunlit | In shade | Ratio |
|---|---|---|---|
| 421 over Nevada (`side_real`)[^look-421] | 0.457 | 0.035 | 13 to 1 |
| 407 in a turn (`turn_real`; no edge on the tank: its side against its tail)[^look-407] | 0.29 to 0.49 | 0.022 | 13 to 22 to 1 |
| ours, ambient × 0.85 | 0.398 | 0.049 | 8 to 1 |
| ours, ambient × 0.7 | 0.391 | 0.036 | 11 to 1 |
| ours, ambient × 0.5 | 0.382 | 0.019 | 20 to 1 |

A side turned from the sun is darker than either photograph shows, as in both the sun is on the side the camera sees.
`modern-iaf/tests/_sufa_paint_shot.gd` has both cameras with the sun there (`side_sun`, `turn_sun`).

**What it changes** (measured with the ambient light × 0.85), read from the pictures before and after: sunlit asphalt to its shade 4.5 → 6.8 to 1; the sunlit
wing to the shaded flank 4.7 → 7.2 to 1; the country outside to the F-16's footwell 2.3 → 26 to 1, to its console
3.0 → 3.3 to 1. At 22:00 the picture, inside and out, is the same but for some 60 pixels (the clock's digits).

**Tried and dropped** (30 December 2026).
- Ambient × 0.4 with contrast 1.14: shadows went navy black and the intake a hole. × 0.5 on the Sufa: 20 to 1 and the
  side away from the sun nearly black.
- The painted metal at its full strength on the jets: the Sufa read as blotched concrete over its own paint, the Baz's
  fins as cloudy.
- One side's shade on skin drawn from both: the F-35I's belly came out black (0.0002 as shown, 0.017 without the look).
- The baked shade times the paint sheet's own occlusion: the same shade twice. The darker of the two counts.
- The cockpit's fill × 0.5 to 0.75, labels at 0.6: photographs of real cockpits show bright, crisp labels on dark grey
  panels in daylight; the depth is in the black footwells. The panels now keep their brightness.
- The painted metal's stains at Model detail's own strength (0.35, now 0.12): plain grey jets looked like concrete. On
  the F-35I even the weak ones hid its own panel lines.
- Display glass at 0.12 specular and 0.7 roughness: real glass keeps some of the sky.
- Brightness 1.05 and an auto-exposure of ±50 % instead of ±25 %: the clouds burnt out to a flat white.
- Screen-space occlusion was not measured again: the baked shade does its work on the jets and in the cockpits (§3.2 of
  [graphics-research.md](graphics-research.md) has the earlier measurements).

Test: `modern-iaf/tests/test_real_look.gd`. Pictures and frame times: `modern-iaf/tests/_realism_shot.gd`.

[^look-421]: "Israeli F-16s at Red Flag", Master Sergeant Kevin J. Gruenwald, U.S. Air Force, public domain,
    https://commons.wikimedia.org/wiki/File:Israeli_F-16s_at_Red_Flag.jpg
[^look-407]: "IAF-F-16I-2016-12-13", Major Ofer, Israeli Air Force, CC BY 4.0,
    https://commons.wikimedia.org/wiki/File:IAF-F-16I-2016-12-13.jpg

## 2. Cloud layer (Graphics TEXTURED SKY, docs/front-end.md §12.4)

The cloud layer is a dome of cloud texture plus a flat layer, and a whiteout near its altitude. Three findings:

- **Cut.** The original cuts the dome at the terrain's far horizon (`407c70` → `41dc30` → +0x1098) and fills the gap
  at the dome's depth, so the dome never covers drawn terrain. We draw terrain out to 200 km, beyond the dome's lower
  rings (down to height 0 at 21.9 km), so the port draws the dome at the far plane (reverse-Z depth 0, `at_far`),
  behind every terrain point; drawn at its depth it makes a white band across the horizon. The flat layer seen from
  above stays at its depth.
- **Whiteout**, checked in the disassembly (v1.0 41da5e–41da9f):
  - It shows only while |altitude − 7000| < 1000 (`5fb53c`).
  - alpha = clamp(j + 255 − ftol(0.255·|Δ|), 0, 255) (`5fb540` = 0.255).
  - At 6000 m or below there is none. The white "haze" in the 2000 m explosion shot was the dome band (above) and the
    explosion's own smoke column 40 m away.
  - The full-screen whiteout rect is hidden while its alpha is 0.
- **Cost.** 0.15–0.5 ms GPU below the layer, 1.4 ms above it (the flat layer covers half the screen); §3 (a bench
  must skip its first frames after load).
- **Smoothing.** The texture is ARGB4444: its alpha has 16 levels, and the 4× Lanczos upscale keeps the steps
  between them sharp. The layer reads the texture no finer than mip level 2 (the original's 256 texels, drawn
  bilinear as its D3D renderer did). With the Atmospheric sky (§1.2) the alpha is stretched 1.67×, so the steps
  showed as contours (posterised blotches; purple terraces at night). There the layer reads level 2.5 through four
  bilinear taps half a texel apart (a quadratic B-spline, no creases at the texel edges), adds the texture at
  4.37× its scale (± 0.1 alpha) for the cloud edges, puts the stretched alpha through a smoothstep (an S-curve: the gaps
  between the clouds stay clear after the blur), and dithers the alpha by ± half an 8-bit step.
- **Light with the Atmospheric sky** (by day; ours, deviations.md §2). The original's layer is unlit (white, the
  rings fading toward the fog colour). With the Atmospheric sky the layer is shaded per pixel from the sun node's
  direction, the stretched alpha d standing for the cloud's thickness:
  - the sky's light, blue-grey (0.45, 0.52, 0.7), 0.6× with a low sun, on the base: × (1 − 0.4·d);
  - the sun's, reddened by its air mass like the sky's sun (`atmosphere.gdshader` sun_depth × 0.8: less air above
    the layer): by day 0.85 − 0.3·d plus a forward lobe 1.2·μ⁶·(1 − d) through thin cloud (μ the
    cosine between the view and the sun); with the sun below ≈ 20° (blended between sin h 0.4 and 0.05) on the bases from the side,
    0.1 + 0.9·((1 + μ)/2)² + 2·μ⁶, × (1 − 0.85·d): golden toward the sun, mauve-grey on thick cloud away from it;
  - the lower rings (from ring ≈ 7 out) thin to 0.4× the alpha, so the horizon's sky and a low sun show between the
    clouds.
  At night (the gradient sky) the colour is a neutral (0.045, 0.055, 0.095) in place of the original's (20, 20, 60),
  which the AgX tonemapper turns violet. Original sky: unchanged apart from the mip level 2 floor.
- **Night with Night lights Detailed** (ours, with the towns' lights of §5.1; deviations.md §2). The towns light the
  layer from below (light pollution): the glow map of `city_lights.gd` at the mip level whose texels are 2 km wide
  (level 3 of its 250 m squares), through four bilinear taps half a texel apart (a soft blur about 4 km wide, no edge
  at a coast), g² × its strength × 5 (`GLOW_GAIN`), sodium orange, added to the layer's colour. Seen from above, the layer's alpha range is 0.6–1
  (`NIGHT_GAPS`): even the overcast Cloud256_5 opens into broken cloud, so the lit towns show through the gaps
  instead of a moonlit grey sheet over them (from 8000 m, showcase scene night_high). Without the towns' lights
  (Night lights Original) the layer is as before.
  Tried and dropped (2026-11-01): the map read at a fixed mip level 4 (2 km of the 125 m squares) once the squares
  became 250 m: 4 km texels, the undersides over Beirut strongly orange with a hard edge at the coastline; gains 10
  (the layer) and 4 / 1.5 (Volumetric, with the night clouds dimmed): peach-orange cloud tops over Gush Dan.
- **Under the rain's overcast** the layer fades by the overcast's share (`set_fade`, §10.1): it does not show
  through an overcast, and inside the deck not at all.
  Tried and dropped (2026-10-26): plain bilinear at mip 3 (contours at the texel edges); 0.45·d darkening with the
  sky's full sun (a flat peach veil with no cloud shapes at 19:30).

### 2.1 Volumetric clouds (Graphics → MORE "Clouds" Volumetric, built: shared/terrain/volumetric_clouds.gd)

Preferences → Graphics → MORE → **Clouds = Original / Volumetric** (ours, docs/deviations.md §2). Original (the
default) is the 1998 layer above, unchanged. Volumetric replaces it with raymarched clouds that the jet can fly
through:

- **Dry**: fair-weather cumulus (cumulus humilis / mediocris), base 1200 m, top 2500 m above the ground, coverage
  0.3 (scattered, with fields and gaps). Fair-weather cumulus bases lie up to 2400 m and the clouds are less than
  2000 m deep[^cu]; the heights are our choice within that (inferred: the Levant's summer cumulus sit higher than
  the temperate "below 550 m"). Cumulus fade into the haze by about 90 km.
- **In the rain**: the rain's deck (§10.1) with its base and top, nearly closed (coverage 0.93 light, 1.0 heavy),
  its top a field of rounded lumps. Seen from above it reaches the horizon and hides the ground. The lumps are cells
  of three sizes (the shape noise's Worley octaves: 2.2 km, 1.1 km and 560 m, over its Perlin-Worley billows), their
  tops 0.7–1 of the deck's depth; the troughs between them hold less light from above (down to 45 % at 0.72 of the
  depth, all of it at 0.98), so from straight above at noon the top shows soft lumps with darker troughs, as
  stratocumulus and nimbostratus tops seen from above (inferred from photographs; the light model has no multiple
  scattering between the lumps).
- The TEXTURED SKY check governs only the 1998 layer: with Volumetric the clouds draw whatever it says.

How it is drawn:

- **Where**: a compositor effect (`Effect`, Godot's `CompositorEffect`) on the cockpit and chase cameras runs
  after the opaque scene and the sky (`EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT`, the depth resolved). It marches the
  clouds at half the 3D view's width and height (`clouds_march.glsl`, a compute shader) into a texture. A
  full-screen quad (`clouds_composite.gdshader`) lays that texture over the 3D view as the first transparent thing:
  the smoke, the rain streaks and the effects draw over it, and the 2D cockpit art, the HUD and the MFDs are canvas
  layers drawn after the 3D view, so the clouds never cover them. The quad upsamples by the depth: of the four
  nearest cloud pixels, those whose scene depth matches the pixel's count, so a cloud does not bleed over a hill's
  edge. The EO sensor's camera leaves the quad out (visual layer 20).
- **Things behind a cloud**: everything drawn after the quad reads the cloud image and distance through one shader
  include, `clouds_behind.gdshaderinc` (global shader parameters `clouds_light`, `clouds_dist`, `clouds_full`,
  `clouds_on`): the detailed effects' smoke, fire and sparks (§6, `gpu_fx.gd`), the Original effects' sprites and
  water splashes (`damage_effects.gd`), the missile smoke and motor flames (`missile_fx.gd`), the vapour
  (`vapour_fx.gd`), the afterburner flames (`afterburner.gd`), the night light points, the jets' lights, the stars and
  the moon (`night_lights.gd`) and the city lights (`city_lights.gd`). Each pixel of such a thing farther than the
  clouds' mean distance along its view shows only by the light the clouds let through there: an explosion or a town
  behind a cloud is hidden by it, softly at its thin edges; one in front draws over it. The change runs across ±10 % of
  the clouds' distance (at least ±100 m), and that distance is the mean of the four nearest cloud pixels: inside the
  deck the distance comes from a few jittered steps, and a sharp cut there drew the effects as a dither pattern. A
  billboard takes its distance per pixel (a 1.5 km wide fireball's corners lie much farther than its middle). Another
  viewport of the same world (the EO sensor's, a screenshot helper's) reads none of it (`clouds_full`, the 3D view
  size the clouds were made for). The Original light points are opaque: the quad covers them already.
  How a thing behind shows depends on its blend. An added thing (fire, sparks, flames, light points) adds its light ×
  the light the clouds let through (`clouds_through`). A blended thing (smoke, the debris' smoke trails, vapour,
  missile smoke, water splashes) keeps its own alpha and takes as its colour its own × the light let through + the
  clouds' own light (`clouds_mix`). The picture there is the scene × the light let through + the clouds' light, so
  such a layer replaces only the part behind the clouds, and a stack of layers (a smoke trail is dozens of puffs)
  shows no more than one opaque thing there would. Opaque things (the debris pieces, the jets) are drawn before the
  quad and covered as the terrain is.
  Checked 2026-11-02 with `_clouds_shot.gd` (the `*_fx` shots, explosions placed by the cloud image: behind a thick
  cloud, behind a thin edge, in front of a cloud; the `cumulus_night_above*` shots): the explosions and the towns'
  lights behind the cumulus no longer show through, the ones in front and below still do.
  Tried and dropped (2026-11-01): writing the cloud's depth from the composite quad (`depth_draw_always`, `DEPTH`) or
  from a depth-only next pass: the effects drew over the cloud even with the depth forced to the near plane (inferred:
  the transparent pass does not write depth there, as the effects sample the depth buffer for their soft edges).
  Tried and dropped (2026-11-02): a ±10 % change with the nearest cloud pixel's distance: inside the deck the effects
  showed a dither pattern (the jittered distance per pixel), so the change is now wider there and averaged.
  Fixed (2026-11-02): a destroyed jet's debris behind a cumulus showed faintly through it, as a grey streak. The
  streak was the debris' smoke trail, not the pieces: with only the debris (`CLOUD_FX_FLAGS=0x42`) nothing showed
  behind the thick cloud, with only the trails (0x4078) the streak did. Each puff's alpha was × the light the cloud
  lets through (0.08 there), and a trail's dozens of overlapping puffs added up to most of its darkness (1 −
  0.92^N). With `clouds_mix` the streak is gone behind the thick cloud and a faint smoke shape shows behind the thin
  edge (0.6 let through), under the edge's own light. Before / after: `_clouds_shot.gd` `cumulus_fx`, Effects
  Original and Detailed.
- **Shape** (after Schneider 2015[^schneider]): two tileable 3D noises, computed once on the GPU when the clouds are
  made (`clouds_noise.glsl`): 128³ Perlin-Worley plus three Worley octaves (tile 9 km) and 32³ Worley detail (tile
  800 m). The shape is cut by the coverage (a slow 60 km field for the cumulus) and a height profile (flat bases,
  rounded tops), then its edges are eroded by the detail: wispy at the base, billowy higher up. The deck is eroded at
  its top only, so no hole shows the ground through it.
- **Light**: Beer's law toward the sun (six steps, 60 m doubling; they stop where even the weakest octave below keeps
  less than e^−5 of the light, deep in the deck); a two-lobe Henyey-Greenstein phase (g 0.8 and
  −0.3) with three multiple-scattering octaves (Wrenninge 2013[^wrenninge]: each half the light, 0.4× the
  extinction, half the eccentricity); a powder term that darkens the sunward edges, except looking toward the sun;
  the sky's light from above (with the Atmospheric sky its own colour at the zenith and horizon, else the fog colour
  by the time of day's ambient) and the ground's from below (the Atmospheric sky's bounce). The sun is the scene's
  sun node (its colour and energy), so the clouds follow the time of day: white at noon, gold-rimmed and dark at
  sunset.
- **Night**: the clouds are lit as the 1998 layer at night (§2: (0.045, 0.055, 0.095), linear), whatever light the
  moon gives the ground: the moon's light on their tops is 0.3× that colour (`NIGHT_MOON`), the sky's from above
  0.4×, the ground's from below 0.15×. They stay dim and blue-grey against the dark ground, and the towns' glow
  (below) still lights their bases.
- **Haze**: each pixel's clouds fade by Godot's exponential fog over their distance into the haze: the Atmospheric
  sky's colour along the view (`atmosphere.gdshader`'s scattering, ported), else the fog colour. In the deck the
  fog's 150 m makes them the fog's colour, as the terrain.
- **Steps**: at most 96 a pixel; a step is 6 % of its distance (at least 60 m) in clear air and 1.2 % (at least
  12 m) inside a cloud, from where the cheap density first finds one (half a step back) until eight empty samples.
  A ray ends where less than 5 % of the light gets through (`TR_MIN`), the rest counted as its last sample's light; a
  ray in the deck that runs out of steps ends there, opaque.
- **Far away**: past 30 km (`FAR_DETAIL`) the detail noise is finer than a pixel, so the edges erode by its mean
  (0.5) instead of reading it; past 12 km (`FAR_LIGHT`) the light toward the sun takes four steps (120 m, growing
  2.5×: the same 3 km reach) with the detail on the first only.
- **Temporal reprojection**: each frame's ray start is jittered (interleaved gradient noise, shifted by the golden
  ratio each frame) and blended 25 % into the last frames' result where the same cloud point was in the last frame:
  bilinear over the four history pixels around that point, only those whose scene depth matches this pixel's within
  5 % (a pixel under a jet holds no cloud); refused off screen or where none matches (something moved in front). The
  whole history is dropped (every pixel marches afresh) where it would show other clouds or another light: the
  camera moved more than 500 m since the last march (another jet's view, a mission's start), the sun turned by more
  than 2°, or the layer's coverage, extinction or kind changed (the rain set).
  Fixed (2026-11-02): at sunset (`cumulus_sunset`) a hard-edged white patch of noon cloud sat at the right edge. It
  was the last shot's history (`cumulus_level`: noon, 1300 m higher): the depth test kept it (the sky behind both),
  and the shot's window drew one frame in about 40 (Wayland stops the frame callbacks of a window the desktop does
  not show: 61 frames drawn in 2767), so it never faded. Now the sun's turn drops it, and `_clouds_shot.gd` draws
  the frames it waits for (`RenderingServer.force_draw` when the window did not). Checked with the same shots in
  the same order: the patch is gone with either change alone.
- **Interleaved** (`INTERLEAVE`): each frame only a quarter of the cloud pixels march, one of each 2 × 2 block in
  turn (0,0), (1,1), (1,0), (0,1). The other three take the last frames' result where the same cloud point was,
  found by the last frame's cloud distance at that pixel; where that is refused (off screen, the depth changed) they
  march too. A pixel with nothing to march in front of the scene costs two texture reads.
- **Flat**: the layer is flat, as the terrain is (no Earth curvature): a curved layer let the flat terrain show
  beyond its horizon.
- **Light pollution** (with Night lights Detailed at night, §5.1): the towns' glow map (`city_lights.gd`, the
  terrain's sodium haze), read as the 1998 layer reads it (§2: 2 km texels, a soft 4 km blur) × 0.8 (`GLOW_GAIN`),
  lights the clouds from below, on their bases fully and on their tops at 10 %, sodium orange: the clouds over a big
  town glow dimly. Seen from above, the fair-weather cumulus leave gaps the towns' lights show
  through.
- **Viewports**: each viewport that draws them has its own effect, textures and quad (`attach()`); a quad draws
  only in a 3D view of its effect's size, so another viewport of the same world (a screenshot helper's) shows no
  wrong clouds. `_showcase_shot.gd` attaches its own.
- **Needs** a RenderingDevice (Forward+ or Mobile); the row is greyed out without one (the Compatibility renderer,
  headless runs). The compute shaders compile at import (Godot's `.glsl` importer). A GPU that lacks one of the
  cloud textures' formats for storage gets the original layer back for the run, with one `clouds:` log line.
- **Resize**: when the 3D view changes size the textures are made again. The shown ones are freed only after their
  `Texture2DRD`s take the new ones: a `Texture2DRD` holds views of its texture and frees them at the swap, so freed
  first they were freed twice (`Attempted to free invalid ID` at every resize after the first, on any GPU; seen on the
  Mac as a crash page during the loading, whose window settles to its size then, 2026-11-11).

Cost: §2.2.

Tried and dropped (2026-10-30):

- A spherical shell around the Earth (radius 6371 km): beyond the deck's horizon the flat terrain showed through a
  crescent of rays that missed the curved deck.
- Erosion of the whole deck (0.2–0.5 of the detail): holes through it showed the ground.
- A fixed geometric step (56 steps covering the whole path): a cloud next to the camera got 500 m steps, smeared
  into horizontal streaks.
- A 14 km shape tile at coverage 0.42: one grey sheet over half the sky, no separate cumulus.
- The temporal history kept where the current ray had nothing to march (the scene in front of the layer): a veil
  of the deck stayed over the jet in front of it. Now such a pixel takes the current frame alone.
- The history read bilinear over all four pixels around the point, the depth tested at the nearest only (tried until
  2026-12-02): the pixels under a moving jet (cleared: no cloud) were filtered into the cloud beside it, lightening it,
  and the blend fed on the result frame after frame: bright streaks trailing a low four-ship against a dark cloud
  base (the promotional short's low pass). The depth test now weighs each of the four.
- One effect and quad for every camera of the world: a screenshot helper's own viewport drew the flight view's
  clouds over its picture.

### 2.2 Cost of the clouds

Iris Xe (TigerLake GT2), 1920 × 1080, Linux, the other settings at their defaults with Sky Atmospheric, mission 311
at Ramat David, the flight model stopped; `_clouds_shot.gd CLOUD_BENCH=8`, the GPU's render time of the 3D view
(`viewport_get_measured_render_time_gpu`), one run each, 2026-11-01, load 0.3–2.2 (other sessions' work):
before (the clouds of 2026-10-30) and after the interleaved march, the floor under the deck and the far-away steps
(§2.1). The cockpit poses only: in the chase view the measured render time exceeds the frame time, so those numbers
are not used. The bench times each frame; a window the desktop does not show draws only about one frame in 40 (§2.1
"Temporal reprojection"), so its numbers hold only with the window on screen.

| pose | Clouds Original | Volumetric before | after | Volumetric's cost after |
|---|---|---|---|---|
| dry, 900 m, cockpit, the cumulus above | 12.1 ms | 23.4 ms | 18.4 ms | +6.3 ms |
| dry, 3450 m, cockpit, the cumulus below | 23.8 ms | 27.4 ms | 25.8 ms | +2.0 ms |
| light rain, 400 m (below the base), cockpit | 12.5 ms | 21.3 ms | 21.1 ms | +8.6 ms |
| light rain, inside the deck, cockpit | 19.1 ms | 25.5 ms | 24.7 ms | +5.6 ms |
| light rain, 450 m above the deck, cockpit, toward the sun | 8.9 ms | 27.5 ms | 14.3 ms | +5.4 ms |

- Volumetric now costs 2–9 ms on the Iris Xe at 1080p (was 4–20 ms on the same day's build): still a high-tier
  option there.
- The savings: above the deck the floor under it (§10.1) hides the ground the deck covers, −13 ms; the interleaved
  march (a quarter of the pixels a frame) −5 ms with the cumulus in view. A 2 × 2 block per invocation matters:
  with one pixel per invocation and a quarter of them marching, a GPU lane group waits on its one marching pixel and
  nothing was saved; with a 2 × 2 block per invocation and every pixel marching, the march cost 5–11 ms more than one
  pixel per invocation.
- Below the deck and inside it the interleave saves little (≤ 1 ms), though the history holds there (checked by
  painting the refused pixels red). Where the rest goes: "Where the time goes" below (2026-11-02).
- The floor's 48 texture reads cost 1 ms over its earlier six (8.9 against 7.9 ms above the deck).
- The M4 Pro (the high tier) is not measured (open). Inferred: its GPU has several times the Iris Xe's throughput
  and bandwidth, so about a quarter of the cost, 1–2 ms; the interleave and the floor save the same share there.
- Inside the deck the march stops where the fog leaves 2 % (4 / density: 200 m); before that limit the same pose
  cost +22 ms.

**Where the time goes** (2026-11-02). The same poses and settings (MSAA 4×, the default), the build of 2026-11-01.
Each part measured on its own: the march by RenderingDevice timestamps around its dispatch and copies
(`CLOUD_BENCH` prints it), the light march by a build without it, the quad by hiding it (`CLOUD_PART=noquad`), the
depth resolve by keeping the effect but marching nothing and hiding the quad (`nodispatch`) against no effect at all
(`noeffect`), the march's fixed part by a build whose loop takes no step. One run each, load 0.35–1.0 at the start.

| pose | Volumetric's cost | the march | of it the light toward the sun | the march's fixed part | the quad | the MSAA depth resolve |
|---|---|---|---|---|---|---|
| dry, 900 m, the cumulus above | +7.3 ms | 3.9 ms | 0.9 ms | 0.5 ms | 1.0 ms | 1.4 ms |
| dry, 3450 m, the cumulus below | +6.4 ms | 2.4 ms | 0.6 ms | 0.5 ms | 0.3 ms | 0.1 ms |
| light rain, 400 m, below the base | +5.9 ms | 3.0 ms | 1.7 ms | 0.5 ms | 0.6 ms | 1.8 ms |
| light rain, inside the deck | +8.2 ms | 3.0 ms | 1.4 ms | 0.6 ms | 1.4 ms | 2.0 ms |
| light rain, above the deck, toward the sun | +5.7 ms | 2.6 ms | 1.1 ms | 0.5 ms | 0.7 ms | 0.0 ms |

- No one part holds the cost: the march (its steps, half of them the light toward the sun) 2.4–3.9 ms, the quad
  0.3–1.4 ms, the MSAA depth resolve the march and the quad ask for 0–2 ms. The march's fixed part (the ray's set-up,
  the history, the stores and the two copies) is 0.5 ms.
- Steps per marching pixel (painted as a heat map, 0–96 green to red): 30–45 below the deck (rays at a few degrees
  cross the thin, ragged base slowly), about 19 inside it and above it; with the cumulus, the clear sky over the
  layer takes all 96, but there each step is one or two shape reads (no light march).
- Without MSAA the Original scene costs 3.3–8.4 ms less and the clouds 4.6–6.5 ms (against 5.7–8.2 ms with MSAA).
- Between runs of the same build the same pose varies by up to 2.5 ms (inside the deck 21.8–24.8 ms; inferred: the
  GPU's clock), more than any single fix below: a part's share was taken within one run.
- Fixed (2026-11-02): the light march toward the sun stops where even its weakest octave keeps less than e^−5 of the
  light (deep in the deck its far steps changed nothing), and the octaves' phases are taken once a pixel. The march
  inside the deck 2.5–2.8 ms (was 3.0 ms); the frame within the run-to-run spread. The same pictures at the bench
  poses (`_clouds_shot.gd`, before / after, with MSAA and TAA).

Before and after the fix (four runs before, the origin/main build, and four after, two of them with the quad's
discard below; the range of the runs; the clear sky's 31.1 ms after came with the load rising to 1.5):

| pose | Clouds Original | Volumetric before | after |
|---|---|---|---|
| dry, 900 m, the cumulus above | 12.2–13.1 ms | 18.0–19.5 ms | 19.1–23.3 ms |
| dry, 3450 m, the cumulus below | 19.1–20.8 ms | 23.5–25.8 ms | 24.3–27.0 ms |
| light rain, 400 m, below the base | 11.8–12.0 ms | 17.5–17.7 ms | 17.3–17.7 ms |
| light rain, inside the deck | 16.6–19.1 ms | 21.8–24.8 ms | 21.7–23.9 ms |
| light rain, above the deck, toward the sun | 8.9–9.9 ms | 13.8–14.8 ms | 13.6–17.1 ms |

Volumetric costs 5–8 ms on the Iris Xe at 1080p with MSAA 4×, before and after: a high-tier option there.

Tried and dropped (2026-11-02):

- The march reading the depth buffer itself (with MSAA its first sample, a `sampler2DMS` version of the shader) and
  writing the scene's distance at full size for the quad, so that Godot need not resolve the MSAA depth: the march
  took 4.7–5.7 ms (was 3.0 ms) and the frame was not faster (inside the deck +2.9 ms). Inferred: on the Iris Xe
  reading a multisampled depth buffer costs what the resolve does, and the full-size store in the march's shader
  slowed it.
- The quad discarding clear pixels (no blend there): no change beyond the run-to-run spread.
- Without the detail noise the march was 0.25 ms faster at most: its erosion is the cumulus' look, so it stays.

## 3. Measurements

The bench `tests/godot/_visual_bench.gd` renders all poses × options in one real-render window and saves
screenshots. Setup:

- GPU: Intel Iris Xe (TigerLake GT2), 1920×1080.
- Scene: mission 311 at Ramat David.
- Value: GPU time per frame (`viewport_get_measured_render_time_gpu`), because the Wayland compositor caps the frame
  rate at 60.

| pose | base (MSAA 4×, clouds) | no cloud layer | + FXAA | TAA | close up | atmospheric | TAA + close up + atmospheric |
|---|---|---|---|---|---|---|---|
| runway (cockpit) | 13.8 ms | 13.3 | 15.0 | 16.6 | 15.4 | 14.7 | 17.8 |
| runway (external, jet) | 14.4–15.2 | 15.0 | 15.3 | 17.7 | 16.2 | 15.0 | 19.0 |
| 150 m AGL | 18.2–18.4 | 17.9 | 19.0 | 18.8 | 19.6 | 18.3 | 20.4 |
| 2000 m cruise | 22.0 | 21.7 | 22.6 | 20.6 | 22.7 | 22.3 | 21.0 |
| 2000 m towards the sun | 17.3 | 16.7 | 17.7 | — | 17.6 | 17.5 | — |
| 6900 m (whiteout) | 22.5 | 22.0 | 22.9 | — | 22.8 | 22.6 | — |
| 9000 m (flat layer) | 25.5 | 24.1 | 25.8 | 23.2 | 26.0 | 25.7 | 23.5 |

Costs:

- + FXAA ≈ +0.5–1.2 ms.
- TAA ≈ +0.4–2.7 ms near the ground, and 1.5–2.4 ms cheaper than MSAA 4× at altitude (MSAA 4× itself is ≈ 6 ms here).
- MSAA 8× (+5 ms) and MSAA + TAA (+7 ms) were measured and left out.
- The close up and atmospheric columns above are the first versions (the fine brightness noise of §1.1, plain
  single scattering in §1.2).

The next table measures the tuned close up and atmospheric sky over three bench runs. The machine was shared with
builds, so single values vary by ±1–2 ms. The costs are therefore the differences within a run, each pair rendered
back to back:

| pose | close up − base | atmospheric − no cloud layer (sky alone) |
|---|---|---|
| runway (cockpit) | +0.7 / +1.0 / +1.3 ms | −0.0 ms |
| runway (external, jet) | +1.1 / +1.4 / +1.5 | +0.1 / +0.2 |
| 150 m AGL | +0.5 / +1.4 / +1.6 | −0.4 / +0.1 |
| 2000 m cruise | +0.2 / +0.2 / +0.5 | +0.4 / +1.5 (under load) |
| 2000 m towards the sun | +0.0 / +0.2 / +0.4 | +0.2 / +0.3 |
| 9000 m (above the layer) | +0.6 / +0.6 | +0.3 / +0.4 |

- Terrain close up ≈ +0.5–1.5 ms near the ground (16× anisotropic filtering included; one sample over 1.5 ms), and
  ≤ 0.6 ms at altitude.
- Atmospheric sky ≈ +0.1–0.4 ms. The sky shader runs per background pixel, and Godot re-filters its radiance only
  when the altitude step changes. With multiple scattering, the sky's ambient and the
  auto-exposure, benched 2026-10-30 with `_flight_bench.gd BENCH_BEST=1` against a run with Sky = Original (its
  luminance pass off), Iris Xe, 2560 × 1440, two runs each
  under the shared GPU lock from a quiet machine: GPU +0.35 ms at 150 m (3 %), +0.77 ms at 1500 m (5 %), about
  +1.2 ms at 6000 m (7 %). An earlier set on a busy CPU had shown 12 % at 1500 m.
- The bench writes screenshots of each pose. `BENCH_SEED=3` selects the broken-cloud texture Cloud256_0 in place of
  the overcast Cloud256_5.

### 3.1 Flying, best settings (`tests/godot/_flight_bench.gd BENCH_BEST=1`)

This bench flies with every Graphics option up, MSAA 4× + FXAA, close up, atmospheric sky and the mapi2015 /
sentinel2 imagery, at 1920×1080:

- **M4 Pro (Metal):** CPU-bound. The cockpit HUD's sprite font cost ≈ 6 ms and ≈ 880 draw calls (one draw call per
  segment / pixel). One `draw_multiline` per sprite took the bench from 106 to 260–300 fps.
- **Iris Xe:** GPU-bound, 35–50 fps (GPU 19–27 ms; with the terrain hidden, 8 ms; half resolution about halves it).
  Costs on static legs:
  - shadows ≈ 4 ms; the 8192 atlas was ≈ 1.8 ms of it, so the atlas is 4096 now;
  - MSAA 4× ≈ 4 ms over TAA;
  - close up / FXAA / cloud layer ≈ 0.3–0.5 ms each;
  - the 2 m imagery: nothing measurable;
  - the original sky cost 1–4 ms more than the atmospheric one, because it rewrote its horizon colours every frame
    (each write re-renders the sky radiance). It writes them only on change, and the sky radiance is
    incremental.

  The last two changes are not yet re-measured in a clean A/B on the Iris.

**Shadow reach** (ours, Graphics → MORE → "Shadow reach"; Original by default; Modern IAF's Graphics row "Long
shadows", on by default; 2026-11-09, the look study's proposal 5). Original keeps the scene's sun shadows: 400 m from
the camera, splits at 10 / 25 / 55 % (40 m, 100 m, 220 m). Far (`terrain_view.gd` `_shadow_reach`) reaches 2.5 km,
splits at 40 m, 200 m and 750 m, and lets the scenery's near building model cast shadows (scenery.md §3), so a town's
blocks shade their streets seen from a flying jet. The first split is the scene's 40 m; the views fit it (next
paragraph). The building shaders pick the near or far
model by the main camera's distance (`MAIN_CAM_INV_VIEW_MATRIX`), so the shadow pass draws the same buildings as the
view. Cost on the Iris Xe at 2560 × 1440 over Tel Aviv at 500 m, measured with vsync forced on (the GPU time agrees:
+0.54 ms): +0.5 ms a frame (1.5 %), +40 draw calls, +125 k primitives, no video memory (the 4096² atlas is the
same); pictures and the runs in [modern-iaf/docs/scenery.md](../modern-iaf/docs/scenery.md) §7.

**The first split** (ours, 2026-11-25; `terrain_view.gd` `_shadow_fit`, both reaches, both games). Godot fits each
shadow cascade to a sphere round its slice of the view, so the first cascade's texel is about 1.5 × its split ÷ 2048
(the 4096 atlas holds four 2048 px cascades): 3 cm at 40 m. Past the first split a jet's shadow fell in the second
cascade, 15 cm a texel with Far's 200 m (8 cm with Original's 100 m), and showed blocky: a jet seen from 60 m, a
wingman beside the player's jet, the shadow of a low pass. Each frame the first split is now set:

- in an external view: 10 m past the followed object's shadow on the ground (the object projected along the sun's
  light to the ground), or past the object itself when its shadow lies beyond the cap below; the scene's split when
  the object too lies beyond it (a far view gains nothing from a larger first cascade); rounded up to a power of
  1.1, so that the cascade's size steps rather than moving every frame (a cascade that changes size makes the shadow
  edges crawl); at least 20 m, at most 0.8 of the second split;
- in the 3D cockpit drawn in the flight's world (the 1998 game's Extras "Cockpit": 3D): 4 m × the Present scale,
  so the canopy sills', the HUD's and the stick's shadows fall sharp on the panel (cockpit.md "3D cockpit"); Modern
  IAF, and the 1998 game's 3D cockpit while the 3D view is upscaled, draw the cockpit in its own world with its own
  sun (cockpit_origin.gd) and keep the scene's 40 m outside;
- else the scene's split (40 m).

Measured on the Iris Xe at 1920 × 1080, Modern IAF, Ramon's runway with the Sufa and its wingman, Long shadows on
(`modern-iaf/tests/_jet_shadow_shot.gd`; `SHADOW_AB=1` times the fitted split against the scene's in turns, the frame
held still): chase 15 m, split 34 m, GPU 22.64 ms with the scene's split and 22.69 ms fitted; chase 30 m, 45 m,
23.89 / 24.13 ms; side 60 m, 73 m, 25.45 / 25.43 ms; above 120 m, 107 m, 27.14 / 27.16 ms; a low pass 40 m over the
ground, 129 m, 21.86 / 21.84 ms. The differences are inside the run-to-run spread (load average 7–10 from parallel
builds); no memory is added. The jet's shadow from 60 m and at the low pass is about twice as fine; within 40 m the
split hardly moves, so the shadow there keeps its 3 cm texels.

Tried and dropped (2026-11-25):

- The 8192 atlas (4096 px cascades): the shadow at a 30 m chase clearly sharper, but +1.6 to +1.8 ms on the Iris Xe
  (chase 30 m 22.1 → 23.9 ms, side 60 m 24.7 → 26.3 ms, in turns in one run), over the 1 ms budget.
- A wider PCF blur (`shadow_blur` 1.0 to 2.0, the scene's is 0.5): no cost, the steps smoothed, but at 1.5 and over
  the soft filter's noise shows and the shadow loses its edge; kept at 0.5.
- The first split at the followed jet + 25 m: at a 30 m chase the split went to 59 m and the shadow came out no finer
  than the scene's 40 m.

### 3.2 The 3D cockpit (Extras "Cockpit": 3D; cockpit.md "3D cockpit")

Modern IAF draws the cockpit in a second viewport about the origin (modern-iaf/docs/cockpit.md §6.2: steady far from
the flight's start): about +4 to +5 ms GPU a frame on the Iris Xe over the numbers below. The original game does so
only with Upscaling on (modern-iaf/docs/cockpit.md §6.3).

- Tried and dropped (2026-11-17): the sharp layer's exposure grey drawn only by the composite's transparent quad, 4
  pixels square. A transparent pixel has the depth and the motion vectors of the world behind it, so on the user's
  Mac (Upscaling Quality, MetalFX temporal) the upscaler mixed the sky's history into the grey while the head turned
  and at a lesson's start: the grey as the window showed it ran from 0.38 to 0.78, the layer read a wrong exposure
  and the cockpit flashed white (a change of the cockpit's mean brightness of up to 0.16 a frame, 7 to 13 such
  frames in a 15 s pan; `modern-iaf/tests/_cockpit_flash_shot.gd`). MetalFX spatial, FSR 1 and FSR 2 showed at most 0.015 (inferred for
  FSR 2: Godot hands it a mask of the transparent pixels). The layer was off for a day. Since 2026-11-18 the
  grey is solid geometry that holds still (modern-iaf/docs/cockpit.md §6.3).

`tests/godot/_flight_bench.gd` at 1920×1080 on the Iris Xe (2026-11-01, Settings at their defaults, mission 311's
F-16, the GPU bench lock held), `BENCH_SET=cockpit_3d=3d` against the 2D panel, and the 2D panel with Models Detailed
(the detailed F-16 the 3D cockpit hangs in):

| leg | 2D panel | 3D cockpit | 2D, Models Detailed |
|---|---|---|---|
| 150 m, 250 m/s | GPU 10.3 ms, 185 calls, 923 MB | GPU 11.1 ms, 562 calls, 1,065 MB | GPU 11.7 ms, 430 calls, 1,087 MB |
| 1,500 m | GPU 14.1 ms, 170 calls, 890 MB | GPU 14.0 ms, 563 calls, 1,032 MB | GPU 15.1 ms, 414 calls, 1,054 MB |
| 6,000 m, 300 m/s | GPU 17.1 ms, 168 calls, 844 MB | GPU 16.6 ms, 569 calls, 985 MB | GPU 18.0 ms, 412 calls, 1,008 MB |

- **GPU time:** +0.8 ms low over the ground, none higher up. The true-size view (cockpit.md "3D cockpit") shows less
  of the world than the 2D panel's 50° projection at the default zoom, which pays for the cockpit higher up.
- **Video memory:** +140 MB over the 2D panel, nearly all of it the detailed F-16's own (Models Detailed alone: +165
  MB); the cockpit's textures are compressed at load (BC1 / BC3, `gltf.gd` `COCKPIT3D_DIR`), the two MFD SubViewports
  are 512 px (2 MB).
- **Draw calls:** about 380 more (the cockpit's 152 surfaces, drawn again into the sun's shadow). First built with
  FlightGear's 195 materials and 40 separate push buttons: 254 surfaces, 692 calls and 13.0 ms at 150 m; merging the
  duplicate materials and joining the buttons into the body (tried and kept, 2026-11-01) took 1.9 ms off. Further:
  a texture atlas (open).
- **Triangles:** 54 k drawn (54.7 k in the file with the second HUD; 59.4 k before the wide-angle HUD's top was left
  out, 2026-11-01), as budgeted (the detailed F-16D's 51 k).
- **Lamps and displays** (added after the table, 2026-11-01): the 15 lamps, the AoA tape and the 3 displays are
  nodes of their own (about 20 more surfaces). The displays' SubViewports (RWR scope and EHSI 256 px, DED 384 × 128
  px: 0.7 MB) take 0.02, 0.03 and 0.03 ms of GPU time a frame on the Iris Xe (`RenderingServer`'s measured viewport
  time, `_cockpit3d_shot.gd` C3D_ONLY=panel; an MFD's 512 px one 0.05 ms). The pilot fault list display's (256 × 128
  px, 0.13 MB; 2026-11-02): 0.015 ms.
- **Baked occlusion and relief** (2026-11-02; cockpit.md "Baked occlusion and relief"): every opaque part drawn a
  second time (`cockpit3d_light.gdshader`, `blend_mul`). `_flight_bench.gd`, mission 311, `BENCH_SET=cockpit_3d=3d`,
  Iris Xe, 1920×1080, the GPU bench lock held, before and after alternated (two runs each; other sessions' work made
  the runs vary by 1.5 ms):

  | leg | before (GPU, calls, triangles) | after |
  |---|---|---|
  | 150 m, 250 m/s | 11.4 / 13.0 ms, 659 calls, 449 k | 11.6 / 13.3 ms, 746 calls, 530 k |
  | 1,500 m | 17.8 / 15.9 ms, 647 calls, 442 k | 17.3 / 16.4 ms, 733 calls, 524 k |

  About +0.3 ms low over the ground (the two pairs: +0.2 and +0.4 ms), none to measure higher up; 87 more draw calls
  and 80 k more triangles (the second pass; the pass casts no shadow). Video memory: the 2048 px occlusion map, 8 bit
  with mipmaps, 5.6 MB; the three console sheets at full size, BC3 with mipmaps, +6.3 MB: about +12 MB (the bench's
  totals vary by ±30 MB run to run). The rounded HUD frames add 1.3 k triangles.
- **The sun's sharp shadows, the lifted paint and the remodelled HUD posts and coaming** (2026-11-02; cockpit.md
  "The sun's shadows", "Remodelled from photos"): the sun's first shadow split pulled in to 4 m while the 3D cockpit
  is drawn; no light and no shadow pass added. `_flight_bench.gd`, mission 311 at 10:30, `BENCH_SET=cockpit_3d=3d`,
  Iris Xe, 1920×1080, the GPU bench lock held, before (the previous commit's script and model) twice and after twice:

  | leg | before (GPU, calls, triangles) | after |
  |---|---|---|
  | 150 m, 250 m/s | 13.1 / 13.4 ms, 746 calls, 529 k | 13.3 / 13.0 ms, 788 calls, 560 k |
  | 1,500 m | 16.0 / 16.2 ms, 733 calls, 524 k | 16.0 / 16.5 ms, 775 calls, 553 k |

  No GPU cost to measure (the pairs differ by −0.4 to +0.3 ms, the runs' own spread): well inside the 1 ms budget.
  42 more draw calls and about 30 k more triangles drawn: the cockpit now spans the first two shadow splits and is
  drawn into both; the Barak's posts and the bevelled coaming add 1.1 k triangles to the file (57.3 k). Video memory: the
  same (the lifted sheets compress as before). The after runs had the first coaming (a tube, since replaced by a
  bevel of the same size: fewer triangles).
- **Whole knobs and throttle, the sills, the backlit labels** (2026-11-02; cockpit.md "Knobs and throttle", "The
  canopy sills", "Light"): the consoles' flat faces merged instead of decimating every part, the knobs and the
  throttle kept whole, the sills' seal, lip and screw heads: 66.9 k triangles in the file (+9.6 k), 124 materials
  (+4). `_flight_bench.gd`, mission 311 at 10:30, `BENCH_SET=cockpit_3d=3d`, Iris Xe, 1920×1080, the GPU bench lock
  held, after, before (the previous commit's model), after:

  | leg | before (GPU, calls, triangles) | after |
  |---|---|---|
  | 150 m, 250 m/s | 12.9 ms, 787 calls, 555 k | 13.2 / 12.8 ms, 802 calls, 588 k |
  | 1,500 m | 15.9 ms, 775 calls, 549 k | 16.1 / 15.9 ms, 790 calls, 580 k |

  No GPU cost to measure (+0.1 ms on average, inside the runs' spread); 15 more draw calls and about 32 k more
  triangles drawn (the cockpit is drawn into two shadow splits and its light pass). Video memory +32 MB in the bench's
  totals (they vary by ±30 MB run to run; the glb is 0.2 MB larger). The backlit labels' pass is drawn only at the
  cockpit's night; a run at 22:00 (`BENCH_HOUR=22`) showed no cost against the previous commit (10.7 against 11.1 ms
  at 150 m), but the bench sets the clock after the mission's start, where the cockpit's night is decided, so that
  pass's own cost was open then (measured below).
- **The backlit labels' pass at night** (2026-11-02; cockpit.md "Light"): `_flight_bench.gd` now sets the cockpit's
  night by `BENCH_HOUR` (before, the clock moved after the mission's start had decided it, so a 22:00 run drew the
  cockpit as by day), and `BENCH_OFF=backlight` takes the pass off. Mission 311 at 22:00, `BENCH_SET=cockpit_3d=3d`,
  Iris Xe, 1920×1080, the GPU bench lock held, the pass on and off alternated, two runs each; set 1 before the night
  fixes of the same day, set 2 after them (another session's work loaded the machine, load average 11: the runs vary
  by 1 to 2 ms):

  | leg | set 1 on | set 1 off | set 2 on | set 2 off |
  |---|---|---|---|---|
  | 150 m, 250 m/s | 10.7 / 11.6 ms | 11.7 / 11.5 ms | 12.9 / 12.6 ms | 12.7 / 13.5 ms |
  | 1,500 m | 13.0 / 14.9 ms | 13.8 / 13.8 ms | 16.2 / 16.7 ms | 15.6 / 15.4 ms |

  No GPU cost to measure: on minus off is −0.5 and −0.4 ms at 150 m, +0.1 and +0.9 ms at 1,500 m, inside the runs'
  spread. The pass adds 67 draw calls (594 against 527 at 150 m) and about 40 k triangles (467 k against 428 k).

## 4. Time of day (built: shared/terrain/time_of_day.gd)

This section describes the original's day / night rendering and our port of it. By these rules only mission 214
starts at night; missions 112, 237 and 515 start at 05:xx, which is dawn.

Modern IAF has none of the original's data: it takes the sun's real place over Israel and its own colours by the
sun's height instead (`Settings.real_sun()`, [modern-iaf/docs/terrain.md](../modern-iaf/docs/terrain.md) §17).

**Port.** The time of day = the mission start 0x460 + the mission clock (11:00 without a mission).

- Once a sim second the port sets:
  - the sun node's direction and colour;
  - the ambient factor (Godot ambient energy = factor / 0.6; with the Atmospheric sky the sky's own light, §1.2);
  - the gradient sky's top colour;
  - SHADOWS, only 08:00–17:00;
  - the cloud layer's tint: (20, 20, 60) at night, white by day (its day value is not traced);
  - no sun disc at night; at night the atmospheric sky (Graphics → MORE) falls back to the gradient one.
- Every frame it sets the fog / horizon colour by the view's heading (B → C → D).
- The sun node lights the terrain; the original pre-lights it with the light colour (UNCERTAIN match).
- The cockpit darkening is shared/cockpit/cockpit.gd `night` (docs/cockpit.md).

**Original.**

- **Clock.** `FUN_004dbe00` runs every frame: the clock (`FUN_004cf8c0`, s) × 1000 = ms since midnight → renderer
  vtable +0x64 `FUN_00405020` → `FUN_00407c70` (TerrainType=Stream, the shipped tgen.ini) or `FUN_00407ba0`. The
  briefing preview uses a fixed 11:00 (`FUN_00405070`).
- **Colour table** `defcolorset.tcs` (install root, `FUN_00422f30`):
  - Rows are `HH MM sky light horizB horizC horizD k` (RGB each). `FUN_00422b90` interpolates linearly by minute and
    clamps.
  - 05:00 and 20:00 are the same night row (sky 0,15,38; light 43,43,43; B 0,12,30; C 0,0,0; D 0,6,17; k 40). The
    other rows are at 05:42, 06:00, 06:20, 07:01, 12:00, 16:00, 19:30.
  - `FUN_004229c0(minute, heading)` returns the sky colour, light and k, and the fog colour blended B (toward the
    sun) → C → D (away) by 2·|view azimuth (180 − heading) − sun azimuth|/180.
- **Sun** (`FUN_00407920`): f = (t − 05:00) / 15 h.
  - **Night when f < 0 or f > 1**: night flag (0x775a34) set, shadows off, light straight down, light colour
    (20, 20, 60)/255, ambient 0.2, the cloud layer 0xFF14143C, no sun disc / flare.
  - Day: a = 180·f + 90°, direction (−sin a, −cos a, cos a) (the sun peaks at 45° at noon), light = tcs·(1 − k/255) +
    k, ambient factor 0.2 + 0.4·(−cos a) (0.6 at noon), shadows only for 0.2 ≤ f ≤ 0.8 (08:00–17:00,
    docs/deviations.md).
  - The result is a D3D (Direct3D) directional light with that colour, ambient = factor × light (`FUN_00403ca0` →
    `FUN_0040b500`).
- **Fog** colour is set per frame (render state FOGCOLOR, `FUN_0040bd90`). Its density (6.0) stays the same at night.
- **Terrain** is pre-lit with the light colour (at night × (20, 20, 60)). The **sky** is a gradient quad: zenith the
  tcs sky colour, horizon the fog colour (`FUN_00419a20` / `FUN_004195f0`). Medium certainty.
- **Objects**: the model loader `FUN_0041ee60` flags a model by the first three letters of its file name: `UL_`
  sets object flag 0x1, `LT_` sets 0x4. The draw call `FUN_0041ac40` sets the render states per model:
  - `UL_` models (flat decals: the runway underlays `ul_rw*`, `ul_dipuns`, `ul_cloud3d`, `ul_crater`) draw as
    pre-lit vertices with depth write off. `FUN_0041d0c0` ("updateUnlitedObjectsColors") sets their vertex colour
    (flag mask 0x11) to 0xFF1E1E41 at night and 0xFFDCDCDC by day. The port hides these flat models
    (docs/deviations.md §1); the colour applies only to them.
  - Every other model is lit by the light and the ambient.
- **Light points** (`LT_` models, flag 0x4): `FUN_0041ac40` draws them as a point list (D3D FILLMODE POINT,
  DrawPrimitive POINTLIST of pre-lit vertices). Each vertex is one pixel in its material's colour, with depth test
  on, depth write off and fog. They draw at every hour. The sets:

  | model | what | placed by |
  |---|---|---|
  | `lt_dvd_h`, `lt_rmn_h`, `lt_tnf_h` | runway, taxiway and threshold lights of Ramat David, Ramon, Tel Nof (on their `ul_rw*` spot) | `lt_dvd_h` in 214 (base mission `bmisrdvdn`) |
  | `lt_dsk_h`, `lt_dsk01`–`04` | Damascus's streets and districts | 214 |
  | `lt_chmny` | the power plant's two chimneys | 214 |
  | `lt_ossa` | a missile boat's navigation lights | 125 |

  In 214 ("Damascus Blackout") each Damascus set and chimney has a script Wait, then Vanish (Visible off): the city
  goes dark. These lights are the original's only night lights; its night sky is the gradient.
  Port: `terrain_view.gd _spawn_mission_objects` turns every `LT_` model into points (`night_lights.gd to_points`):
  one point per vertex in its surface's colour, unshaded, depth write off, fogged, `round(rows / 480)` pixels wide
  (one pixel of the 640 × 480 screen). The TSD target window (`model_view.gd setup_target`, docs/front-end.md §10) draws them the same way.
- **Update rate**: on the Stream path the light, night flag and sky change only when the time moved > 60 s.
- **Gameplay**: none (no sensor reads the night flag). The tower greets by hour (`FUN_00551c20`: < 12 morning, 12–16
  afternoon, 17–21 evening, ≥ 22 morning, a quirk). The time option labels Noon / Dawn / Sunset / Night = 12:00 /
  06:00 / 19:00 / 22:00.

## 5. Night lights, Detailed (built: shared/terrain/night_lights.gd)

Preferences → Graphics → MORE → **Night lights = Detailed** (ours, docs/deviations.md §2). It aims at a modern night look at
a small cost. The parts:

1. **Glowing light points.** The `LT_` sets draw with a glow shader: a bright core and a soft halo. The glow is 4 m
   wide in the world, kept between 4.5 and 28 pixels at 1080 rows. The rows are the 3D render's (window rows ×
   the Upscaling scale), so Quality and Balanced draw the glows at the same size on screen. A lamp outshines the
   haze: the glow fades with half the scene's fog, and a point smaller than its minimum keeps at least 60 % of its
   light. It stands 1.5 m above its spot, so the ground between the spots leaves it whole. By day the glow is at 35 %.
2. **Home airbases lit at night.** At a night start, a runway model on its home spot (`ul_rwramon`, `ul_rwtelnof`,
   `ul_rwdavid`, `night_lights.gd BASE_LIGHTS`) gets its base's light set (`lt_rmn_h`, `lt_tnf_h`, `lt_dvd_h`). The
   set takes the runway model's spot, heading and scale, as in base mission `bmisrdvdn`. The sets are the
   original's art and match the runway edges in the imagery.
3. **Navigation lights and strobe on every jet** (`aircraft_model.gd`): red on the left wingtip, green on the right,
   white at the tail, and a white strobe on top of the fin. It flashes for 0.08 s every 1.2 s, each jet at its own
   phase. The spots are the outermost vertices of the model's meshes, its root mesh included (the F-15's fuselage and
   wings), 0.5 % of the span outside the skin; or its EndWing helpers when they sit at the wingtips within the mesh
   (the F-16's sit a third of the way out, the F-15's 0.1 m past its tips: the mesh's tips then). The tail light is
   the body's rearmost point on the centre line (not the hook or the gear); with twin fins (F-15) it sits on the
   strobe's fin, at its trailing edge; a model with a `tail_light` marker has it there (the tankers, whose boom
   reaches past the tail). A helicopter (CH-53, Mi-8, Mi-24, UH-60) leaves its rotors out (their blade
   tips turn): its red and green lights are a mirrored pair on the cabin's widest point in its front 60 %, above the
   gear's lowest quarter (the CH-53's sponsons, the Mi-24's stub wings). Cached per file drawn (the Detailed model and
   the Sufa have their own). Each light is a point as bright as its lamp at that distance (2026-11-25, the user on the
   Scramble dusk pictures: "isn't the wing light too bright from a bit of distance?"; until then a 2 m glow, kept at
   3–20 px and at least 60 % of its light however far). The minimums the FAA sets are 40 cd ahead for the red and
   green, 5 cd beside, 20 cd aft for the white[^cfr1391] and 400 cd for the anti-collision light[^cfr1401]; the game
   draws the navigation lights at 20 cd (between ahead and beside, inferred) and the strobe at 400 cd. A lamp's
   illuminance at the eye, I / d², read as a star's magnitude (1 lux is magnitude −14.2[^mag]), sets the point: as
   bright as Sirius (−1.46) and brighter it is drawn at full light, dimmer at the square root of its share (inferred:
   the night sky's stars are drawn compressed too); its size is 2.2 px at Sirius's and grows with the fifth root of
   the brightness, at most 14 px. So the navigation lights read as a bright point at 300 m (Venus-bright: magnitude
   −5), brighter than Sirius at 1 km (−2.5) and as bright as Vega at 3 km (0); the strobe is 20 times as bright. By day the jets' lights
   glow at 12 %, dimmer than the ground lights' 35 %. The F-16 panel's other lights (the formation strips, the
   fuselage, the landing light) keep the glow sized in metres. The cockpit-view model (`<plane>_bc`) carries its own set
   at its own wingtips, tail and fin top, so you see your wingtip lights when you look aside from the cockpit. The
   lights go out when the jet is hit, falls or is destroyed (damage state 3 and above), and when the player crashes.
4. **Night sky.** 2600 stars (a fixed random sky, brighter ones rarer, 2.4 px base size) and a moon disc drawn at the far plane. The
   cloud layer draws over them.
5. **Moonlight.** At night the sun light comes from the moon (azimuth 140°, elevation 38°), colour (0.24, 0.27,
   0.34), a faint silver, ambient factor 0.3. The original's night light is (20, 20, 60) / 255 straight down, ambient 0.2.
6. **Every airbase lit** (`airbase_lights.gd`). At night all ten bases of §7 get lights from that section's data
   (the runways, iaf.ibx's taxi paths, the paved-surface mask), drawn as glow points with the light sets' material:
   - runway edge lights every 60 m, white, yellow over the last 600 m of the rollout, red before a displaced
     threshold;
   - the threshold bar green toward the approach, the runway's end bar red toward a jet rolling out to it;
   - at each end an approach light system (5-light barrettes every 30 m over 900 m, a 30 m crossbar at 300 m) and a
     PAPI: 4 units on the left, 300 m past the threshold, white above 3.5° / 3.17° / 2.83° / 2.5°, red below;
   - blue taxiway edge lights every 30 m, 12 m each side of the taxi paths;
   - apron floodlights: masts on the wide paved areas off the runways, at most 24 per base, 90 m apart. Each has a
     sodium lamp head 25 m up and a pool of light on the ground under it: a SpotLight3D (70°, 100 m, energy 16, no shadows),
     faded out between 2 and 3 km. Apron cells: the mask's paved coverage averaged over ≈ 40 m cells; a cell whose
     3 × 3 neighbours are all at least 59 % paved (75 % on average) and that lies 80 m or more off a runway (and
     200 m past its ends). A runway or taxiway is too narrow to fill such a square. The bases only in the coarse art
     (Inshas, Ryak, Aman: the AI's stand-in runway) get no floodlights, as their mask is the art's grey blocks.
   The lights shine one way where real ones do: the vertex colour's alpha holds the way the fixture faces (1 = every
   way), and a PAPI unit picks its colour from the viewer's angle above it. Where the mission has the base's
   original light set (item 2), the base keeps it for the runway and taxiway edges and gets the approach lights,
   PAPIs and floodlights. A base is built when the camera comes within 30 km (its mask read on a worker thread);
   each light stands on the ground's height there.
   Tried and dropped (2026-10-26): apron cells as any 40 m cell 85 % paved put masts along the runways and turn pads
   of the coarse-art bases (their masks are grey blocks); the 3 × 3 rule, the 200 m past the runway ends and no masts
   at those bases replaced it. The mask's own concrete channel was not used: it is empty at seven of the ten bases.
   Pools of 62° / 75 m at energy 6 showed as small discs from a low pass; 70° / 100 m at energy 8 with attenuation 1
   was dimmer still; energy 16 with distance attenuation 0.5 lights the apron and the jets on it.
   Not yet done: the stars and moon draw under the cloud layer, which at night covers most of the sky in a lit veil
   (cloud_layer.gd), so with the textured sky on few stars show.

Cost: +3 to +6 draw calls, about 2 per jet in view plus the sky, and ≈ 5 000 points (`tests/godot/_flight_bench.gd`
with `BENCH_SET=night_lights=detailed`: mission 311 at 22:00 +3, mission 214 +6). The frame time change is below the
run-to-run noise on the M4 Pro. The airbase lights add one draw call per base built (≈ 600–2 500 points) and at most
24 shadowless spot lights per base, faded out beyond 3 km (not measured). Screenshots: `tests/godot/_night_shot.gd` (cockpit and
external, Original and Detailed, with the frame rate); `_showcase_shot.gd` scenes `night_apron_pass` and `night_apron`
(with `-- --hour 22`).

Metal notes (Godot 4.7.2): in a spatial shader's `vertex()`, `VIEWPORT_SIZE` reads 0 and the projection is
Y-flipped. The shaders get the viewport rows as a uniform and take the focal length as
`abs(PROJECTION_MATRIX[1][1])`. `POINT_SIZE` and `POINT_COORD` work.

### 5.1 City lights (built: shared/terrain/city_lights.gd)

With Night lights = Detailed, at night, the towns have lights (ours, docs/deviations.md §2). The original lights no
town but Damascus, by its `LT_` sets (§4). The lights need setup's scenery (scenery.md §1): they are placed from its
building footprints, whatever the Scenery switch. Without the scenery there are none. No new data: the buildings come
from OpenStreetMap and the Microsoft footprints, credited with the scenery (docs/credits.md).

**Where the buildings come from:**

- the scenery cells (`assets/converted/scenery/L1`): the Survey layer's and the rest of the theatre's (scenery.md
  §1.7: Lebanon, Syria, Jordan, Egypt and Cyprus, and the Israel region beyond the photo), and
- setup's light cells (`assets/converted/scenery/lights/L1`, made by the scenery step after the cells; by hand
  `iaf-scenery lights assets`). The scenery stops where the Survey photo stops: the kept target insets (imagery.md
  §3: a target site keeps its 1998 art), Tel Aviv's coast among them. The light cells hold, per level-1 node, the
  buildings the scenery cell of that node lacks, by the scenery's rules otherwise (on land, off the airbases; the
  units' clearances; World scale Real's sites), with no photo test and no roof colour: over the Survey layer
  `iaf_tools::scenery::build_lights`, elsewhere `build_theatre` (the kept insets abroad, Damascus's among them, and
  the nodes the Sentinel-2 layer lacks). The town in an inset is lit at night; its ground stays the 1998 art.

  Beyond the Survey layer the light cells also hold stand-ins where the footprints are sparse in a town
  (`scenery::fill_lights`): Microsoft's footprints miss most of a dense old centre (central Damascus: about 4 200 in
  7 km², a few times fewer than Tel Aviv's centre holds). Each GHS-BUILT-H square (about 100 m) whose average building
  height is 7 m or more gets 12 m squares, its height, until it holds 8 footprints. The height marks a town's blocks
  of flats (Damascus 14–18 m, Cairo 27 m, Amman 14 m, a Nile delta village 14 m; a village of houses 0–6 m).

  The look to aim for is the region on night satellite imagery, NASA's Black Marble (VIIRS day-night band): Cairo and
  the Nile delta the brightest, the valley a thread of lights up the river; the coast from Gaza to Beirut a near
  unbroken band; Amman and Damascus bright blobs inland; Cyprus' towns on its coast[^black-marble-nile]. Syria's
  lights fell by 83 % from 2011 to 2015 (Aleppo 97 %, Damascus 35 %)[^syria-lights]; the lights here are the buildings'
  and lit as Israel's, as the region looked before (the game is set in the 1990s).

  Measured 2026-10-30 (`iaf-scenery theatre`, scenery.md §1.7): 5529 light cells, 911 289 buildings beyond the
  theatre's cells, most of them stand-ins. Cost at night (`BENCH_TOGGLE=_city_lights`, 3000 m at 250 m/s,
  `BENCH_HOUR=22`, one run each on a quiet machine): over Beirut 15.01 → 16.01 ms GPU (+1.0 ms), over Damascus
  15.41 → 16.38 ms (+1.0 ms), as over Tel Aviv (below). The towns' haze (below) spans the whole theatre: 250 m squares, 3254 ×
  about 4230 (13.8 MB, with its mipmaps 18 MB).

  Measured 2026-10-28: 39 s, 3 004 light cells, 597 870 buildings (41 MB) beyond the scenery's 2.08 M: 275 000 in
  nodes the Survey layer lacks (Gaza and the West Bank inside the region, about 60 000 in Tel Aviv's inset), the
  rest at the inset and photo edges inside covered nodes. Tried first: lights only from the scenery cells. Tel Aviv's
  centre, a kept inset, stayed a dark block in the middle of a lit Gush Dan.

**Placement** (`crates/iaf-avionics/src/city_lights.rs`, seeded per cell, the same lights every run):

| Light | Where | Colour |
|---|---|---|
| Street lamp | along every facade of 8 m or more, 5 m out into the street, 9 m up, one every 40 m of facade, at most one per 34 m square (a street lined by buildings gets a row of lamps) | high-pressure sodium orange; white LED for 12 % of the lamps, up to 35 % in the dense centres |
| Lit window | on buildings 6 m and taller, 1.5 % of the window bays (3.5 m wide, 3 m levels), at most 16 per building, just out of the wall | warm white (70 %) or cool white |
| Porch light | one in five low houses, by a wall, 2.5 m up | warm white, dim |
| Obstruction light | on the roof of buildings 60 m and taller | red, always drawn |

The dense centres (40 % or more of a 100 m square built over) get brighter lamps and more white ones. Over the
scenery's 2.08 M buildings: 2.9 M lights, 1.9 M of them lamps and 0.77 M windows, placed in 0.6 s on one core.

**Road lamps** (with Roads = Detailed, §1.8; `city_lights::road_lamps`): the block's roads (the road layer's block
file of the same 4 × 4 cells) get a row of poles, made with the block's other lights:

- on every way tagged `lit=yes`, any class up to track;
- on the untagged motorway, trunk, primary and secondary roads inside towns (inferred: most town main roads are lit,
  and most are untagged). A town: a facade lamp within the 150 m square or its neighbours, or 1500 m of minor roads
  (residential, unclassified) in the square's 3 × 3 neighbourhood, about 7 km of street per km² (inferred: a town's
  street grid holds 10–20, the open country a few hundred metres);
- on the untagged tertiary and minor roads of a town found by its streets with no facade lamp near: outside the
  buildings' coverage (Lebanon, Syria, Jordan, Egypt, Cyprus) its streets have no other lights;
- never on a way tagged `lit=no`, a tunnel, a piece off the ground or a railway; none within 12 m of a facade lamp
  (the street already has its row).

| Class | Height | Spacing |
|---|---|---|
| motorway, trunk | 12 m | 42 m |
| primary, secondary | 10 m | 36 m |
| tertiary | 8 m | 32 m |
| minor, service, track | 6 m | 26 m |

The heights are the usual nominal column heights, 6 m in residential streets[^lamp-height]; the spacing about 3.5–4.5
× the height (inferred: a road luminaire's usual spacing-to-height ratio). A pole stands 1.5 m off the road's edge, on
the right of the way's direction (a dual carriageway mapped as two ways gets a row along each). Colour: sodium, or
white LED on 30 % of the roads (one kind per class within a 3 km square, as OSM cuts a road into many ways); the
motorways and trunk roads full brightness, primary and secondary 0.9, the rest 0.75. Each lamp has a seeded rank, so
it thins with distance as the other lights. A Tel Aviv block: 140 490 lights, 151 597 with the road lamps (+8 %). Over
the Ayalon at night about 30 000 more points are drawn (≈ 0.5 MB); their cost is within the runs' noise (§1.8's
night rows).

Outside the buildings' coverage the road lamps come from the road layer's own blocks: with the road lamps on,
`IafCityLights.blocks_near` also lists every road block the buildings lack, made by the same thread from its roads
only (no second streamer). A block around Amman: 38 068 lamps (a Tel Aviv block: 151 597 lights). Switched during a
flight (Roads, from the in-flight Graphics page), `city_lights.gd` makes every block again at once and keeps its old
points until the new ones arrive (1–5 s); the road-only blocks come or go. Night lights switched to Original during
a flight hide the city lights.

**Streaming** (`crates/iaf-godot/src/city_lights.rs` `IafCityLights`, `city_lights.gd`): blocks of 4 × 4 cells
(≈ 10 km), made on a thread of the extension's own (a plain thread: no Godot pool task to wait for at the quit). It
reads only the buildings of each cell file (`Cell::read_buildings`) and stands each light on the terrain height
field; a block whose terrain is not loaded yet is asked again a second later. The blocks are asked nearest first,
so the towns under the jet light before the far ones (fixed 25 Nov 2026: asked in a hash map's order, which changes
each run, the near blocks over Jerusalem or Tel Aviv waited behind up to 200 far ones, and a night start drew the towns
under the jet seconds late). The haze (below) is made after the blocks asked before it:
over Jerusalem about 15 s after the night begins. Every light has a seeded rank. Each block has three point meshes
by rank:

| Mesh | Lights | Drawn while the block is within |
|---|---|---|
| farthest | rank below 0.02 | 120 km |
| far | rank 0.02 to 0.1 | 45 km |
| near | the rest | 8 km |

A mesh is dropped 3 km beyond its range. Made blocks reach the GPU three per frame. Over Tel Aviv at 3000 m: 209
blocks drawn (52 with their far mesh, 7 with their near one), 634 000 points, about as many as with the far tenth
drawn to 60 km (640 000): the farthest mesh holds a fiftieth of a block's lights.

**Drawing** (`city_lights.gd SHADER`, additive points, no depth write). The points carry the look; the ground stays
night-dark between them:

- Each light is a point with a bright core and a soft halo, 5 m wide in the world, at most 18 pixels and at least
  1.5 pixels within 3 km, falling to 1 pixel by 10 km (at 1080 rows, the 3D render's rows). A point of 1 pixel fades
  under TAA's blend; the near ones are few enough to draw larger. A light smaller than its minimum keeps the energy of
  its glow (its area × 3), so a far town is about as bright on average as a near one, an even carpet instead of a
  white blaze.
- Every light shows to 1.5 km; from there to 6 km only those of rank below 0.1 stay, and from 25 to 40 km only those
  below 0.02. The kept lights take the dropped ones' energy. A far town thins out instead of turning into a solid
  sheet of points.
- A light is pulled toward the eye by its size and 1 % of its distance, so the coarser far terrain does not hide it.
- The lights are emitters seen through clear night air, so they dim far less than the ground fogs: by 0.35 of the
  scene's fog density, blue twice as fast as red (red × 0.75, blue × 1.5), so a far town turns dimmer and warmer.
  They fade out over the last 20 % of 120 km. From 8000 m over the coast the towns show as a lit carpet to the
  horizon. Before (2026-10-28) they dimmed by half the fog and stopped at 60 km: the coast beyond read dark.
- **The haze** over the dense lamp clusters: the lights thread sums every light's brightness per 125 m square (an R8
  texture with its mipmaps; over Israel 1 221 × 3 356, 5.5 MB). Over a box wider than 4500 squares the square grows
  by whole steps of 125 m: with the rest of the theatre's lights, 250 m (3254 × about 4230, 18 MB with the mipmaps). The terrain shader and the scenery's wall shaders read it per
  vertex (a building at its centre) and add a faint sodium emission, the summed brightness to the power 1.5, mostly
  flat and a fifth of it the surface's own colour (`terrain/city_glow.gdshaderinc`): a dense centre glows softly, a
  suburb's sparse lamps hardly. It is a global shader parameter: off (k = 0) by day, with Night lights Original and
  when the flight scene ends. A far vertex reads a coarser mipmap (a texel about a hundredth of its distance), and
  the haze is raised by the fog the lights do not have (`city_glow_fog`: 0.65 of the fog density, as exp(fog ×
  distance)), so after the scene's fog it dims as the points do.

**Cost** (Intel Iris Xe, 2560 × 1440, `BENCH_BEST=1`, mission 311 moved over Tel Aviv at 22:00, 3000 m at 250 m/s,
2026-10-28): `tests/godot/_flight_bench.gd` with `BENCH_TOGGLE=_city_lights` shows and hides the points and the haze
every 0.5 s in one run, so the cost is free of the run-to-run noise (± 1.5 ms here). Four runs:

| GPU time per frame | city lights off | on | cost |
|---|---|---|---|
| run 1 | 15.35 ms | 16.80 ms | +1.45 ms |
| run 2 | 17.18 ms | 18.98 ms | +1.80 ms |
| run 3 | 17.92 ms | 18.90 ms | +0.98 ms |
| run 4 | 16.92 ms | 17.94 ms | +1.02 ms |

About 1.2 ms (7 %). With the far meshes (lights to 120 km), 2026-10-30, the same command on a quiet machine (load
0.5–1.5), two runs per leg: +1.46 and +1.49 ms at 3000 m, +1.46 and +1.58 ms at 8000 m (`BENCH_LEGS=8000:300:20`),
about 1.5 ms (9 %). Memory: ≈ 640 000 points around Gush Dan with Tel Aviv's inset (16 bytes each, ≈ 10 MB) and the
haze texture (5.5 MB). The points' cost is their fill: with a 1-pixel minimum everywhere 1.0 ms, with 1.6 pixels 2.7
ms, with 2 pixels near and the haze read per pixel 2.5 ms; their vertices alone cost about 0.9 ms. Measure again with:

```sh
flock ~/.cache/iaf-gpu-bench.lock tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 BENCH_BEST=1 BENCH_HOUR=22 \
  BENCH_AT=318500,540500 BENCH_LEGS=3000:250:20 BENCH_SETTLE=6 BENCH_SET=night_lights=detailed \
  BENCH_TOGGLE=_city_lights -- --log-file /tmp/b.log --resolution 2560x1440 --path iaf-reborn -s ../tests/godot/_flight_bench.gd
```

Tried and dropped (2026-10-28):

- points of 1.8 pixels at least and a 7 m glow, with 3.5 % of the windows lit: 3.6 ms; the far towns burned white
  where many points overlapped;
- the far points `1 / kept share` brighter without the energy rule: a white blaze from 10 km on;
- the lamps as one per 26 m square: 6.1 M lights over the layer, half of them windows, too many points to fill;
- the glow as the surface's own colour under sodium light (emission = albedo × light, up to 0.35): whole districts
  read as the daytime photo tinted orange, the roofs' and fields' texture plainly visible (Haifa's hillsides as at
  dusk). Now a faint, mostly flat haze over the dense centres only;
- the glow read per pixel: 0.6 ms; per vertex it is smooth enough for a haze.

Open:

- Turkey's Hatay strip and Saudi Arabia's north-west corner of the theatre have no building source (scenery.md §1.7):
  their towns are dark.
- With Anti-aliasing TAA the far 1-pixel points are softer and dimmer than with MSAA (the temporal blend averages a
  point that is under a pixel).
- From above the cloud layer (`night_high`: 8000 m in mission 231, the layer at 7000 m) the moonlit deck covers the
  ground and the towns show through it only as faint specks.

Screenshots: `tests/godot/_showcase_shot.gd` scenes `night_city` (Gush Dan from 3000 m), `night_high` (8000 m over
the sea), `night_town_low` (300 m over Rishon LeZion) and `night_haifa` (Haifa bay from 3000 m), with `-- --hour 22`;
`SHOW_NO_CITY=1` hides the city lights for a before picture. The night glows there are sized in the shot's rows (the
window under xvfb is smaller). Test: `test_city_lights.gd`.

## 6. Effects, Detailed (built: shared/mission/gpu_fx.gd)

Preferences → Graphics → MORE → **Particle effects = Detailed** (ours, docs/deviations.md §2) draws the original's effects
with GPU particles. It takes effect at the next flight. What spawns, when, where, how fast, how wide and for how long stays the original's
(docs/damage.md §6): `damage_effects.gd` and `trails.gd` make every decision as in Original and hand each spawn to
`gpu_fx.gd`, which only draws it.

**How it works.** Three particle pools (`GPUParticles3D`, fed one particle at a time with `emit_particle`):

| Pool | Size | Look |
|---|---|---|
| Smoke | 16 384 (Modern IAF: 32 768) | alpha-blended, sorted by depth; the shape and edges come from two noise octaves; lit by the sun with a sphere-like normal (bright sunlit side, darker core); soft where it meets the ground (depth fade); Modern IAF takes both octaves from the smooth noise, as the ridged one's crests (the 1998 game's Detailed look) show as pale veins on a puff seen from near |
| Fire | 4 096 | additive; a temperature ramp (white-yellow core, orange, dark red) that cools with age and with the noise; drawn after the smoke, so it glows through it |
| Sparks | 4 096 | additive streaks stretched along their velocity (0.08 s of travel), falling, white-hot to orange |
| Embers (Modern IAF) | 2 048 | an intercept's burning pieces (`embers`, [../modern-iaf/docs/campaign-plan.md](../modern-iaf/docs/campaign-plan.md) §16.3): soft streaks one second of their fall long, at least 3 pixels wide, falling at g |

**Modern IAF's intercepts** (`damage_effects.gd`; the figures are Rust's, `crates/iaf-avionics/src/fx.rs` through
`IafFx.burst` / `burst_at`; sources in [../modern-iaf/docs/campaign-plan.md](../modern-iaf/docs/campaign-plan.md)
§16.3). Sizes go with k = (warhead kg / 89)^(1/3):

- a flash 60 m · k wide dying over 0.35 s · k, swelling into a fireball 30 m · k wide (40 % to full size in about
  0.5 s) that burns out over 1.2 + 0.4 k s; on screen the flash is at least 7 % and the fireball 4 % of the view's
  height;
- a light pulse reaching 3 km · k; the four strongest light the missile smoke near them orange (`missile_fx.gd
  flash_light`, the smoke shader's `flashes`);
- 24 + 24 k burning pieces for 3–9 s in the embers pool, each a soft thin streak one second of its fall long
  (`EMBER_STREAK_S`), brightest at its head, 4 times the sparks' brightness (`EMBER_GAIN`);
- from 30 km up a faint blue-pink sphere 1.5 km · k wide for 3 s, the whole burst by 60 km (exo-atmospheric kills).

The motor lights the newest 1.2 s of its smoke (`hot_time`). At night the smoke keeps at least 0.2 of its daylight
brightness (`NIGHT_FLOOR`: the moon, the stars and the towns' light on it).

**Night glow** (Modern IAF, Detailed effects, at night; `render_options.gd night_glow`): only what is brighter than
1.5 (the motors, the flashes and fireballs) blooms, added over glow levels 2, 4 and 6 (weights 0.5, 0.8, 1.0) at
intensity 0.9. It is off by day, through the goggles or the F-35I's night camera (§8), with Original effects and in
the 1998 game. Its cost is measured in the prologue's
peak bench at night, with the bigger intercepts ([../modern-iaf/docs/campaign-plan.md](../modern-iaf/docs/campaign-plan.md) §16.6: with the bigger bursts, +0.3 ms GPU on the
build PC and about +1.8 ms on the Iris Xe). The sensors' pictures of the lit scene (a pod's television, a
weapon's video) draw without it (`terrain_view.gd _sensor_env`): the city lights, at their least size in pixels,
overlap there, pass the threshold and their bloom covers the picture in grey. The infrared pictures: §8.4.

**Least sizes in pixels.** A smoke trail (3 px), a motor's glow (12 px; Modern IAF's sized flames 20 px) and an
ember keep a least size on screen. The metres a pixel spans at 1 m from the camera, 2 tan(fov / 2) / the view's
height, come from the camera each frame (`missile_fx.gd px_per_m`, the uniform `px_m`). The projection matrix and the
viewport size read in the vertex shader gave far too small a pixel, so far glows drew at their true size, a pixel or
two (found 7 December 2026).

Each particle carries its spawn data (position, velocity, life, width at birth and death, grey, delay, drag). The
pools only free a particle at the end of its life; the draw shader computes the position, width and fade straight from
the age with a formula (a closed form: no step-by-step simulation), on a clock that advances with the frame time (so it stops in the pause and follows time
compression). The noise texture is generated at run time with FastNoiseLite.

**Per effect:**

| Original effect (docs/damage.md §6) | Detailed |
|---|---|
| Smoke puff (0x100, damage smoke, columns, streamers, smoking pieces, the flare's smoke) | one smoke particle with the puff's position, velocity, life, widths, grey and delay |
| Fireball (0x10, 1.2 s, 256 m sprite) and small fire (0x10000000, burning pieces, cluster bomblets) | a burst inside the same spot and life, every particle ending by the fire's end: 22 rolling fire balls that expand fast and slow down (drag), 28 sparks, 10 dark smoke balls that rise from 0.4 of the fire's life. Small fires get half the particles. The lingering smoke comes from the original's own puffs and columns |
| Missile / rocket trail (trails.gd, 3.5 s) and its motor glow (missFLR) | a continuous smoke trail and a motor flame while the motor burns (below, `missile_fx.gd`); the trail bookkeeping (owners, 99 trails, 256 points) stays the original's |
| Wingtip vortices | the condensation streamers below, instead of the original ribbons |
| Afterburner flame | the original cones, plus the heat haze below |
| Debris, shatter pieces, the flash light, chaff | the original's |

**Missile smoke and flame** (`missile_fx.gd`, fed by `trails.gd` with the head of each missile or rocket trail):

- **Smoke**: one ribbon per trail through the head's positions, a point every 1/30 s (the newest follows the head).
  The vertex shader turns it to face the camera around its length and moves each point by its age: 0.6 m wide at the
  nozzle, ≈ 10 m after 2 s, ≈ 14 m after 5 s, ≈ 18 m at 10 s and ≈ 23 m at 20 s (as wide as the original ribbon,
  for spotting; a first, thinner trail at a real missile's early-seconds width was tried on 2026-10-26 and dropped: at
  range it thinned to a hairline and at dusk it nearly vanished, so launches were harder to spot than with Original),
  swelling and narrowing every ≈ 60 m;
  it meanders slowly, rises a little and drifts with the wind. The fragment shader shades it as a tube: white smoke
  scatters light many times, so its shadow side keeps at least 55 % of the sunlit side's light, plus the gradient
  sky's colours (set by the time of day, §4); the sun's colour warms the sun side, its rim, and the smoke seen
  toward the sun. While the sun is up its colour lights the smoke at full strength (its brightest channel at least
  0.9): the time of day dims the light colour toward dusk for the ground, but sunlit smoke still glows. Its
  brightness never drops below 0.95 (the hue kept), as bright as the original's flat white trail, so a launch is as
  easy to spot at dusk. The scene's
  fog covers it by distance. Two noise octaves, in metres, eat its edges and vary its density, more as it ages; the
  core stays dense. It fades out from 10 s to 20 s and stays after its missile hits or is gone. It is at least 3 px
  wide on screen (thinner smoke gets a lower alpha instead), so a far trail stays a clear band, and a trail only a
  few pixels wide keeps a plain soft profile. Seen along its length it is a plain soft cone (no swelling or noise,
  which would stack into rings), and its first 10 m fade in. Seen from straight behind or ahead (2026-10-29), the
  flat ribbon showed as a hard-edged wedge: there (within ≈ 30° of the view axis) a round puff at each point, facing
  the camera, as wide as the smoke and soft over most of its radius, fades in while the ribbon fades to 10 %, so the
  trail reads as a round plume. Off the view axis the puffs have no area and draw nothing, so the side view is
  unchanged.
  Up close (2026-10-28) it reads as a soft translucent column, the way launch photos show it: within ≈ 40 m of the
  camera it takes a real motor's width (0.35 m at the nozzle, ≈ 2 m after 1 s, ≈ 4 m after 3 s, ≈ 8 m at 20 s),
  blending to the wide spotting trail by 250 m, so the look at range and at dusk is unchanged. There its opacity
  follows the path through it (1 − e^(−2.5 · chord), at least 0.6, the chord from the width: denser as it grows;
  2026-11-14, was 1 − e^(−1.2 · chord) with no floor, which left a young trail at 40–250 m faint), a third, sub-metre noise octave churns and eats its edges, the edge band is wider, its brightness floor
  drops from 0.95 to 0.7 (the tube's shading shows), and within 1.5 m + one width of the camera it fades out: a chase
  or cockpit camera never sits in a flat white card. The smoke starts right behind the flame (its newest 2 ms fade
  in; a fade over the first 0.08 s left a gap of tens of metres behind a fast missile).
- **Flame**: at the nozzle (MissileFlareDistance, 1 m, ahead of the trail head) a 3.2 m plume along the flight path,
  white-hot (HDR, so AgX turns it white) to orange at the tip, flickering; a round glow at least 12 px wide, strongest
  seen from behind (5 m across from 150 m off, a quarter of that within 15 m, so a chase camera sees a bright nozzle,
  not a white blob); and an orange light (25 m, no shadows) on the first 4 flames. In Modern IAF the light grows to
  its full strength over its first 0.5 s (`LIGHT_RAMP`), so the launching jet warms gradually as the motor lights. The
  flame replaces the missFLR sprite.
- **Burnout**: the smoke and flame stop when the motor burns out and the weapon coasts on clean; its flight is the
  original's either way. The burn is the real motor's, by weapon (`missile_fx.gd MOTOR_BURN`, table below); a
  weapon without a sourced figure uses its motion's burn (`time_left`, docs/weapons.md §5.3). Rockets (560) burn
  1.07 s, the Hydra 70's Mk 66 motor of the LAU-61 pod[^hydra].
- **Caps**: 24 ribbons (the oldest goes first), 1024 points each (2 ribbon and 6 puff vertices a point: ≈ 197 000
  vertices in all), 8 flames; Modern IAF's flares' smoke has 32 ribbons of its own.
- **Modern IAF** (modern-iaf/docs/weapons.md §2 "Missile smoke"): a point every 10 m of the way rather than one a
  frame, each end-on puff a capsule reaching back to the point before it, a darker shadow side, earlier swelling and
  a break-up into lumps with age, a soft edge up close and at the ground (the shader's `modern`); the 1998 game's Detailed smoke is unchanged.
- **No stutter**: both materials are drawn once behind the loading screen (`damage_effects.gd warm_up`), so the first
  missile compiles nothing.
- **Where the points go** is Rust (`IafSmoke`, `crates/iaf-avionics/src/smoke.rs`): `missile_fx.gd point` queues each
  head, and at the end of the frame one call lays every head given in it. A ribbon's mesh has room for twice its
  points (up to the 1024 kept), the room past the head one repeated vertex that draws nothing; Rust writes the changed
  points' bytes into it in place itself (`RenderingServer.mesh_surface_update_vertex_region` and `…attribute_region`)
  and sets its bounds, kept as the points are laid; the mesh is made again only when the ribbon outgrows its room.
  `missile_fx.gd` places the flames.

Motor burn by weapon (boost + sustain). Where two figures or a range are given, the value used is their sum or middle
(inferred).

| Weapon (bdb name) | Burn used | Source |
|---|---|---|
| R-60 (AA-8) | 4 s | "3–5 s" of motor time[^r60] |
| S-75 (SA2) | 26.5 s | booster about 4–5 s, main engine about 22 s[^s75fx] |
| S-125 (SA3) | 23 s | booster 2–4 s, sustainer up to 20 s[^s125] |
| S-200 (SA5) | 104.5 s | boosters 3–5 s, sustainer 51 to 150 s[^s200] |
| 9K33 Osa (SA8) | 17 s | booster 2 s, sustainer 15 s[^osa] |
| MIM-23 Hawk (Hawk) | 26 s | M112 motor (I-Hawk): boost 5 s, sustain 21 s[^hawk] |
| Hydra 70 rockets (560) | 1.07 s | Mk 66 motor[^hydra] |

Open: no citable burn time was found for the AIM-9D / L / M / X, Python 3 / 4 / 5, Shafrir 2, AA-2, AA-6, AA-10, AA-11,
AIM-7B / F / M, AMRAAM, HARM, Shrike, Maverick, SA-6 and SA-13 (searched again on 2026-10-29: Wikipedia
en / ru, designation-systems.net, FAS, ausairpower.net, missilery.info, airwar.ru). The public pages name the motors
(Mk 36 for the AIM-9D to X, Mk 38 / 52 / 58 for the AIM-7) but give no times; figures appear only on game and
simulator forums (e.g. R-73 6.8 s and R-27E 11 s, said to come from the MiG-29 flight manual, which was not found).
For the SA-6 only the ramjet sustainer is given (at most 20 s[^kub]); its booster's time is open. These weapons
burn their motion's burn, which is longer than the real motor's (AIM-9L 16 s, docs/weapons.md §1.2; AMRAAM 35 s,
§11.2).

**Contrails** (new content): an aircraft above 9000 m (the Schmidt–Appleman limit of an atmosphere 10 °C warmer than
the standard one) leaves white condensation from each engine nozzle: a particle every 3 m, 1.2 m growing to 9 m,
lasting 6 s (`gpu_fx.gd contrail`, called for the player in `terrain_view.gd` and for AI jets in `ai_flights.gd`).

**Heat haze**: each afterburner nozzle gets a refracting cone (`afterburner.gd haze`): radius r at the nozzle growing to
2.2 r, 8 r long behind it, in the model's own frame, so it starts at the nozzle and moves with the jet. The shader
shifts the screen copy by scrolling noise, strongest across the middle of the cone and fading along it. Strength:
the engine level / 100, × 1.6 in afterburner; hidden below level 31. It draws before the flame, so the flame glows on
top. The screen copy holds the opaque scene, so the haze blends in only as far as the shimmer needs. A shifted sample
farther away than the pixel's own (by the depth texture, more than 0.5 m) is not taken: the pixel keeps its own colour,
so the town or the sky beside the body never shows through the jet.

**Condensation** (new content, `vapour_fx.gd`, fed by `gpu_fx.gd contrail` with each jet's flight state): water vapour
condenses where the air around a jet cools below its dew point[^wtv][^vcone]. Three effects, on every jet within 3 km
of the camera (the player's and AI jets). With Detailed they replace the original wingtip ribbons (`terrain_view.gd`,
`ai_flights.gd`); Original keeps the ribbons and has none of these.

- **Wingtip streamers**: vortex cores condense most at high angle of attack, as in a fighter's high-G
  turn[^wtv]. Each tip leaves a thin camera-facing ribbon of points in the air behind the jet. A point lives 0.55 s
  (≈ 110 m at 200 m/s), widens from 0.22 m to 1.1 m and fades as (1 − age)^1.6. The ribbon is solid for its first ≈ 0.1 s
  and then breaks up into noise. It fades in over the first 0.5 m behind the tip (per pixel: one frame's segment is
  several metres long), so it has no cut end. Each point
  drifts at 2.5 m/s in a spiral around the trail (the two tips turning opposite ways) and sinks at 0.6 m/s with the
  downwash, so the wisp twists and wavers (inferred). The tips are the outermost vertices of the model's meshes, its
  root mesh (the fuselage and wings) included (the night lights' wingtip spots, `night_lights.gd`): on the F-16 the
  aft fin of the wingtip missile, the tip's trailing edge.
  Strength follows the physics under one fixed humidity. The lift per span is ρ·V·Γ[^kj], so the tip vortex's
  circulation Γ grows with the lift; the core's pressure (and so temperature) drop grows with Γ², which for a given wing
  is ∝ n·CL·(W/S) (inferred). CL = n·(W/S) / q from the load factor n and the dynamic pressure q (ISA density at the
  jet's altitude), capped at 1.8, with one wing loading W/S = 3 500 Pa for every jet (the F-16's: 9 207 kg on
  27.87 m²[^f16] is 3 240 Pa, more with stores). The streamers start at n·CL = 2 and are full at 5 (inferred): from
  ≈ 2.2 G (full 3.5 G) at 120 m/s, from ≈ 3.7 G (full 5.8 G) at 200 m/s, hardly at all at 250 m/s below 5 G. So a hard
  pull at low speed (where the original draws its wingtip ribbons, 75–150 m/s) condenses as much as a harder one fast.
  They fade out within ≈ 0.12 s once the pull ends.
- **LEX sheet** (F-16, F-16I Sufa, F-35I, F-15, MiG-29, Kfir, Lavi): the vortex off each leading-edge
  extension[^wtv] as a thin translucent sheet. It starts where the extension's vortex rises and runs along the
  extension to the wing's leading edge, then streams aft to 0.95 of the length, 15 % farther out, lifting off the wing
  by 5 % of the length. On the F-35I the extension is the chine beside the intake, on the F-15 the wing glove beside
  the intake, on the Kfir and Lavi the canard (its vortex runs from the canard's root over the wing). Both spots are
  measured on each model the game draws (the original, the Detailed and the Sufa models; `vapour_fx.gd LEX`, keyed by
  the model's file): x the vortex core a little inboard of the edge, y the skin's top there (on the Sufa its
  conformal tanks). The sheet is a 140° arc flattened to 0.45 of its width, 0.8 % of the length across at its start,
  4 % at the wing and 10 % at its end, riding 0.4 % of the length above the skin, so it never paints the skin. Its
  noise runs in streaks along the flow, scrolling aft; it fades in from its start, thins to nothing at its edges and
  frays out behind the wing. At most 0.4 opaque. Seen along it (from the cockpit looking back) it keeps its full
  strength: the eye looks down the length of the cloud. Strength: from 10° AoA (full at 20°).
- **Vapour bell**: a flickering shell around the fuselage from the canopy (0.28 of the length) to the wings' trailing
  edge (0.7), flaring out to 0.9 of the half span. Its front is soft and its aft edge ragged and soft: the cloud ends
  at the shock, where pressure and temperature rise again[^vcone]. Seen along the jet's axis (from behind or ahead)
  it fades out, so it never shows as a ring or disc. Near Mach 1 low down (from Mach 0.86, full 0.95–1.03, gone by
  1.2; below 300 m full, gone by 2500 m) it is the vapour cone: it forms in transonic flight, not exactly at
  Mach 1[^vcone]. Under high G at speed (5 G, full at 8 G; from Mach 0.55, full at 0.8) it flattens onto the wings'
  upper side (wing vapour).

All three need humid air: they fade out between 1500 and 6000 m (inferred: the air near the ground carries the most
water). Each strength eases in over ≈ 0.15 s.

**Far off** (out to the 3 km where they end): a streamer and the LEX sheet stay at least 2 pixels wide, as the missile
trails do. A streamer that widens for this loses opacity only as (true width / drawn width)^0.3; the sheet widens
around its vortex core and its streaks turn into an even haze, denser than their average, below ≈ 12 pixels across
(they would flicker). The bell's puffs and soft outline give way to an even haze below ≈ 3 pixels a metre. Up close
nothing changes: the minimum only applies once the true width is under 2 pixels. They draw unshaded white: the sun's colour × its energy (to 1.5) plus
0.25 sky light, up to 1.6, so the tone mapping keeps sunlit vapour white (dim at dusk and night). They fade out
within 0.5–4 m of the eye: no hard edge at the near plane.

**From the cockpit**: the cockpit views draw the cockpit model (`*_bc`, terrain_view.gd `own_bc`), not the jet
model; it is larger than the jet model (the F-16's wingtips 10 m from the axis against 7 m) and placed by the eye.
So the player's condensation in the cockpit views leaves the cockpit model's own wingtips and LEX
(`terrain_view.gd vapour_state` hands vapour_fx.gd that frame). The cockpit model is cut at the eye: its nose and
length come from where the eye sits along the jet model (descriptor `eye`). The eye is inside the vapour bell there,
so the bell shows all round, with no axis fade; its silhouette fades over a wider angle and its noise is coarser and
denser, so the close fog has no hard glassy arc and no dark speckles. Looking straight back in a hard level turn (banked acos(1/n), the
horizon tilted), both streamers run from the wingtip missiles' aft fins up towards the inside of the turn, where the
jet's flight path lies behind it, and the LEX vapour pours back beside the spine behind the seat; the Mach 0.95 pass wraps the canopy in mist from the canopy back. The original's snap views cannot look down
(pitch ≥ 0.1 · (|yaw| − 90°)), so looking left or right (90°) the wing and its streamer are below the view; back-left
and back-right (135°) look along the wing to its tip. On the F-35I the cockpit model's wide aft fuselage (ours,
`tools/f35i/bc.py`) is higher than the eye's line to the trails: it hides the LEX sheet and all but the streamers' far ends in
every snap view.

Tried and dropped from the cockpit (2026-10-26):
- Wings-level pull-ups as the cockpit test flight: the horizon stayed level, and the trails lay below the wings, out
  of the back view. The shots fly the banked level turn instead.
- A fade-in along the streamer's first 0.8 m carried per vertex: at 30 fps a frame's segment is ≈ 7 m long at
  200 m/s, so the streamer started a wing's width behind the tip. The fade is per pixel now.
- The streamer solid for 40 % of its life with a flatter edge profile: from the cockpit it read as a white rod laid
  over the ground.
- The LEX plume's (the half tubes', below) noise 5× finer across and 3× coarser along from inside: a regular feather fan. The plain noise
  read as a cauliflower puff; 1.5× across and 0.6× along is between.
- The left / right snap views (90°): they cannot look down, so in the banked turn they show only sky or ground.

Tried and dropped for the LEX vapour (2026-10-29):
- Two flattened half tubes widening from 3 % to 18 % of their run, from a per-plane spot estimated from drawings
  (x 0.17–0.3 of the half span, z 0.33–0.4 of the length) out to 0.55 of the half span: they lay on the wing, and on
  the F-35I read as a flat white patch. The spots started up to 0.12 of the length behind the real LEX's start and
  0.1 of the half span inboard of it on the F-16. The thin sheet from the measured spots replaced them.

Cost (not measured yet):
- CPU: one `ImmediateMesh` rebuilt in GDScript each frame, ≈ 130 triangles per jet in a hard turn at 60 fps
  (2 tips × 33 points × 2).
- GPU: per jet a bell (363 vertices) and a LEX sheet (306 vertices), alpha-blended. The overdraw of a bell filling the
  screen in a close chase view is the main cost.
- Shader compiling: all three materials are in the scene from its start (a degenerate triangle, an invisible bell and
  LEX sheet), so their pipelines compile behind the loading screen.
- To bench: `tests/godot/_fx_bench.gd`'s on / off switching, with the jet held in a 7 G turn or a Mach 0.95 pass and
  the camera close behind it.

Shots: `tests/godot/_vapour_shot.gd` (F-16 Original and Detailed, F-35I: the turn from behind, from the side and
from 3 km, the low pass from behind and from the side, wing vapour; from the cockpit straight back and back-left / -right in a level
turn banked acos(1/n) at 7 G and 200 m/s and at 4.5 G and 120 m/s (the original's ribbon regime, so the pairs show
both rules), and in the Mach 0.95 pass; `VAPOUR_FLIGHTS` / `VAPOUR_LOOKS` pick some of them; `VAPOUR_BEFORE=1` takes the same shots
with Original). The LEX spots: `tests/godot/_lex_dump.gd` dumps each model's triangles, `tools/lex_measure.py` prints
its planform (half width and skin height per slice) and a top-view height map, and the skin's height at given spots.

**Cost** (M4 Pro). Mpx = million pixels; overdraw = the same pixel shaded again by each overlapping particle.

| Measure | Original | Detailed |
|---|---|---|
| CPU, the puffs per frame (`test_particle_effects.gd`, every explosion kind at once, ≈ 1 900 live puffs) | 0.67 ms | 0.08 ms |
| GPU, mission 231: the effects' drawing on − off (`tests/godot/_fx_bench.gd`: every 2 s a vehicle and an aircraft explode and a missile hits, two missile trails, three smoking units; switched every 120 frames in one window, median of 9 pairs; 3840 × 2160 at render scale 1.6 = 22 Mpx) | +0.30 ms | +3.38 ms (quartiles +3.07 / +3.65) |
| The same in mission 221 | −0.04 ms | +2.84 ms (quartiles +2.42 / +3.12) |

That is ≈ 0.13–0.15 ms per Mpx under this heavy burst: ≈ 0.3 ms at 1920 × 1080 and ≈ 1.2 ms at 3840 × 2160. The
smoke's overdraw sets the cost; the trail spacing (1.5 m) and widths are the knobs. These measurements predate the
missile smoke ribbons (not measured yet).

Modern IAF's weapon effects (modern-iaf/docs/weapons.md §2: tracers, missile smoke, fireballs, flares), measured
2026-12-02 on this laptop's Iris Xe at 2560 × 1440 with every graphics option at its best, from the cockpit in a busy
fight (`modern-iaf/tests/_weapon_fx_shot.gd` `FXS=bench`: four MiG-29s, two Python 5s, gun bursts, a flare every
2/3 s, a jet's explosion every 2 s; 900 frames): before, a frame median 42.2 ms (95th percentile 56.4 ms, GPU 29.6 /
37.6 ms); after, 41.4 ms (47.7 ms, GPU 29.2 / 31.9 ms). The sized fireballs draw far less smoke and fire over the
screen than the 1998 fireball's 256 m, which pays for the flares' and the denser trails' extra ribbons. Both runs have
one hitch of 0.4–0.46 s in the bench, the same in both (its cause not identified).

The missile smoke's cost (inferred, not measured): CPU, one `ArrayMesh` rebuild per burning missile per frame (up to
640 points); GPU, the ribbons' alpha-blended overdraw (the end-on puffs only near the view axis), which is far smaller than the old puffs' (one layer, a few
metres wide), and up to 4 small omni lights. To measure it: `tests/godot/_fx_bench.gd` (its two missile trails) on
the Iris Xe at 2560 × 1440, Particle effects Original against Detailed.

**Shots** (local, `assets/converted/research/fx/`, `tests/godot/_fx_shot.gd`, Original then Detailed side by side in
`cmp_*.png`): `bomb_*` (a bomb's hit), `vehicle_*` (a ground vehicle destroyed), `hit_*` (a missile's hit), `air_*`
(an aircraft destroyed in the air), `trail_2.5` (a missile trail), `haze` (the engines in afterburner, close up, seen
from behind through the haze). The missile smoke and flame: `tests/godot/_missile_fx_shot.gd` (a launch from
beside, from behind, mid-flight, and the trail 4 s after the hit; any time of day; before / after).

## 7. Airbases, Detailed (built: shared/terrain/airbases.gd, terrain.gdshader)

Preferences → Graphics → MORE → **Airbases = Detailed** (ours, docs/deviations.md §2) draws the nearest base's runways,
taxiways and aprons as a procedural surface with ICAO markings when the camera is near the ground. Original shows the
1998 imagery's painted runways. Rendering only: the flight model's runway surface stays terraintype.dat's.

**World scale Real**: the surface is always on, each base drawn at its real site from the moved runways and the
turned mask ([world-scale.md](world-scale.md) §4.2, §4.3).

**The data** (`iaf-terrain airbases <install> <theatre> <out>`, run by `tools/setup-cli.sh`; `crates/iaf-tools/src/airbases.rs`).
For each of iaf.ibx's ten bases, from the 1998 art at level 1 (2.5 m per pixel) around the base's terraintype.dat
runway cells:

1. **The runway through the lineup point.** iaf.ibx's lineup point and RunwayNumber give a line. The runway's colour
   is sampled along it (150–1200 m), and the asphalt pixels are the grey ones and those of that colour.
2. **The other runways.** The search drops asphalt strips narrower than ≈ 28 m (taxiways), then takes the longest
   straight run of asphalt per heading (0.5° steps; gaps up to 140 m bridged, so a crossing runway does not cut it).
   It repeats until no run reaches 1800 m.
3. **Measuring a runway.** The centreline runs through the middles between the edges at 20 % and 80 % of the run
   (twice). The edges lie where the art gets more than 25 levels brighter than the runway's middle (the shoulders and
   infield) or stops being asphalt. The ends lie where asphalt stops along the centreline, plus at most 120 m of grey
   concrete (the ends where the art paints the numbers). A runway is 35–120 m wide and at least 1800 m long.
4. **Thresholds.** The lineup point is its runway's threshold. Other ends: the art's threshold stripes (a third to
   nine tenths of the points across the runway bright, over ≥ 12 m) within 900 m of the end, else the end itself.
5. **Designation numbers**: the runway's own heading over ten, 01–36 (docs/deviations.md: the art's template numbers
   are covered).
6. **The paved surface** (a mask, 2.5 m pixels). A pixel counts as paved when its colour is one of these:
   - pavement grey (little colour, not brown, not dark), anywhere;
   - the aprons' blue / purple tint, anywhere;
   - the runway's own colour, within 100 m of the runway leaves;
   - a taxiway's own colour. Taxiways are often lighter or warmer than the runway, and differ from each other and from
     the aprons, so each segment of iaf.ibx's taxi paths samples its own colour (the median of its grey samples off
     the runways). That colour counts within 30 m of the segment, and within 600 m of the runway leaves for pixels that
     are not dark: taxiways no taxi path follows, such as Ramon's parallel taxiways, have the same paving.

   Roads (narrower than 12 m) are dropped, and only pixels reached from the runways within 1.5 km stay. The edge is
   then closed over 5 m (gaps and notches filled). Within 40 m of the runways' sides it is also opened over 7.5 m: the
   shoulders' worn grey made a wavy fringe there, and the opening drops it but keeps the wider taxiway junctions.
   The art's colours make the edge wobble by 5–10 m, so the outline is then straightened: traced along the pixels,
   each point averaged with its neighbours within 12.5 m along the outline, simplified to straight edges
   (Douglas-Peucker, 5 m), and drawn back with anti-aliased edges. Outline parts under 100 m² (specks, small holes)
   are dropped. The file stores the paved coverage, so the edge lies where the value is 0.5.

   Concrete (the aprons' tint) is a second channel, set per apron instead of per pixel: the surface off the runways is
   eroded over 12.5 m (the taxiways drop out), and each remaining part is concrete when most of its pixels show the
   aprons' tint. The concrete parts then grow back over the surface off the runways. The file stores concrete as
   coverage blurred over ≈ 5 m (edge at 0.5).
7. **Taxi lines**: iaf.ibx's taxi paths (runway → hangars, hangars → runway, each hangar's turn point → hangar), the
   paths the AI taxis, as a distance field in the mask's third channel (0–10 m, 4 cm steps).
8. **No runway in the art** (bases only in the coarse imagery): the AI's runway, 3000 × 45 m from 150 m behind the
   lineup point.

Result (`assets/converted/terrain/airbases.json` and `airbases/<base>.png`):

| base | runways (heading, length × width) | threshold from the ends |
|---|---|---|
| Ramon | 229.7° 3516 × 78 m, 050.0° 3374 × 78 m | 124 / 0, 0 / 0 m |
| Tel Nof | 090.2° 4446 × 92 m, 150.0° 3918 × 92 m | 370 / 98, 86 / 66 m |
| Ramat David | 270.4° 4264 × 97 m, 150.0° 4122 × 97 m, 029.9° 3264 × 96 m | 672 / 0, 150 / 284, 394 / 396 m |
| Refidim | 270.0° 3950 × 77 m | 772 / 0 m |
| Damascus | 059.7° 3946 × 75 m | 0 / 125 m |
| Kuzeir | 279.8° 3702 × 84 m, 100.0° 3538 × 75 m | 154 / 10, 0 / 0 m |
| Bley | 234.8° 4058 × 95 m, 055.0° 3860 × 96 m | 370 / 0, 352 / 356 m |
| Inshas, Ryak, Aman | the AI's runway (no runway found in the coarse art) | 150 m |

At Ramat David and Ramon the headings match the original's painted runway digits within 0.5°, and each runway reaches
past its digits (test `runways_of_the_real_bases`). At Ramat David the original light set `lt_dvd_h` (§5) stands at the
runway edges: the edge lights lie a median 2.3 m outside the derived edges (quartiles +0.2 / +6.3 m;
`test_airbases.gd`).

**The drawing** (`terrain.gdshader`, the globals `terrain_airbases`, `airbase_mask`, `airbase_mask_rect`, `airbase_data`,
`airbase_info`). `airbases.gd` picks the base whose runways' middle is nearest the camera (within 32 km) and hands the
shader its mask and a small float texture: per runway its centre, direction, half length and width, numbers and
thresholds. In the terrain's fragment, inside the mask's rectangle and within 28 km (faded from 20 km).
Tried and dropped (to 2026-11-14): a fade from 2.5 to 6 km, then 12 to 16 km; the runways read faint from farther out.
Only the nearest base is drawn, so two bases nearer than about 30 km to each other swap at the midpoint (open):

- **Edge**: the mask is read with bilinear filtering, and while a mask texel spans more than a screen pixel the
  pavement starts where the paved coverage crosses 0.5, over one screen pixel (from `fwidth`). So the edge is smooth
  instead of following the mask's 2.5 m pixels. From a texel per pixel on, the (mipmapped) coverage itself is the
  pavement's share, so a texel holding a taxiway or a runway with sand beside it keeps that share. Tried and
  dropped (to 2026-11-14): the edge at 0.5 at every distance; the taxiways vanished from about 3 km and the runways
  from about 10 km, where their texels hold less than half, and popped back in on the way in.
- **Surface**: the imagery blurred to ≈ 16 m gives the tone (so it fades into the imagery far away), pulled 80 %
  toward real asphalt's brightness (albedo 0.08) so the paint stands out on light and dark art alike (60 % toward
  0.1, tried until 2026-11-14, left Modern IAF's runways as grey as the ground toned to the photo around, faded out
  from about 10 km). Variation:
  patches (≈ 40 m), grain (≈ 2 m), 7.5 m paving lanes with dark seams, repaired patches (1 in 8 of 40 × 7.5 m cells).
  Aprons: 5 m concrete slabs along the base's first runway, each its own shade, dark joints. Roughness 0.88 (paint
  0.7), a faint aggregate relief within 300 m. The terrain close up's relief is the ground's, so the pavement drops it.
- **Markings** (ICAO Annex 14 sizes for a 60 m runway, scaled by the width, at most × 1.6): threshold stripes (8 each
  side, 1.8 m, 30 m long, 6 m past the threshold), the designation (two digits 9 m tall, 12 m past the stripes),
  centreline (30 m dashes, 20 m gaps), touchdown zone marks every 150 m (3, 3, 2, 2, 1, 1 bars), the aiming point
  (45 × 8 m at 400 m, on runways over 2400 m), edge lines. Before a threshold: yellow chevrons 30 m apart. Taxi lines:
  yellow, 0.3 m, within 2 km. World scale Real adds the runway letters, wider taxi lines and the real runway width
  (world-scale.md §4.3).
- **Tyre rubber**: dark streaks in the main gears' tracks (1–6 m off the centreline) from ≈ 150 to 1100 m past each
  threshold.
- Every mark is box-filtered over the pixel's footprint along and across the runway, so it fades to its average far
  away instead of shimmering.
- **Taxi lines from the distance field** (`terrain.gdshader ab_taxi_line`, 2026-11-15): the mask's third channel holds
  the unsigned distance to the nearest path per 2 m texel (2.5 m in the 1998 art). Read bilinearly, that distance stays
  up to half a texel (1 m) above zero wherever the path runs between texel centres, so the 0.3 m line broke into dashes
  and blobs from a few metres away and vanished along the view (the user: "the yellow marks on taxi way show strange if
  even a bit far"). The shader rebuilds the signed distance in the pixel's 2 × 2 texels instead: of the seven sign
  patterns a straight line can cut a cell into, it takes the one whose plane fits the four texels and the four beside
  them best (those tell a line between the rows from one between the columns); on a straight path it is within 2 cm. The
  plane's gradient gives the line's footprint across it on screen, so the line keeps its width close up and fades to
  its share of the pixel farther out, also when it runs along the view (seen end-on, the footprint across the line is
  the pixel's narrow side). Where two paths meet in one cell the fit is approximate over a few metres.

**Cost** (M4 Pro, `tests/godot/_airbase_shot.gd` with SHOT_BENCH: `terrain_airbases` switched every 120 frames in one
window, median of 12 pairs; 1920 × 1080 at render scale 2.0 = 8.3 Mpx, Terrain close up on):

| View at Ramat David | on − off |
|---|---|
| Cockpit on the runway, take-off | +0.38 ms |
| External low pass at 40 m | +1.49 ms |
| 30 m over the threshold, looking down the runway (the most marking on screen) | +1.87 ms |

That is at most ≈ 0.22 ms per Mpx: ≈ 0.45 ms at 1920 × 1080. From 1500 m and above the base the cost is below the
noise (only the mask's rectangle runs the code; measured with the 6 km fade before 2026-11-14).

On the Linux laptop's Intel Iris Xe (1600 × 900, Modern IAF at Ramon, the same on − off bench, median of 12 pairs,
2026-11-14), the 28 km fade and the far coverage against the 16 km fade:

| View at Ramon | 16 km fade | 28 km fade, far coverage |
|---|---|---|
| 8 km out, 1,000 m up | +0.45 ms | +0.59 ms |
| 15 km out, 10,000 ft | +0.11 ms | +0.27 ms |
| Parked, in the cockpit | +1.76 ms | +1.77 ms |

**Shots** (local, `assets/converted/research/airbases/b_detailed/`, Original | Detailed side by side in `cmp_*.png`):
Ramat David, Tel Nof, Ramon and Damascus; take-off, roll (800 m), 300 m on final, 1500 m overhead, an external low pass;
noon and 22:00 (with Night lights = Detailed: the base's light set lines up with the runway edges).

## 8. Night vision (built: shared/terrain/night_vision.gdshader)

Preferences → Graphics → MORE → **Night vision = Goggles** (ours, docs/deviations.md §2). In flight, **Shift+N** puts
the goggles on and takes them off (`terrain_view.gd _toggle_goggles`). The original has no night vision. Modern IAF has
no such row: its Sufa and Barak carry goggles that Shift + N flips down and up (key record 255; the NVIS switch sets
their glare, §8.3; the helmet display goes dark while they are down; modern-iaf/docs/cockpit.md §5.5).

The goggles are a full-screen shader on canvas layer −1: over the 3D view and the cloud layer, under the cockpit,
HUD and MFDs. The pilot sees the outside through the goggles and the panel below them, so the panel keeps its own
night lighting. The tube depends on the mission's year (§8.1).

**Modern IAF's round field.** Its cockpit is 3D, inside the view, so the full-screen picture turned the panel green
too. For the Sufa and the Barak the shader draws the tubes' picture in a round field only (its `field` uniform, the
radius; 0, the default, keeps the whole view for the 1998 game and the F-35I's helmet): 40° across
(`iaf_avionics::nvg::FIELD_DEG`; the goggles' round view[^rash]), centred on the head's forward line, 12° above the
3D cockpit's eye line (`cockpit.gd VIEW_3D_LOOK_DOWN_DEG`). `terrain_view.gd _goggles_frame` sets it every frame from
the camera's focal length and projection centre, so the field is a true 40° cone at any zoom and turns with the head.
Per pixel the shader takes the angle between its ray and the field's axis: outside the radius it passes the screen
through (the naked eye's view: the panel in its own night lighting); inside, the steps below, with the gain from the
field's own mean (a screen mip of about the field's radius per texel, at its centre), the glare's veil toward the
field's bottom and its rim darkened over its outer fifth (by up to `vignette`; inferred). It is drawn in the pilot's
own view only (`IafGoggles.drawn`). The shader:

1. **Spectrum.** The image is one brightness, weighted by the tube's photocathode. A Gen III tube sees 500–900 nm,
   from blue-green into the near infrared[^nvd]: (0.6, 0.4, 0) for R, G, B, no blue. A Gen II tube sees more of the
   visible light: (0.45, 0.4, 0.15). The weights are inferred. Without blue the navy night sky stays a mid tone and
   the ground shows.
2. **Automatic gain control.** The shader works on the square root of the brightness, so the moonlit ground keeps
   its detail beside the brighter sky (inferred). The gain is set so the screen's mean (the screen texture's last
   mip) reaches 0.55, from ×1 up to the tube's top gain. A real tube raises its gain as the light falls[^rash].
   By day the gain stays at ×1, and the brightness control washes the picture out bright (§8.3).
3. **Sharpness.** The image is read from a blurred screen mip: none for the late Gen III, 0.7 for the early Gen III,
   1.2 for the Gen II. These follow the tubes' resolution against the late Gen III's 64 lp/mm: 36–51 lp/mm
   (×1.6 blur) and 28 lp/mm (×2.3)[^omni][^gen2].
4. **Halos.** Where a light is much brighter than the scene, mips 2–5 brighter than 0.9 after the gain add a disc
   around it, scaled by the tube's halo strength. Gen III tubes, with their ion-barrier film, show larger halos than
   Gen II ones[^nvd], and the halo shrank over the 1990s contracts (1.47 mm → 0.70 mm on the tube)[^omni].
   In Modern IAF (`lux` ≥ 0) the halo has the tube's own size and strength, whatever the gain: a disc 1.25 mm across on
   the tube (Omnibus IV[^omni]), which is 2.8° of the view with 18 mm showing 40° (`HALO_RAD`), over which each light
   spreads a fifth of itself times the tube's halo strength (`HALO_SHARE`, inferred). Only light above the scene's mean
   spreads, so the sky lays no veil over the HUD's posts. On final by night the runway shows between its lamps, with
   the moon and without. The night glow (§6) is off through the goggles and the F-35I's night camera: it spreads a base's
   lamps over the runway, and the gain lifts it up to eight times.
5. **Grain.** Noise per pixel, new every frame, grows with the square root of the gain: the darker the scene, the
   more sparkle[^rash]. Its strength follows the tube's signal-to-noise ratio (§8.1): about 4:1 for a Gen II, 16 to
   21 for a Gen III[^gen2][^omni]. Modern IAF (since 25 Nov 2026) takes the grain from the night's real light
   instead, the scene's lux (`terrain_view.gd scene_lux`, modern-iaf/docs/terrain.md §17.1; the shader's `lux`):
   `grain_k` at 0.01 lux (a quarter moon), × √(0.01 / lux) within 0.3 to 3 (inferred: photon noise): clean under a
   full moon, heavy on a moonless night. The F-35I's DAS video and the 1998 game keep the gain's rule.
6. **Phosphor.** The brightness saturates softly (1 − e^(−1.6 l)), tinted P43 green (0.42, 1.0, 0.36). Night-vision
   images are green because green is easiest to watch in the dark for long[^nvd]; the US military made P43 its
   standard[^phosphor]. The edge of the view darkens (by up to 70 %), as the goggles' 40° round view[^rash].
7. **The HUD.** The HUD's light is far stronger than the night outside, so with the goggles on the HUD draws in the
   brightest of the H key's greens (index 7, 0x00fc00); the player's level comes back when the goggles come off
   (inferred).

The 1998 game's goggles show in every view, also the external ones; Modern IAF's in the pilot's own view only. No
sensor or AI reads them (gameplay unchanged).

### 8.1 The tube by year and jet

The year is the mission's (`Settings.mission_year()`): an edited mission's own (mission-editor.md §12), else the
original's by its id (`mission_year.rs default_year`: 111–117 1967, 121–127 1973, 131–137 1982, the rest 1998).

| Year / jet | Tube | Grain | Blur (mip) | Halo | Top gain |
|---|---|---|---|---|---|
| before 1972 | none: Shift+N shows "no night-vision goggles in <year>" | — | — | — | — |
| 1972–1981, and the MiG-23 / MiG-29 from 1972 | Gen II (AN/PVS-5, US Army from 1972[^pvs5]) | 0.29 | 1.2 | 0.25 | ×5 |
| 1982–1995 | early Gen III (ANVIS-6, Omnibus I–III, 1982–1990[^omni]) | 0.07 | 0.7 | 0.6 | ×8 |
| 1996 on, and the F-35I in any year | late Gen III (ANVIS-9, Omnibus IV, 1996[^omni]) | 0.047 | 0 | 0.4 | ×8 |

- Grain: the noise's strength at ×2 gain, from the tube's signal-to-noise ratio (inferred: σ ≈ 1 / SNR, scaled so the
  early Gen III's 16 gives 0.07). Top gain: the Gen II's lower, as its system gain was about 800 against about 2,000
  for ANVIS[^gain] (×8 × √(800 / 2000) ≈ ×5, inferred).
- The table gives the best tube that existed in the year. When IAF fighter pilots began to fly with goggles is open
  (§8.2), so the year picks the tube, not whether the squadron had one.
- The MiGs: the Soviet standard aviation goggle was the ONV-1[^onv1]; a forum post calls it a Gen II, with trials on
  the MiG-29 in the late 1980s and operational use only in the 1990s[^dcs]. No source shows MiG-23 goggles. Here the
  MiGs get a Gen II at most (inferred).
- The F-35I: the F-35 has no goggles. Its helmet shows a night camera's picture (ISIE-10, then ISIE-11, whose
  acuity comes close to the 20/20 of goggles), and the alternative goggle helmet was dropped in 2013[^f35][^f35alt].
  Here it is drawn as the late Gen III (inferred); its camera's own look (latency, colour) is open. In Modern IAF its
  helmet also shows the DAS's video (Alt + F7 steps the night camera, the DAS and off), an
  infrared picture (§8.4, docs/f35i.md §4.3).
- Not modelled: the P20 phosphor's long afterglow (55 ms) on the Gen II and early Gen III tubes[^phosphor], and the
  autogating of late-1990s tubes[^autogate].

### 8.2 Goggles in the IAF (research, open)

- **Helicopters first.** The IAF's goggle, the "Zhurnal", sits in front of the helmet's visor with its battery on the
  helmet's back; it has served in the helicopter squadrons since the early 1980s[^zhurnal]. Its model and maker are
  open.
- **Fighters.** No source dates the first IAF fighter flights with goggles or names their goggle. The first IAF jet
  with a sourced goggle-compatible cockpit is the F-15I (delivered from 1998)[^f15i]. For comparison, the USAF began
  making its Block 40 F-16s goggle-compatible in 1996[^f16nvg]. Open: the Netz / Barak, Kurnass 2000 and Kfir.
- **Night attack in 1982** used laser-guided bombs; no source mentions goggles[^bekaa].

### 8.3 Cockpit glare and bright light

- **Cockpit lighting.** One cockpit light that does not suit goggles is enough to degrade the picture[^dtic]. Where
  the jet's lighting does not suit them (`terrain_view.gd goggles_lit`), the shader's `glare` (0.15) adds to the
  mean, which lowers the gain, and veils the picture toward the panel below (from 30 % of the height down). Suited:
  the F-15 and F-16 from 1996 (inferred from the USAF's F-16 retrofit[^f16nvg] and the F-15I[^f15i]) and the F-35I
  (its helmet camera). Every other jet and year glares. Modern IAF's F-16s: the lighting panel's NVIS / NORMAL switch
  decides instead, none at NVIS, 0.15 at NORMAL (`iaf_avionics::nvg::Goggles::glare`, set every frame while the
  goggles are down); at NVIS their cockpit is also lit NVIS Green A, the standard's colour for goggle-compatible
  primary and secondary lighting (u' 0.088, v' 0.543)[^ms3009] (modern-iaf/docs/cockpit.md §5.5). The original itself
  lights the F-4E's night cockpit red, the colour a Gen III tube sees best.
- **Bright light.** A tube's automatic brightness control holds the screen's brightness about constant as the scene
  grows brighter, and in a bright field the picture loses much of its resolution[^abc]. So by day the goggles show
  a bright, soft, low-contrast green, not a dark one: the picture blends toward 0.8 + 0.2 × a blurred copy of itself
  (screen mip 3), by up to 60 % (`protect`). In Modern IAF the scene's lux sets how much (`scene_lux`, the same value
  as the grain's): none at 10 lux (deep in civil twilight), all at 400 lux (sunset) and above, smooth on the log of
  the lux. The 1998 game, which has no scene lux, uses the view's light (linear, through the tube's weights): none at
  0.35, all at 0.6, so a close blast filling the view washes it out too. The picture comes back as soon as the light
  goes (no hold time). The limits are inferred.
  Until 25 Nov 2026 the picture darkened here instead, down to 10 %, after Gray Zone Warfare's goggles that shut
  down in bright light[^gzw]; the user found the dark day picture wrong (Approvals A87: "if you use googles on day
  it should be bright, not dark") and the real tube keeps its brightness, so it was dropped.

**Shots**: `tests/godot/_night_shot.gd` with `NIGHT_VISION=1`; the pilot guides' `night` / `night_nvg` pictures
(their "Night vision" section). In mission 214 (01:00, Detailed night lights) the goggles show the hills, the
ground's texture and the AI jet ahead, which are black without them. Cost: 68.5 against 71.4 fps at 1920×1080 on this
Iris Xe laptop, measured while another render ran (to measure again on an idle machine). Modern IAF's round field:
`modern-iaf/tests/_nvg_shot.gd` (the Sufa and the Barak over Beersheba and on Hatzerim's approach). Its cost, the root
viewport's GPU time with the goggles down against up, three pairs per jet in turn: +1.8 ms on average (0 to 2.6 ms) on
a 35 to 37 ms frame, every graphics option on, 1920×994, this Iris Xe laptop, 19 Nov 2026; none while they are up.

### 8.4 Infrared pictures (Modern IAF)

The infrared pictures show heat, the same with and without light: the targeting pods' FLIR (WHOT, BHOT), the
navigation pods' picture on the HUD, and the F-35I's DAS on its display and in the helmet. The pod's television and
the 1998 game's pages show the lit scene.

**How they are drawn.** The sun, the moon, the stars, every lamp and flash, the flat clouds and the rain are on a
render layer of their own, "visible light" (`night_lights.gd` `LAYER`, bit 19). Every camera has it but the infrared
ones (`terrain_view.gd` `_sensor_look`). The surfaces' shaders see that the camera lacks the layer
(`shared/terrain/heat.gdshaderinc`) and give their heat before sunrise (red) and at midday (green) in place of their
colour. The video's pass (`shared/cockpit/ir_heat.gdshaderinc`) blends the two by the hour (`time_of_day.gd`
`heat_day`). What has no heat of its own (vehicles, aircraft, the air bases' buildings, flames) keeps its
colour, and the pass shows it warm, the brighter the hotter. Smoke is a faint veil and a bomb's thrown earth a thicker
one (`gpu_fx.gd`; the shares are inferred), so what burns under them shows; a wreck and a crater have their own heat
([../modern-iaf/docs/weapons.md](../modern-iaf/docs/weapons.md) §2.1). The sky is black overhead and has the air's heat at the
horizon (`shared/terrain/ir_sky.gdshader`). The ground fades into that same heat from 10 to 90 km. This hides the far
edge of the terrain's data in most of the theatre; near its rim (south of Eilat) the ground ends nearer, and meets the
same even heat. In clear air water 70 km away still shows faintly (the Dead Sea from the Negev). FXAA softens the
one-pixel steps of far edges, such as a coast. The helmet's and the HUD's pictures
have a camera of their own at the view's place and projection (`_update_ir_view`), at half the view's pixels. The
helmet's picture lies behind the cockpit, as the cameras look out of the jet, and the main camera draws the cockpit
alone.

| Surface | Night | Day | Source |
|---|---|---|---|
| Water | warm | cold | changes least: warmer than the land by night, colder by day[^ir-humboldt] |
| Asphalt, paved ground | warm | hot | stands out warm before dawn[^ir-atlanta]; the hottest by day, with the roofs[^ir-telaviv] |
| Roofs | cold | hot | by day[^ir-telaviv]; by night inferred: open to the cold sky |
| Walls | warm | middling, cooler away from the sun | the warmest by night, with the trees[^ir-telaviv] |
| Trees, crops | warm | cool | warmer than their surroundings by night, cooler by day[^ir-humboldt] |
| Dry soil, rock | coldest | hot, most toward the sun | heats and cools most; the relief shows by day[^ir-humboldt] |
| The rain's cloud deck from above | cold | cold | cooler than the ground[^ir-humboldt] |
| Clear sky | coldest | coldest | sends little in the 8 to 14 µm band, and steadily more away from the zenith, as the path through the air grows[^ir-sky] |

- **Dawn and dusk.** The land's and the water's heat cross about sunrise and sunset[^ir-humboldt]; over Tel Aviv
  things are hardest to tell apart from 9 to 10 in the morning and from 5 to 8 in the evening[^ir-telaviv]. So
  `heat_day` rises from 06:30 to 12:00 and falls from 15:00 to 21:00, local solar time, all year (the hours are
  inferred from these). The pass raises the contrast between them, as a camera's automatic gain does (inferred).
- **Roads.** A US Air Force photo of an F-15E's navigation pod picture on its HUD shows the roads bright, the bushes
  dark and the sky darker than the ground[^ir-lantirn]. Its hour is not given.
- **Single clouds** (with Clouds Volumetric) hide what lies behind them: cold (the table's cloud deck), in the same
  places as in the window. `clouds_ir.gdshader` draws them in each infrared picture, in one full-screen pass at the
  picture's own pixels: the same shape noise, wind, coverage and heights as `clouds_march.glsl`, their edges eroded by
  one amount for the detail noise, so smooth where the window's are ragged. A heat picture needs only how much of the ground a cloud lets
  through, so the pass has no light, no random start and no earlier frames to blend, and a small picture stays free of
  dots. The steps are finer when the pod zooms in; the clouds fade out over the ground's haze. In the rain the deck's
  floor (`deck_floor.gdshader`) hides the ground from above. The 1998 flat layer (Clouds Original), 7 km up, is not
  drawn, and the pod's television sees through the clouds.
  A limit: flames, smoke and missile trails show through a cloud in the infrared pictures. They draw after the clouds,
  and fading them by the cloud before each would need the clouds' march in every effect's shader; the window's effects
  read its cloud image instead, which these pictures do not have.
  Tried and dropped on 22 Dec 2026: the window's own cloud pass per sensor camera (`volumetric_clouds.gd` `attach`)
  with the clouds' heat. It cost 0.5 to 1.4 ms for most of the pod's pictures, and thin cloud showed as a dot pattern
  at the pod's 171 pixels.
- **Water** (`terrain.gdshader`) is what the water shading or the photo's blue shows as water, and ground that is dead
  level in the height data, whatever its colour: GLO-30 edits every water body to one flat height
  (modern-iaf/docs/terrain.md §18.6). The photo's sea is near black off Eilat and the brine in the Dead Sea's
  southern pans brown. Pale level ground (a salt flat, a dike) stays land, and so does what `terraintype.dat` calls
  land near the camera (in full to 6 km or more, none past 12 km), with Water on. Counted on the 64 m nodes on 23 Dec 2026, water beyond those 12 km that this
  rule takes as land: the Gulf of Eilat 1.5 % (6.2 % by colour alone), the pans 14 % (31 %; most of it dikes and
  shores), the Dead Sea with its pans 4.9 % (10 %), the Sea of Galilee 2.7 % (2.8 %), Gaza's and Lebanon's coasts
  under 0.2 %.
  The rule runs per vertex, for an infrared camera only, on the slopes `vertex()` already has. Tried and dropped the
  same day: in `fragment()` it cost the main view 3 to 5 ms, though that view never uses it; with height reads of its
  own per vertex, the pod's picture 0.1 to 0.3 ms.
  The far nodes' vertices are 256 m to 2 km apart, so there the water's edge spreads over the shore (estimated at 1 %
  of the land around the Dead Sea; not visible in the pictures from 16 to 70 km).
- **Known water.** The surface types' water (`terraintype.dat`: OpenStreetMap's lakes and reservoirs, the sea) around
  the camera, 128 m a texel over 196 km (`render_options.gd` `_update_ir_water`), settles two cases the rules above
  cannot. A known lake or pond is water whatever its colour and slope, except where the photo shows
  a dry shore, pale or reddish (Al-Wehda's reservoir is green and slopes in the height data; Qaraoun's outline is the
  full lake, the photo's is lower); the Dead Sea and its pans keep the rules above, which know their dikes. And the
  photo's blue at or below sea level is water only on or within about 500 m of large known water: 394 km² of land in the Jordan valley and beside the Dead Sea has
  that blue (counted at 64 m, 23 Dec 2026). A lake's edge follows the surface types' cells, so a narrow arm looks square
  from near. Outside the 196 km, or without the file, the photo's blue alone decides. The raster is made on
  the CPU in 256 tiles, one a frame, each time the camera has moved 8 km: 0.4 to 0.5 ms a tile (at most 1.1), then
  about 1.3 ms once for its smaller sizes. For the first infrared picture of a flight, after a change of the
  graphics options and after a jump of 49 km or more, it takes eight tiles a frame (about 4 ms) for 32 frames, and until then the photo's blue decides.
- **Street lights** are not drawn: a lamp's heat is far smaller than a pixel (inferred).
- **Inferred:** every heat value; which ground is soil, crop or paved, taken from the aerial photo's colour; the
  warmth of vehicles and aircraft, engine running or not; the haze (10 to 90 km; nearer
  in thick weather, by 0.12 of the visible haze, as infrared light passes haze better); how fast the sky cools above
  the horizon; the F-15I's raster stronger by night than by day (`nav_pod.gd` `RAAM_STRENGTH`).

**Cost**, GPU time a frame, 1920×1080, every graphics option on, the Linux laptop's Iris Xe, 23 Dec 2026
(`modern-iaf/tests/_ir_shot.gd`; before: the same picture made from the lit scene):

| Picture | Before | Now |
|---|---|---|
| The pod's video | 2.4 to 5.0 ms | 0.5 to 1.8 ms |
| The DAS format | 4.0 to 5.1 ms | 2.3 to 2.6 ms |
| The navigation pod on the HUD | in the main view | 1.0 to 1.4 ms more |
| The DAS in the helmet | 34 to 36 ms, the whole view | 12 to 14 ms, the whole view: the main camera draws only the cockpit |

Measured apart on the same laptop and settings, 23 Dec 2026 (each switched on and off in turns in one flight, the
picture frozen; medians, the spread in brackets):

| Added by | The pod's video | The DAS format | The navigation pod on the HUD | The DAS in the helmet | The main view |
|---|---|---|---|---|---|
| The single clouds | 0.2 to 0.35 ms (0.2 to 0.45) | 0.15 to 0.25 ms (0.1 to 0.4) | 0.55 to 0.7 ms (0.35 to 0.9) | 1.0 to 1.5 ms (0.75 to 1.6) | none |
| The known water | under 0.05 ms | as the pod's (inferred) | as the pod's (inferred) | as the pod's a pixel (inferred) | −1.5 to 0.1 ms: none measurable (−2.9 to 2.2) |

## 9. Model detail (built: shared/util/model_detail.gd, model_detail.gdshaderinc)

Preferences → Graphics → MORE → **Model detail = ambientCG** (ours, docs/deviations.md §2) gives the original models
a fine surface up close: the stores read as painted metal, the jets as worn paint, the vehicles as weathered steel,
the buildings as cast concrete and the tyres as rubber. Each model keeps its own texture, colours and markings; the
detail only adds a normal map, a roughness map and a brightness variation (chips, scratches, stains) on top. Original draws the models as
the 1998 textures alone.

**The materials** are four CC0 PBR materials from ambientCG[^ambientcg], pinned with their zips' SHA-256 in
`crates/iaf-tools/src/thirdparty.rs` (`MODEL_DETAIL`, the list `model`):

| class | ambientCG material | used for |
|---|---|---|
| painted | PaintedMetal002[^acg-pm002] | stores, jets |
| worn | Metal016[^acg-m016] | ground vehicles, ships, the hangar shell, metal structures |
| concrete | Concrete029[^acg-c029] | shelters, bunkers, buildings |
| rubber | Rubber004[^acg-r004] | tyres |

**Setup**: the same optional `textures` step as Ground textures (§1.4, docs/setup.md; CLI `iaf-textures`) fetches
them. Each material's `nr.bc3` (1024², DXT5 with every mip level) carries what Model detail reads: R roughness, G
normal Y, B the colour map's brightness about its mean (0.5 = the mean, ±2 σ spans 0..1), A normal X (OpenGL
normals). `model.json` lists them in the classes' order (`model_detail.gd MATERIALS`). Offline, the step is skipped,
the row stays greyed out ("Not downloaded", not clickable), a saved ambientCG loads as Original and the switch has no
effect. The uninstall keeps the downloads unless asked (docs/setup.md).

**Loading, without hitches**:

- The packs load off the main thread: the front end starts reading them while the mission's screens (TSD, briefing,
  Arming) are open, the flight scene again at its start for a flight started otherwise (`preload_packs`). Setup
  stored them compressed with their mips, so the game only reads and uploads them: 1.3 MiB per pack, 5.3 MiB of video
  memory for all four. The mean roughness comes from the 1×1 mip.
- One shader with uniforms (a variant per cull mode: two in all, as only a few original materials are two-sided). The
  tyres are a uniform, not a variant.
- Behind the loading screen, the flight scene draws every class once, too small to see, in front of each camera
  (`warm_up`), so the GPU pipelines are built before the first model shows.
- One material per original material and class, shared by every parse of the file (`Gltf.open` tags each material with
  its file and index), so ten jets of a type, and a store released from a pylon, use the materials already made.
  Placing a model creates no texture and, after the first of its type, no material.

**Which surfaces take which class** (from the original data; `model_class` and `detail_material`):

| original data | class |
|---|---|
| a model under `converted/objects/weapons` (bombs, missiles, drop tanks, pods) | painted, 0.8 m per repeat |
| `converted/planes`, `objects/controllableplanes`, `objects/noncontrollableplanes` (every original jet, helicopter, transport) | painted, 1.2 m per repeat |
| a jet's gear legs (meshes under the LdgL / LdgR / LdgF / LdGr frames; docs/part-animation.md) | painted, and rubber where the texel is dark (brightness below 0.16): the tyres |
| `objects/groundforces`, `objects/seaforces` | worn, 1.5 m per repeat |
| `objects/stationary` | concrete, 3 m per repeat |
| stationary `hgrsk1` (hangar shell), `cntnr` (containers), `antenas`, `ftank`, `hvtgpl`, `wtrtwr`, `radum` | worn. A corrugated-sheet material was tried on the hangar shell: mapped triplanar it crossed the corrugation its own texture paints and ribbed its brick wall |
| stationary `tent10`, `crater`; any `*_ul*` model (the airbases' flat surface pieces, the ground's) | none |
| a blended material (glass: canopies, cockpit windows, building windows; rotor and propeller discs; clouds) | none |
| the pilots (meshes under the pilot / pilotB frames) | none |
| an unshaded or glowing material, or any model at OBJECT DETAIL 1 (point-sampled textures) | none |
| our own models (the detailed F-16D and stores, the F-35I) | none: they carry their own maps |

**The shader** maps the pack triplanar in the model's frame, scaled to world metres by the model's own scale, so the
detail sticks to the model as it moves and keeps its real size at either World scale. The detail normal is blended
onto the model's normal (UDN blend); the roughness is the class's mean plus part of the pack's variation; the
brightness is multiplied by 1 ± the class's strength at ±2 σ of the material's own brightness, so the hue stays and the
mean brightness is unchanged.

| class | metres per repeat | normal strength | brightness | roughness mean |
|---|---|---|---|---|
| store | 0.8 | 1.6 | ±45 % | 0.42 |
| aircraft | 1.2 | 1.3 | ±35 % | 0.48 |
| vehicle | 1.5 | 1.6 | ±45 % | 0.62 |
| concrete | 3.0 | 1.5 | ±40 % | 0.9 |
| rubber (tyres) | 0.25 | 1.5 | ±60 % | 0.92 |

The first strengths (normal 0.55–1.0, brightness ±10–20 %, jets at 2 m per repeat) showed no difference at the
pylons or on the ramp; with these the chips and scratches of PaintedMetal002 read on the stores and the jets' skin from
a few metres, and the grime on the vehicles. The detail fades out between 40 and 120 m from the camera and is not sampled
beyond, so far models draw exactly as before and nothing shimmers. Code that reads a model's texture (the shatter
pieces, the re-lettered taxi signs) asks `ModelDetail.base_material` for the original material.

**Cost, with Ground textures** (Iris Xe, TigerLake GT2, 2560 × 1440, Linux, X11 with immediate present, vsync off, an
idle GPU; `tests/godot/_ground_tex_bench.gd` with `GT_PRELOAD=1`, mission 311 in the F-16, 2026-10-22; average fps,
two or three runs each, the first cold run left out):

| measurement | both Original | Model detail | Ground textures | both ambientCG |
|---|---|---|---|---|
| lineup on Ramat David's runway 27, cockpit, first 30 s | 59.3 fps | 59.3–60.0 fps | 54.7–55.0 fps | 54.9–55.7 fps (−7 %) |
| the same, external view of the jet and its stores, 15 s | 53.0–53.1 fps | 53.1 fps | 48.9–49.1 fps | 48.8–49.6 fps (−7 %) |
| 300 m above the Halutza sands, 35° down (`--at 307000 446000 520 0 -35 --freeze`) | 53.5–53.9 fps | 53.4–53.5 fps | 51.9–53.3 fps | 51.8–53.3 fps (−1 to −3 %) |
| worst frame, first 30 s on the runway | 61.8 ms | 60.8–61.3 ms | 61.2–62.8 ms | 60.8–61.8 ms |
| mission start (scene change to the first flying frame) | 43.7–45.3 s | 44.1–45.4 s | 47.5–48.8 s | 47.2–49.4 s |
| upload at the flight's start, after the preload | 0 | 0 | 5.7–6.7 ms | 4.4–6.5 ms |

Model detail costs nothing measurable in these views; its own busy view (four more jets, a tank column, a shelter, a
hangar; `_model_detail_shot.gd SHOT_BENCH=1`, measured before the strength change, which adds no samples) cost 1.6 %
(GPU +0.47 ms). The worst frame of the first 30 s is the same with either switch. The start takes ≈ 3 s longer with
Ground textures; where that time goes is open (the textures' upload is 6 ms).

Video memory added: 5.3 MiB (the packs). Far models cost nothing: past 120 m the shader samples no detail.

**Shots**: `_model_detail_shot.gd` saves each view twice, Original and ambientCG, from the same camera: the Kfir and
an F-4 on the ramp, the Kfir's pylons (Mk-82s, a drop tank), its wheels, a tank and truck column, a hardened shelter, a
hangar. On Linux, run it on X11 with `MESA_VK_WSI_PRESENT_MODE=immediate` (`DISPLAY=:0 … --display-driver x11`): a
Wayland window covered by other windows is drawn once a second.


## 10. Rain (built: shared/terrain/weather.gd)

Preferences → Graphics → MORE → **Rain = Off / Light / Heavy** (ours, docs/deviations.md §2). The original has no
weather, so the default is Off, which makes no node and changes nothing. The choice is saved (`Settings.rain`,
settings.cfg); it takes effect at once, also from the in-flight Preferences.

A mission can carry a weather of its own: **Clear / Light rain / Heavy rain / Random**, set in the mission editor's
Mission tab (mission-editor.md §3) or in Mission Creator Better (front-end.md §19.4), stored as misc `weather`
(formats/mis.md). The level drawn (`Weather.level()`):

| Rain switch | mission without weather (every original) | mission with Clear | Light rain | Heavy rain |
|---|---|---|---|---|
| Off | dry | dry | dry | dry |
| Light | light | dry | light | heavy |
| Heavy | heavy | dry | light | heavy |

- **Off** never rains, whatever the mission says: it is the performance escape.
- **Light / Heavy** is the level for the missions without a weather of their own; a mission's own weather wins.
- **Mission** (Modern IAF's own value, fixed by its profile: the sim has no Rain switch) rains only in a mission with a
  weather of its own (its readable mission's `weather`, modern-iaf/docs/data-formats.md §5); every other flies dry.
- **Random** picks Clear, Light or Heavy rain once per flight, when the mission's files are read
  (`MissionRuntime.mission_files` → `Settings.mission_weather`, into `Settings.flight_weather`); the flight's end
  clears it (`Settings.clear_runway_wind`), so the next flight picks again.
- The weather changes only what is drawn: the flight model, the AI's sight and the braking stay the same.

`terrain_view.gd apply_render_options()` calls `Weather.apply_env` and, while it rains, makes the `Weather` node; its
`update` runs each frame with the camera.

| part | Light | Heavy | how |
|---|---|---|---|
| Falling rain | 6,000 drops | 9,000 drops | `rain.gdshader`: one MultiMesh quad per drop, placed in the vertex shader (below) |
| Drops on the canopy | 35 % of the cells | 70 % of the cells | `canopy_drops.gdshader`, cockpit views only (below) |
| Visibility (fog density) | 0.0002: about 15 km | 0.0005: about 6 km | `apply_env`; the scene's own is 0.00003 (about 100 km) |
| Overcast (`fog_sky_affect`) | 0.6 | 0.9 | the fog covers that share of the sky, so the sky turns the fog's grey |
| Sun | 50 % | 25 % | the sun's energy, under the overcast |
| Wet ground (`rain_wet`) | 0.6 | 1.0 | the global shader parameter read by `terrain.gdshader` and `model_detail.gdshaderinc` |

Visibility is given as the distance where the fog leaves 5 % contrast, 3 / density (Godot's exponential fog). The
levels are our choice (inferred): light rain keeps the far hills, heavy rain hides the ground beyond a few km while the
HUD, radar and TSD work as before.

**The environment** changes in two functions of `weather.gd`: `apply_env(env, sun)`, called after `RenderOptions.apply` and
after each change of the sky, and `blend()`, each frame by the camera's place in the deck (§10.1): the fog's density and its share of the sky; the distance haze from the fog's colour
instead of the sky's (`fog_aerial_perspective` 0, as the Atmospheric sky's blue haze looks wrong under an overcast);
the ambient light from the overcast's grey (`Weather.OVERCAST`, the sky's share of the ambient 0; the time of day
keeps its energy); the sun's energy; `rain_wet`; the wet ground's specular `rain_spec` (0.3 under either sky: the
Atmospheric sky turns grey in the rain, so its reflections do too; 0.12 under it until that sky greyed, 2026-10-28). Off puts the scene's own values back. The
fog colour of the time of day (§4) is greyed toward its own brightness (`Weather.fog_tint`), by the overcast's share,
and so is the Original sky's zenith colour, so its reflections are the overcast's grey. The Atmospheric sky turns
grey by the same share (its `overcast` uniform, set by `RenderOptions.update_view`, §1.2).

**Falling rain.** Each drop has a fixed seed spot in a 40 m cube. The cube wraps around a point 14 m ahead of the
camera, so a drop stays at its place in the world while the camera flies through it, and the drops never run out. The
drops fall at 7 m/s (about a 2 mm drop's terminal speed[^gunn]) plus the wind (Better physics `wind`). Each is drawn as
the streak it sweeps in 40 ms (what the eye blurs) at its speed seen from the camera, at most 1 m long: short and
falling on the ground, rushing out from the flight path's point across the view at 300+ kt, seen through the canopy in
the cockpit views. A streak is 6 mm wide (the drop's blur) and at least two pixels, fainter when it would be thinner;
drops closer than 4–8 m (the canopy, the nose) and near the cube's edge fade out, and a drop not drawn collapses to a
point so it costs no fill. The streaks take the fog's colour at half its brightness: lighter than the wet ground,
darker than the sky. With TAA or FSR 2 (§1.7) the fast streaks at speed are much fainter: the temporal
resolve averages them out (open). The seed spots come from an integer (PCG) hash of the drop's index. The CPU sets five uniforms a
frame.

**Drops on the canopy** (cockpit views: cockpit, HUD only, free look, padlock). A canvas layer under the cockpit
(layer −1, as the cloud layer's whiteout) draws them, so they show through the cockpit's window only and the HUD stays
on top. Each drop is a small lens: it shows the scene within three radii around it, upside down, with a darker rim
(most at its lower side) and a small highlight. Two sizes of drops in grid cells, one at most per cell, land, stay a
few seconds and dry. The airflow (the camera's speed through the air) drives them up the glass, each column of cells
at its own pace, from 12 m/s on; they stretch into thin streaks and dry fast as the speed grows (fully at 80 m/s), so
at 400 kt only short runs show. At rest they slide down slowly.

**Wet ground** (`terrain.gdshader wet_ground`, a block at the end of the fragment shader): water in the pores darkens
the ground (to 75 %, grey ground such as pavement and rock to 60 %[^lekner]); its film lowers the roughness (to 0.8,
grey ground 0.65) and sets the specular to `rain_spec`. On the Detailed airbases' flat pavement (§7) within 800 m, the
low spots of the detail noise hold puddles a few metres across: flat, roughness 0.3, darker than the pavement around
them (by up to 30 %), with a dim reflection of the grey sky. Without Detailed airbases the
shader does not know the pavement, so there are no puddles. Water surfaces stay as they are. Models with Model detail
(§9) get a wet film up close (darker by 15 %, roughness × 0.45).

**Sound**: none. The install holds no rain or airflow sample (`wind1`–`wind5` are radio messages, docs/sound.md §1).

**Humidity hook**: `Weather.humidity(alt_m)` gives the air's relative humidity for the condensation of `vapour_fx.gd`
(§6): without rain, that file's own assumption (humid below 1.5 km, dry above 6 km); in the rain, saturated up to the deck's top
(§10.1), drying over 3 km above it. `vapour_fx.gd` does not read it yet.

**Loading**: the node and its shaders are made in `apply_render_options`, behind the loading screen, and draw there
once, so the pipelines are built before the flight shows. The canopy layer reads the screen (a copy of the 3D view
each frame while it shows).

**Cost** (Iris Xe, TigerLake GT2, 2560 × 1440, Linux, X11 with immediate present, vsync off, the other settings at
their defaults; `_rain_shot.gd RAIN_BENCH=15`, mission 311 in the F-16, the flight model stopped and the jet moved;
2026-10-26; average frame time of two runs each):

| pose | Off | Light | Heavy |
|---|---|---|---|
| lineup on Ramat David's runway, cockpit | 8.0–8.5 ms (118–126 fps) | 8.9 ms (112 fps, −8 %) | 8.9 ms (112 fps, −8 %) |
| 300 m over the Halutza sands at 200 m/s, cockpit | 10.9 ms (92 fps) | 11.6 ms (87 fps, −6 %) | 11.7–11.8 ms (85 fps, −8 %) |
| the same, chase view | 6.9 ms (145 fps) | 6.9 ms | 6.9 ms |

The chase view stays at a 145 fps ceiling in all three (open: likely the display's 144 Hz), so it shows no cost. The
canopy drops take about 0.5 ms of the cockpit's cost (a copy of the screen and the drop shader), the same at both
levels; the rest is the streaks' fill. No new frame spikes: the worst frames are the same with and without rain.

**Tried and dropped** (2026-10-26):

- Streaks up to the full 25–40 ms of travel at speed (5–8 m) cost 4 ms at 200 m/s; the 1 m cap and the near cut
  (4–8 m) brought Heavy to 0.9 ms.
- 12,000 and 16,000 drops for Heavy: 11–14 % at speed with two-pixel streaks; 9,000 keeps it under 10 % and still
  reads as heavy rain.
- One-pixel streaks, lightened: they vanished against the grey overcast; two pixels at half the fog's brightness show
  against both the sky and the ground.
- A `sin()` hash of the drop's index: past a few thousand drops it put drops on the same spot, drawn as one long line
  from the top of the view to the horizon.
- Drops not drawn moved out of the view (a clip position past the corner) instead of collapsed: where one vertex
  stayed, a thin triangle reached to the corner.
- Wet ground reflecting the sky (specular 0.3, roughness 0.55) and mirror puddles (roughness 0.05–0.2): under the
  Atmospheric sky the runway turned deep blue with white puddles.

**Shots**: `tests/godot/_rain_shot.gd` saves, per level, the cockpit on the runway, the chase view and the runway
close from 2 m there, the cockpit and the chase view at 400 kt 150 m over the Halutza sands; `RAIN_BEST=1` with every
graphics option at its best. `RAIN_BENCH=secs` measures the frame rate instead.

### 10.1 The cloud deck

The rain falls from a cloud deck with a base and a top. Its heights stand on the ground under the camera, eased over
60 s (`Weather.track_ground`, `GROUND_TAU`), so the deck rises over a plateau and does not jump at each hill:

| level | cloud | base | top | sources |
|---|---|---|---|---|
| Light | stratocumulus or a thin nimbostratus | 800 m | 3000 m | stratocumulus 500–2000 m, "generally only light rain"[^sc]; the top above the Hermon (2814 m), inferred |
| Heavy | a deep nimbostratus | 450 m | 5500 m | nimbostratus 500–5500 m, continuous rain, heavy from its depth[^ns]; "thick enough throughout to blot out the Sun"[^wmo] |

The camera's place in the deck sets the look (`Weather.update` → `blend()`), smooth with altitude:

| where | fog | sky (`fog_sky_affect`) | sun | rain | what shows |
|---|---|---|---|---|---|
| below the base | the level's (15 km / 6 km) | the level's (0.6 / 0.9) | the level's | falling, canopy drops | §10's overcast |
| inside | 0.02 (150 m) | 1 (all fog) | 10 % | none | grey fog, no view |
| above the top | the dry scene's (§1.2's haze by altitude) | the dry scene's | full | none | a clear sky, the deck below to the horizon |

- The base blends over ± 150 m (`EDGE`), the top over ± 300 m (`EDGE_TOP`; the fog thins 700× there). The fog's
  density blends on a log scale, so the visibility changes evenly: at most ×1.6 per 25 m of climb (test_rain.gd).
- The overcast's share (`Weather.grey()`) greys the fog colour, the Original sky's zenith, the Atmospheric sky
  (`overcast`, in 0.05 steps, as each change re-renders the sky's radiance) and hides the 1998 cloud layer
  (`CloudLayer.set_fade`): its 7000 m layer does not show through an overcast. Above the deck it is 0.
- The ambient keeps the sky as its source: its sky share is 0 under the deck (the overcast's grey alone) and the dry
  share above it. The Atmospheric sky's bounce colour is kept for above the deck while it rains
  (`Weather.set_dry_ambient`).
- No rain falls above the base: the drops and the canopy drops thin out over the base's blend.
- **The floor** (Clouds Original, every tier): a flat opaque square 400 km wide at the deck's top under the camera,
  seen from above only (`deck_floor.gdshader`). It hides the ground under the deck. Its lumps are the original's
  overcast cloud texture (Cloud256_5; Modern IAF, without the 1998 art: seamless simplex noise of 256 texels with
  Cloud256_5's alpha spread, mean 0.73 and sd 0.135, `Weather.own_floor`) read at 9 km, 2.2 km and 600 m, never finer than its mip level 2 (§2): the
  9 km scale as broad swells; the two smaller folded about the art's mean alpha (0.73) into cells, rounded lumps with
  soft troughs along the mean's contours, as stratocumulus tops seen from above. The art's alpha has 16 levels (flat
  terraces with steps between them), so it is read as the 1998 layer's smoothing does (four bilinear taps half a
  texel apart) at level 3.5 for the cells and 4.5 for the slopes, where the terraces have blurred into slopes. The
  slopes (0.1 × the 600 m scale's relief) and a darker, bluer albedo in the troughs (0.78–0.86) shade it by the
  scene's sun (wrapped: much of the light scatters back whatever the slope, × 1.5 against a white Lambert surface) and
  ambient: from straight above at noon soft grey lumps, toward the sun their sunward sides lit. The time of day lights
  it and the fog fades it into the horizon, with the lumps to the horizon. It drifts with the wind. Cost: one opaque
  quad with 48 texture reads a pixel, drawn only above the deck.
- With Clouds Volumetric the raymarched deck (§2.1) shows its own top, and its base and lumps show from below too.
  The floor then lies at the deck's base under it (above the deck only): it hides the ground the deck covers, so the
  terrain under it costs nothing (−13 ms on the Iris Xe, §2.2).

Tried and dropped (2026-10-30): the top blended over ± 150 m like the base: the fog thinned ×2.25 per 25 m, a
visible jump when climbing out; a floor lit by plain Lambert (albedo 0.92): a dull grey sheet under the AgX
tonemapper, its lumps (9 km and 5 km scales only) not visible from a few hundred metres above.

Tried and dropped (2026-10-30, the floor's cells): the cells folded 4× from the art at its mip level 2.5 with the
slopes from the same reads: the alpha's 16-level terraces turned into flat grey blotches with hard edges, like
camouflage; the slopes at 0.2× relief with a 0.35 wrap and troughs at 0.58 albedo: dark grey patches over half the
floor.

## 11. Floating origin (built: shared/terrain/terrain_view.gd `_rebase`, both games)

Godot draws in 32-bit floats. The scene's coordinates are metres about the flight's start (`terrain.world_origin`), so
far from the start a position rounds to a coarse step: 2 mm 17 km out, 7.8 mm 100 km out, 31 mm 300 km out. The jet's
parts drawn there rounded each on its own step, so the 3D cockpit shook against the eye and its screens lost the depth
test to their cases (status.md "3D cockpit far from the start"). Modern IAF drew its cockpit in a world of its own
about the origin for that (modern-iaf/docs/cockpit.md §6.2); the rest of the world, its own jet in the outside views
and the other jets near the camera included, kept the rounding.

The floating origin keeps what is drawn near the camera near Godot's origin:
- The scene frame stays as it is: every position the sim keeps (the rig, the units, the missiles, the routes, the
  terrain's and the scenery's nodes: `position` of the scene node's children) is still about the flight's start.
- The scene node itself (`TerrainView`) is moved by −`render_shift`. The shift is a multiple of `REBASE_M` (4096 m)
  on X and Z, never on Y (the fog's height and the sky's altitude read the global Y). When the camera is more than
  4096 m from it on X or Z, it moves to the multiple nearest the camera: about every 12 s at Mach 1. The camera moves with the
  scene, so the picture does not change.
- A global position is the scene position − `render_shift`. `TerrainView.to_local()` / `to_global()` convert; the HUD
  projects through `world_to_global`. The rule for scripts: a camera's projection (`unproject_position`,
  `is_position_behind`, `look_at`) and a node's `global_*` are global; everything kept or compared with the sim's
  positions is the scene frame.
- The shaders that anchor a pattern to the ground (the terrain's textures, water and roads, the towns' glow, the cloud
  deck's floor, the rain's drops, the trees' own shades, the volumetric clouds) add the global shader parameter
  `world_shift` (= `render_shift`). The EO and DAS cameras, in viewports of their own, move with the step too.
- The nodes with `top_level` in the scene frame (sounds placed at a world point) are in the group
  `TerrainView.TOP_LEVEL`, moved at each step. The particles of the Detailed effects (§6) are kept in the scene frame
  (`local_coords`); the missiles' smoke ribbons are drawn in it; the volumetric clouds' history moves with the step.
  Every other effect keeps its points in the scene frame.

Modern IAF's flights reach Iran, 1,600 km from the start, where a 32-bit scene position steps by 0.125 m. There the
origin follows the jet too (`Settings.origin_moves`; the 1998 game's origin stays at the start):
- When the shift reaches `ORIGIN_M` (65,536 m) on X or Z, `_move_origin(s)` moves the scene frame's origin by it at
  one instant: the terrain's `world_origin` plus `s`, every kept scene position less `s`, and the scene node back by
  `s`, so nothing drawn moves. The kept positions stay within 70 km of the origin: a step of 8 mm.
- What moves: this node's children (`terrain.gd` `shift_scene_children`: a plain Node3D at the origin holds its
  children in the scene frame, so they move instead); the player's flight model and autopilot
  (`IafFlight.rebase_origin`); every node with `move_origin(s)` (`propagate_call`): the terrain's drawn nodes and world
  origin, the AI jets and flights (`IafAi.rebase_origin`) with their last states, the tanker, the smoke ribbons and
  trails, the cloud layer's drift, the town labels, the effects' kept places (explosions, smoke, pieces, wingtip
  vortices, chaff) and the views' follow path. The cached flight state is read again in the new frame.
- The GPU particle pools (`gpu_fx.gd`) keep their particles on the GPU in the pool's frame: at a move each pool is
  moved by −s with its live particles and freed after their longest life (40 s), and a twin at the scene's origin
  takes the new ones.
- The shaders keep the flight's start as their frame: `world_shift` = `origin_shift` + `render_shift`, so the ground's
  patterns and the trees' seeds stay put. The parameters placed in the scene frame (the surface raster, the roads'
  and the bases' masks, the towns' glow) take `terrain.shader_origin()`, the start's origin.
- The flight recorder keeps its positions about the header's origin, the start.

Measured by `modern-iaf/tests/test_floating_origin.gd` (mission `ramon_range`, the jet put 300 km from the start):
a part of the jet 1.3 m from the eye holds its place against the camera to 0.07 mm while the rig moves 0.5 mm a frame
(without the shift: centimetres); a step in flight moves the camera on by its 4 m a frame; the HUD's projection of a
world point lands on the node drawn there; a gun pass brings down a drone there. The F-35I's screen pull
(`cockpit3d.gd` `SCREEN_PULL`, 9.6 mm at the standby display) now holds at any distance. 1,600 km from the start
(Modern IAF): the jet moves on at 250 m/s with its frame-to-frame speed within 0.02 m/s; a move keeps every node
placed in the scene frame to 5 mm, the jets' world places, an enemy pair's station and CAP, and an effect laid after
it at its place (a move took 1.4 ms headless on the build machine). `crates/iaf-ai/tests/intercept.rs`
`rebased_pair_intercepts_on` flies an enemy pair's CAP, commit and intercept through five moves to the twin's place. On the Linux laptop's Iris Xe
(1600 × 900, default settings, `ramon_range`, 10 Dec 2026, ten moves): a move takes 3.1 to 3.4 ms; its frame 26 to
28 ms against a 20.7 ms median (one of the ten 60 ms), the next frame as usual. A move comes once per 65 km flown,
about every 3 minutes at Mach 1.

The original game keeps its look and behaviour: only the precision of the drawing changes.

[^wtp]: Godot docs, ProjectSettings `threading/worker_pool/low_priority_thread_ratio` (default 0.3):
    https://docs.godotengine.org/en/stable/classes/class_projectsettings.html#class-projectsettings-property-threading-worker-pool-low-priority-thread-ratio
[^nvd]: Wikipedia, "Night-vision device" (Gen III 500–900 nm, the ion barrier's halo effect, green images):
    https://en.wikipedia.org/wiki/Night-vision_device
[^rash]: C. E. Rash, "A 25-year retrospective on NVGs", Flight Safety Foundation AeroSafety World, Aug 2010 (40°
    circular view, gain control, sparkles at low light, halos): https://flightsafety.org/wp-content/uploads/2016/11/asw_aug10_p14-18.pdf
[^ms3009]: MIL-STD-3009, "Lighting, aircraft, night vision imaging system (NVIS) compatible", 2 February 2001,
    Table II (distribution A; a copy hosted by a vendor): https://cdn.shopify.com/s/files/1/1942/0217/files/MIL-STD-3009.pdf
[^omni]: Night Vision International wiki, "Omnibus" (per-contract minimums, a rough guide: Omni I 1982 36 lp/mm,
    SNR 16.2, halo 1.47 mm, P20; Omni IV 1996 64 lp/mm, SNR 21, halo 1.25 mm, P43; Omni VII 0.70 mm):
    https://www.nv-intl.com/wiki/index.php/Omnibus
[^gen2]: US patent 6,288,839 (Gen II about 4:1 SNR and 28 lp/mm; Gen III about 16:1 and 36–40 lp/mm):
    https://patents.google.com/patent/US6288839B1/en
[^pvs5]: Night Vision International wiki, "AN/PVS-5" (adopted by the US Army in 1972, 40° view):
    https://nv-intl.com/index.php/AN/PVS-5
[^phosphor]: Night Vision International wiki, "Phosphor Screen" (P43 the US military standard; P20's 55 ms tail):
    https://nv-intl.com/index.php/Phosphor_Screen
[^gain]: an NVG training report seen as a search snippet only ("about 2,000 for ANVIS … 800 for AN/PVS-5"):
    https://fsu.i8.dgicloud.com/_flysystem/repo-bin/2022-02/bitstream_10703.pdf
[^autogate]: L3Harris, "Guide to Gen III image intensifier tube technology" (autogating from the 1990s):
    https://l3harris.com/sites/default/files/2025-01/l3harris-guide-gen-iii-image-intensifier-tube-technology-cs-ivs.pdf
[^onv1]: Janes, "Russian helicopters receive new NVG system" (ONV-1 Skosok the standard; GEO-ONV1 Gen 3+ after 2016):
    https://janes.com/osint-insights/defence-news/russian-helicopters-receive-new-nvg-system
[^dcs]: ED Forums (an enthusiast's post, not authoritative), "Night vision mode for cockpit and external view":
    https://forum.dcs.world/topic/369099-night-vision-mode-for-cockpit-and-external-view
[^f35]: AIN, "F-35 pilots will begin flying improved Gen 3 helmet", 21 Jan 2014 (ISIE-10 / ISIE-11, acuity, tested
    against ANVIS-9): https://backend.ainonline.com/aviation-news/2014-01-21/f-35-pilots-will-begin-flying-improved-gen-3-helmet
[^f35alt]: Military.com, "Pentagon scraps alternative F-35 helmet", 10 Oct 2013:
    https://www.military.com/defensetech/2013/10/10/pentagon-scraps-alternative-f-35-helmet?amp
[^zhurnal]: IAF magazine (בטאון חיל האוויר) 125, 1 Feb 1999, the Zhurnal in the helicopter squadrons since the early
    1980s: https://www.iaf.org.il/244-18482-he/IAF.aspx
[^f15i]: GlobalSecurity, "F-15I Ra'am" (night-vision-goggle compatible cockpits; seen as a search snippet):
    https://www.globalsecurity.org/military/world/israel/f-15i.htm
[^f16nvg]: Flight International, 24 Jan 1996, "NVG modifications begin on F-16s":
    https://flightglobal.com/nvg-modifications-begin-on-f-16s/11115.article
[^bekaa]: Air & Space Forces Magazine, the Bekaa Valley 1982 (seen as a search summary):
    https://www.airandspaceforces.com/article/0602bekaa/
[^dtic]: DTIC ADA517298 (one incompatible cockpit light degrades the goggles' picture):
    https://apps.dtic.mil/sti/pdfs/ADA517298.pdf
[^abc]: US patent 5,949,063, "Night vision device having improved automatic brightness control and bright-source
    protection" (ABC keeps the image's brightness substantially constant; in bright-field conditions the device may
    drastically lose resolution): https://patents.google.com/patent/US5949063A/en
[^gzw]: Gray Zone Warfare devlog 7 (grain in dark areas, halos, auto-shutdown in bright light):
    https://www.grayzonewarfare.com/news/devlog-7-daylight-to-darkness
[^ambientcg]: ambientCG, https://ambientcg.com/. Licence: "All ambientCG assets are provided under the Creative Commons CC0 1.0 Universal License", https://docs.ambientcg.com/license/ (read 2026-10-22).
[^acg-pm002]: ambientCG, Painted Metal 002, https://ambientcg.com/a/PaintedMetal002
[^acg-m016]: ambientCG, Metal 016, https://ambientcg.com/a/Metal016
[^acg-c029]: ambientCG, Concrete 029, https://ambientcg.com/a/Concrete029
[^acg-r004]: ambientCG, Rubber 004, https://ambientcg.com/a/Rubber004
[^wtv]: Wikipedia, "Wingtip vortices" (the cores condense when they cool below the dew point; most common at high angles
    of attack, e.g. fighters in high-G manoeuvres; the F/A-18's leading-edge extension vortices):
    https://en.wikipedia.org/wiki/Wingtip_vortices
[^kj]: Wikipedia, "Kutta–Joukowski theorem" (lift per unit span L′ = ρ∞·V∞·Γ):
    https://en.wikipedia.org/wiki/Kutta%E2%80%93Joukowski_theorem
[^f16]: Wikipedia, "General Dynamics F-16 Fighting Falcon", specifications (wing area 300 sq ft (27.87 m²), gross
    weight 20 300 lb (9 207 kg)): https://en.wikipedia.org/wiki/General_Dynamics_F-16_Fighting_Falcon
[^vcone]: Wikipedia, "Vapor cone" (transonic flight, not necessarily at Mach 1; the cloud ends at the stern shock):
    https://en.wikipedia.org/wiki/Vapor_cone
[^hydra]: General Dynamics OTS, "Hydra-70 Rocket System" data sheet (Mk 66 motor, time of burning 1.07 s at 77 °F), https://www.gd-ots.com/wp-content/uploads/2021/02/HYDRA-70_202010.pdf
[^r60]: Wikipedia (Russian), "Р-60" ("Время работы двигателя — 3-5 секунд"), https://ru.wikipedia.org/wiki/Р-60
[^s75fx]: Wikipedia, "S-75 Dvina" ("The booster fires for about 4–5 seconds and the main engine for about 22 seconds"), https://en.wikipedia.org/wiki/S-75_Dvina
[^s125]: Military Russia (rbase), "ЗРК С-125" (starting booster 2–4 s, sustainer up to 20 s), http://rbase.new-factoria.ru/missile/wobb/c125/c125.shtml
[^osa]: Wikipedia, "9K33 Osa" (booster 2 s, sustainer 15 s), https://en.wikipedia.org/wiki/9K33_Osa
[^s200]: Carlo Kopp, "S-200VE Vega", Air Power Australia ("After the 3-5 sec burn duration these strap-on solids are
    jettisoned"; sustainer "burn duration 51 to 150 sec"), https://ausairpower.net/APA-S-200VE-Vega.html
[^hawk]: Wikipedia, "MIM-23 Hawk" ("The missile's M112 rocket motor has a boost phase of 5 seconds and a sustain phase
    of 21 seconds"), https://en.wikipedia.org/wiki/MIM-23_Hawk
[^kub]: Wikipedia (Russian), "3М9" ("Максимальное время работы маршевого двигателя составляет не более 20 с": the
    sustainer burns at most 20 s; citing Vasilin, Gurinovich, «Зенитные ракетные комплексы», pp. 228–231),
    https://ru.wikipedia.org/wiki/3М9
[^hillaire]: Sébastien Hillaire, "A Scalable and Production Ready Sky and Atmosphere Rendering Technique", Computer Graphics Forum 39 (4), EGSR 2020, https://sebh.github.io/publications/egsr2020.pdf
[^ns]: Wikipedia, "Nimbostratus cloud" (altitude 500–5500 m; continuous rain; heavy intensity from its vertical
    depth): https://en.wikipedia.org/wiki/Nimbostratus_cloud
[^sc]: Wikipedia, "Stratocumulus cloud" (altitude 500–2000 m; "when they do, it is generally only light rain or
    snow"): https://en.wikipedia.org/wiki/Stratocumulus_cloud
[^wmo]: WMO International Cloud Atlas, "Nimbostratus (Ns)": https://cloudatlas.wmo.int/en/nimbostratus-ns.html
[^cu]: Wikipedia, "Cumulus cloud" (bases usually below 550 m above ground in temperate areas, up to 2400 m;
    generally less than 2000 m deep unless congestus): https://en.wikipedia.org/wiki/Cumulus_cloud
[^schneider]: A. Schneider, N. Vos, "The Real-time Volumetric Cloudscapes of Horizon: Zero Dawn", SIGGRAPH 2015
    Advances in Real-Time Rendering:
    https://advances.realtimerendering.com/s2015/The%20Real-time%20Volumetric%20Cloudscapes%20of%20Horizon%20-%20Zero%20Dawn%20-%20ARTR.pdf
[^wrenninge]: M. Wrenninge, C. Kulla, V. Lundqvist, "Oz: The Great and Volumetric", SIGGRAPH 2013 Talks:
    https://doi.org/10.1145/2504459.2504518
[^gunn]: R. Gunn, G. D. Kinzer, "The terminal velocity of fall for water droplets in stagnant air", Journal of
    Meteorology 6 (4), 1949, pp. 243–248 (a 2 mm drop falls at about 6.5 m/s):
    https://doi.org/10.1175/1520-0469(1949)006%3C0243:TTVOFF%3E2.0.CO;2
[^lekner]: J. Lekner, M. C. Dorf, "Why some things are darker when wet", Applied Optics 27 (7), 1988, pp. 1278–1280:
    https://doi.org/10.1364/AO.27.001278

[^il-signs]: Israel Ministry of Transport, "תקנות והנחיות להצבת תמרורים" (traffic sign regulations and placement
    guidelines), 2024 edition: table 4 (pp. 28–31, marking sizes in cm by urban / interurban single / interurban dual
    carriageway; widths 15 cm out of town, the double line 10-10-10), signs 801, 803, 807 (pp. 365–371; 807 "a solid
    yellow line: the road's edge line", 803 "a double solid separation line, white"):
    https://www.gov.il/BlobFolder/policy/2020_tamrur_0/he/%D7%AA%D7%A7%D7%A0%D7%95%D7%AA%20%D7%95%D7%94%D7%A0%D7%97%D7%99%D7%95%D7%AA%20%D7%9C%D7%94%D7%A6%D7%91%D7%AA%20%D7%AA%D7%9E%D7%A8%D7%95%D7%A8%D7%99%D7%9D%202024.pdf
[^sleeper]: Wikipedia, "Railroad tie" (sleepers 2.59 m long and 0.25 m wide; concrete ties every 61 cm):
    https://en.wikipedia.org/wiki/Railroad_tie
[^black-marble-nile]: NASA Earth Observatory, "City Lights Illuminate the Nile" (VIIRS day-night band, Suomi NPP,
    2012-10-13): https://www.earthobservatory.nasa.gov/images/79807/city-lights-illuminate-the-nile ; NASA Black
    Marble: https://blackmarble.gsfc.nasa.gov/
[^syria-lights]: Human Rights Watch, "Syria: 83% of Lights Extinguished After 4 Years of Crisis" (Wuhan University's
    analysis of night-time satellite images, 2015-03-12):
    https://www.hrw.org/news/2015/03/12/syria-83-lights-extinguished-after-4-years-crisis
[^lamp-height]: Matamata-Piako District Council, Development Manual, Part 3 (street lighting: preferred mounting heights 6 m
    residential, 7 m industrial): https://www.mpdc.govt.nz/wmmp/120-district-plan/mpdc-development-manual/1887-part-3-3142

[^cfr1391]: 14 CFR § 25.1391, "Minimum intensities in the horizontal plane of forward and rear position lights" (40 cd
    from 0° to 10°, 30 cd to 20°, 5 cd to 110° for the red and green; 20 cd from 110° to 180° for the white), via
    Cornell LII, https://www.law.cornell.edu/cfr/text/14/25.1391 (checked 2026-11-25). A civil transport rule; the
    military jets' own figures are open.
[^cfr1401]: 14 CFR § 25.1401, "Anti-collision light system" (400 cd effective intensity), via Cornell LII,
    https://www.law.cornell.edu/cfr/text/14/25.1401 (checked 2026-11-25).
[^mag]: Wikipedia, "Apparent magnitude", its list of magnitudes: −14.2, "an illumination level of 1 lux"; Sirius −1.46,
    https://en.wikipedia.org/wiki/Apparent_magnitude (checked 2026-11-25).
[^ir-humboldt]: Humboldt State University, GSP 216, "Interpreting Imagery" (thermal remote sensing),
    <https://gsp.humboldt.edu/olm/Courses/GSP_216/lessons/thermal/interpreting-imagery.html>
[^ir-atlanta]: "Thermal remote sensing" (airborne pictures of Atlanta by day and before dawn), the NASA remote sensing
    tutorial as hosted by the Indian Institute of Science, <https://wgbis.ces.iisc.ac.in/envis/Remote/section994.htm>
[^ir-telaviv]: A. Chudnovsky, E. Ben-Dor, H. Saaroni, "Diurnal thermal behavior of selected urban objects using remote
    sensing measurements", *Energy and Buildings* 36 (11), 2004, pp. 1063–1074,
    <https://doi.org/10.1016/j.enbuild.2004.01.052> (Tel Aviv; second-hand: the abstract, as a search engine quotes it)
[^ir-sky]: J. Shaw, P. Nugent, "Physics principles in radiometric infrared imaging of clouds in the atmosphere",
    *European Journal of Physics* 34, 2013, <https://www.montana.edu/jshaw/documents/Physics_IRCloudImaging_EJP2013.pdf>
[^ir-lantirn]: US Air Force, "F-15E LANTIRN IR HUD image", Luke Air Force Base, 15 July 1989, public domain,
    <https://commons.wikimedia.org/wiki/File:F-15E_LANTIRN_IR_HUD_image.jpg>
