# Detailed aircraft models

The switch **Preferences → Graphics → MORE → Models** (also on the Extras page) picks the look of the
aircraft:

| choice | what you see |
|---|---|
| **Original** (default) | the 1998 models from your install |
| **Detailed** | our detailed model where one exists, on the jets and on their stores; everything else keeps its original model |

The switch changes the look only (docs/deviations.md §2 "Models"). Stores, the gun, the flight model, damage and the
cockpit view work as with the original models.

Today the detailed models are the **F-16D** (`shared/extra/models/f16/f16d.glb`), used for the player's F-16, the AI's
F-16s, parked F-16s and the Reference viewer; the **F-16I Sufa** (§1.3, `f16i.glb`), which stands in for every F-16
with the Extras switch "F-16 version" on Sufa, whatever Models says; the **F-15C** (§6), which setup makes on your machine from the
FlightGear F-15 and which stands in for every F-15 the same way; the **F-15I Ra'am** (§6.7), made by the same step, for
every F-15 with the Extras switch "F-15 version" on Ra'am; the **MiG-29** (§7), from the FlightGear MiG-29 9-12, for
every MiG-29; and the detailed **stores** (§5) on every jet that carries
them. Plans for more jets and stores: [graphics-research.md](graphics-research.md) §3.7 and §3.13.

## 1. The F-16D model

| item | value |
|---|---|
| source | FlightGear F-16 (`github.com/NikolaiVChr/f16`), GPL-2.0-or-later; credits and changes in `shared/extra/models/f16/SOURCES.md` |
| triangles | 60 800 (original: 7 200), the canopy's actuator 120 of them; runtime LODs cut far jets to a fraction |
| textures | livery, occlusion / roughness / metallic and normal maps at 2048²; the nozzle, cockpit, seat and pilot textures at 512 px or less; KTX2 inside the glb (about 110 MB in video memory as RGBA8) |
| file size | 4.26 MB |
| livery | IAF desert camouflage (FlightGear's own livery and pattern; its 101 Squadron art and tail number 547 painted over, the fin and rudder repainted as F-16D 034 of 109 Squadron wears them: tan, grey-green over the top, a sand dome at the root; the game draws each jet's squadron art and number, §1.6) in the Barak's colours measured on photographs: faded tan, sand and grey-green down to the strakes, light grey below, camouflaged stabilator tops; IAF wing roundels: one above each wing, one under each wing |
| crew | two pilots on two ACES II seats under a two-seat canopy: two transparencies on one narrow near-black bow just behind the front seat's headrest, both cockpits open under the glass; the canopy's actuator from behind the front seat up to the bow |
| IAF features | the dorsal spine of Israel's F-16D Block 30 / 40 ("Brakeet"): the avionics hump, level from the canopy's rear edge to a box under the fin that ends round just aft of the nozzle, 0.25 m under the canopy's top, with its three vents; the fin and rudder stand on it |

### 1.1 How it fits the game

The game reads positions from the aircraft model. The detailed model keeps them all:

- **Helpers at the original's positions** (within 1 cm): the `Station*` pylon points, `StationGun`, `StationFla`,
  `Camera` (the eye), `EndWingL/R` and `height` (where the wheels touch). The pylon meshes were moved so each touches
  its station: stores hang where they hang on the original. Station E has FlightGear's centreline pylon (grey, as
  the original's). FlightGear's two chin pylons (`fuselage-pylon-right.ac` / `-left.ac`, at FlightGear's own place
  under the intake, grey) are the nodes `PylonChinR` / `PylonChinL`: hidden, shown only while a station that the
  descriptor's `pylons` maps to one is loaded (`PlayerWeapons.station_pylon`; Modern IAF's StationE, the Litening,
  takes `PylonChinR`; the 1998 game's descriptor names none). The wingtip missiles (stations A and I) bring their own launcher, which meets FlightGear's tip
  rail 0.10 m off.
- **The descriptor stays the original's** (`aircraft.json` from your install). `AircraftModel.detailed_descriptor()`
  takes three things from the detailed model:
  1. each moving part's hinge axis, from its own `<part>1/2` helpers;
  2. the afterburner position and radius, from its `EngineL` / `EngineL1` helpers at the nozzle's exit (the
     original's nozzle ends 0.26 m further aft);
  3. the closed gear doors `LdgDrUp` (part id 0x94, ours), shown only while the gear is fully up.
- **Moving parts** keep the original's names: AilerL/R (flaperons), ElevaL/R, RuddeL, SpdbrU/D, Hook, LdgF, LdgL/R,
  LdgDr, Canopy, pilot, pilotB. Each turns about FlightGear's own hinge line, so the surface moves where it is (the
  canopy about its own rear end, "The canopy's hinge against photographs" below). The
  hinge lines differ from the original's by up to 0.8 m (the hook) and 11° (the stabilators' anhedral);
  `tests/godot/test_detailed_models.gd` prints the offsets.
  Ours: the canopy's actuator, `CanopyStrut` and `CanopyRod`, held between the airframe and the canopy (§1.2 "The
  canopy's actuator").
- **Wheels** are part of the gear legs' meshes, so they stay fixed, as on the original, also with Rolling wheels on
  (docs/part-animation.md §2.2).
- **Sitting nose up** (ours): the nose oleo is built at its static compression (`NOSE_STATIC`, 0.041 m from
  FlightGear's JSBSim gear spring), so its wheel reaches 0.186 m under the main wheels' line, as on the real jet,
  whose strut shows between the intake and the wheel (F-16D 027). The helpers `Sit1` (where the main wheels touch)
  and `Sit2` (the nose wheel) give the angle, 3.0°. The game holds the jet level on the ground (flight-model.md
  §14.5a) with the wheels at `height`, so `AircraftModel` turns only the drawn model nose up about `Sit1` while the
  jet is on its wheels with the gear down (`sit`), easing in and out over `SIT_TIME` (0.6 s). The cockpit view has
  its own model and the flight model's attitude, so it stays level. Modern IAF's 6-DoF stands level on its gear
  and turns on it, so on it the sitting angle gives way as the jet pitches up over the ground: the drawn jet rests
  3.0° nose up and, once the 6-DoF passes 3.0° on the take-off roll, pitches with it (`ground_pitch`, `_apply_sit`).
- **Drawn at the 6-DoF's c.g.** (ours): the model's origin is the original's, ahead of the c.g. The 6-DoF's main
  wheels touch 12 % of its wheelbase behind its c.g. (0.483 m on the F-16s, 0.722 m on the F-35I; `sixdof/jets.rs`
  `gear`); the drawn ones 1.547 m behind the model's origin (`Sit1`; the F-35I's 1.272 m). So the flight draws the
  model `cg_aft_m` ahead of the flight model (the aircraft definition: 1.064 m on the F-16s, 0.550 m on the F-35I;
  terrain_view.gd `_fit_model_to_flight`), and the jet turns about the wheels drawn: the ventral fins meet the
  runway at 14.2° of the 6-DoF's pitch, near the F-16 manual's 15° (the 6-DoF's `tail_strike`), the F-35I's tail
  at 21.3° (its 21°). Whatever hangs on the model (the stores, the receptacle's door, the lights) moves with it; the
  weapons' release points and the gun (`PlayerWeapons.body_to_world`) and the tanker's aim at the receptacle
  (`terrain_view.gd` `receptacle`) add the same offset. The cockpit view keeps its own model about the camera. The
  drawn nose wheel stands 0.50 m behind the 6-DoF's on the F-16s (drawn wheelbase 3.52 m, the 6-DoF's the public
  13.2 ft, 4.02 m) and 0.85 m ahead of it on the F-35I (6.87 m against 19.75 ft, 6.02 m): on the runway the nose
  wheel only carries the jet level, so the drawn one stands on the runway all the same. The 1998 flight model
  (reborn) draws the model at its own position, as before, and so do the AI's jets.

### 1.2 Loading

`util/gltf.gd` maps the original file `f16_h.gltf` to the detailed glb (`DETAILED`) while the switch is on.
`Gltf.model()` parses the glb once and shares it between all jets, so the textures are in video memory once.
The parse also builds LODs for every mesh (`ImporterMesh.generate_lods`) and the meshes themselves. The mission
screens parse it ahead on a worker thread, as the mission's other models (rendering.md §1.5).

KTX2: Godot 4.7.2's runtime glTF loader reads `KHR_texture_basisu` and decodes it to RGBA8 with the mipmaps stored
in the file. KTX2 keeps the glb small; in video memory the textures are uncompressed (§1).

#### The dorsal spine against photographs (2026-10-29)

Our renders were set beside IAF photographs (shared/extra/models/f16/SOURCES.md, change 2), above all F-16D 027
parked side on. Measured on 027 with the canopy's length as the scale: the canopy's top stands 0.25 m above the
spine, the spine's top is level from the canopy's rear frame to the fin, and the fin rises from it. The earlier spine
climbed from 0.93 m behind the canopy to 1.148 m at the fin, level with the canopy's top (0.303 m and 0.304 m above
the eye). It grew out of FlightGear's single-seat fairing behind the glass, so its narrow, rounded front stood on
the fairing with a notch between it and the glass. Both came from following the original model's spine and
FlightGear's fin root, which also stand level with the canopy's top. The spine now starts at the glass's rear edge
and runs level 0.25 m under the canopy's top, and the fin reaches 0.27 m lower, down to it (§2, step 6).

Tried and dropped:

- **The spine 0.60 m wide from 0.4 m inside the glass's tail.** It followed the photo of an F-16I from above, where
  the spine looks as wide as the canopy's rear. Result: FlightGear's glass narrows to a 0.34 m arch at its rear, so
  the spine's shoulders stood out beside the glass. Dropped for a front that is the glass's arch and widens behind
  it. Making FlightGear's glass wider at the rear was left alone: it is the moving canopy.
- **The fin moved down 0.27 m as a whole** (2026-10-29, first build). It met the spine, but its tip came to 4.63 m
  above the ground, under the F-16's published 4.88 m. Measured again on 027: the intake's bottom stands 0.30 of
  the canopy's top above the ground, FlightGear's geometry 0.29, so the body and gear are right and the fin is too
  short at its root. Dropped for the stretch down to the spine, the tip kept.
- **"The jet sits 0.3 m low on its gear"** (an estimate from the strakes' height in a photo). JSBSim's springs settle
  the main wheels within 2 cm of where they are; the intake / canopy ratio above agrees. Dropped.

#### The canopy between the seats against photographs (2026-10-29)

The F-16B / D canopy is two transparencies, a forward one about the single seater's size and an aft one, held in one
frame; the strip between them is part of that frame and carries the canopy's actuator yoke[^f16net]. On IAF F-16Is
side on (Blue Flag 2015[^blueflag], Hatzerim[^hatzerim], tail 432 in its shelter[^bayit432]) that strip is one
narrow, near-black, upright bow with a row of rivets, just behind the front seat's headrest, halfway along the
canopy. Measured on the Blue Flag photo with the canopy's length as the scale: about 0.07 m wide, upright within a
few degrees. Through the glass behind it show the rear seat's instrument coaming and the rear pilot, the rear
cockpit as open as the front one. Its colour on the photos is the frame's dark (near black, inferred: the paint or
the sealant over it), never the camouflage.

FlightGear's single-seat F-16C has its aft hoop there instead (0.18 m deep at the top, leaning 24° aft, mapped into
the livery) and, under it, a bulkhead and a deck from the bulkhead's foot to the canopy's rear end. The two-seat
stretch left the hoop as a thick camouflaged arch between the pilots, and the deck covered the rear cockpit up to
the rear pilot's chest. `canopy_bow` (§2, step 2) rebuilds the hoop as the bow (`BOW_*`: 0.07 m, upright, 50 % of
the way along the canopy, `canopy_bow` material near black), meets the forward glass's rear edge and the aft glass's
front edge on its two faces, takes the bulkhead out and moves the deck's front edge back behind the rear seat
(`DECK_Y`). The same code builds both jets.

Tried and dropped (2026-10-29):

- **Only the hoop made thin and dark.** Result: the single-seat bulkhead under it showed as a camouflaged band
  leaning aft, where the hoop had hidden it. Dropped: the bulkhead goes too.
- **FlightGear's hoop section as it is.** Result: the bow stood 2 cm proud of the glass, a post over the canopy's
  top side on. Its section is now scaled 0.985 about the canopy's axis (`BOW_SINK`), nearly flush as on the photos.
- **The bow colour on the faces wholly in the hoop only.** Result: its foot, the faces down to the sill rail, kept
  the livery. The faces touching the hoop take the bow's colour.

`smooth_bow` (2026-11-08) then replaces the hoop's arch with a smooth one: a box section swept through 48 steps
(`BOW_SEGS`), its outer face on the hoop's outer edge (the convex hull of its sections about the canopy's axis,
interpolated by angle), 3 cm deep inward (`BOW_T`, inferred: the photos show a narrow bow) and 0.07 m along the jet
as before; the hoop's feet stay. FlightGear's hoop has a section every 6–8°, and from the front seat looking back it
read as a faceted black polygon (cockpit.md "3D cockpit").

#### The canopy's hinge against photographs (2026-11-13)

On F-16s with the canopy up the whole canopy, glass and frame, turns about a hinge at its rear end, at the foot of
its rear edge behind the seat: side on, an F-16C's raised frame runs straight from that corner up and forward, about
30° above the sill[^copenorth]; an IAF F-16I in its shelter shows the two-seat canopy raised the same way, its rear
end on the spine[^sufashelter]. FlightGear's F-16 turns it 30° (`F-16.xml`, `canopy/position-norm` × 30) about
(-3.3, 0, 0.6): on the single seater that is the joint of the frame and the aft fairing behind the seat, the fairing
fixed. The two-seat model turns the whole stretched canopy (with its aft glass, `CanopyBackOutside`) but kept
FlightGear's point, mid-canopy over the rear seat: raised, its rear end swung down into the spine and its front stood
far over the nose (the user's review, 2026-11-13). `CANOPY_HINGE` (tools/f16/base.py) puts the hinge at the
stretched canopy's rear end, 0.845 m up at the foot of its rear edge (model frame: 0.48 m aft of the origin); the
angle stays FlightGear's 30°. Shut, nothing moves: only the part's origin changed.

#### The canopy's frame (2026-11-14)

The F-16's bubble sits in an opaque frame that turns with it: rails along both sills from the canopy's front to its
rear end and a frame round its rear end; side on with the canopy up the raised frame is a dark band under the glass
all along its foot[^copenorth][^sufashelter]. FlightGear's frame has a skirt under the glass for the single seater's
length only, so on the two-seat model the raised glass's rear half (over the rear seat, back to the hinge) stood
unframed: a bare sheet whose only visible parts, the front skirts and the bow, read as a hoop swung out sideways (the
user's review, 2026-11-13: "like it opens sideways, missing the sides which are not glass"). `canopy_rails`
(tools/f16/base.py, `kit.canopy_frame`) adds one solid on the glass's lower edge over its whole length: 0.06 m tall
on the glass, 2.5 cm deep, the whole arch over the last 0.10 m, and behind the bow a skirt 0.12 m under the glass
that sits inside the airframe when shut. It is dark as the bow (the frame on the photos; its sizes inferred).

#### The canopy's actuator against photographs (2026-12-03)

The user, 3 Dec 2026: "when the cockpit is open, there is a bar holding it in the middle. it missing in our game".
On the two-seat F-16 one telescopic actuator on the centre line holds the canopy at its centre bow, where the bow
carries its yoke[^f16net]. With the canopy up it shows on IAF F-16Is side on[^yemenxv] and nose on[^sufashelter] and
on a two-seat F-16D[^iraqf16d]: a near-black body rises from behind the front seat's headrest, and a slimmer chromed
rod runs on from a collar about level with the headrest's top up into the bow's apex, leaning aft about 15° side on.
Against the helmets the body is about 6 cm across and the rod about 3.5 cm. Its foot is hidden on every photo.

`canopy_strut` (tools/f16/base.py, §2 step 7; both jets) builds it as two cylinders of our own: `CanopyStrut`, the
body (`STRUT_R`, near black, satin), its origin on the foot, and `CanopyRod`, the rod (`ROD_R`, chrome), its origin
at the bow's apex, 1 cm into the bow. The foot is inferred: under the deck, 0.10 m ahead of the bow and 0.2 m under
the model's origin (`STRUT_FOOT`), deep enough that the two pieces, 1.28 m each, 2 cm shorter than the actuator
shut, still overlap by 0.17 m with the canopy at its full 34° (2.40 m; `canopy_deg` of the aircraft definition,
which the build reads and checks). Shut, the actuator stands 4° from upright, the rod inside the body; at 34° it
leans 14° aft. The game (`aircraft_model.gd` `aim_canopy_strut`) keeps both ends on: each frame the rod's top rides
the canopy, the body stays on its foot, and both turn onto the line between the two, outside and in the cockpit
view's own jet (§1.4). After an ejection the canopy is gone and the actuator stays on the airframe in its last pose. The
F-35I has no such strut (docs/f35i.md §4.1 "Canopy").

#### The colours against photographs (2026-10-29)

FlightGear's livery has an IAF pattern, but its pale green renders light blue (it is nearly its grey) and its
brown reads dark. The colours were measured on photographs of IAF F-16Ds (SOURCES.md, change 10): each tone over
the sand in the same light, on 027 in sun and 601 under cloud. Tan over sand: (0.87, 0.70, 0.50) and (0.76, 0.70,
0.66). Green over sand: (0.93, 1.00, 0.98) and (0.87, 0.94, 0.92). The green is a warm grey-green barely darker than
the sand. `BARAK` keeps the sand as bright as FlightGear's and sets the tan and green so that on screen they stand to
the sand as in the photos' mean.

Tried and dropped:

- **The Sufa's FS colours** (`FS`, set against fresh F-16I paint). Result: the Barak dark and green, unlike the
  faded, warm jets in the photos.
- **The photos' ratios as albedo.** Result: on screen the tan stood to the sand at 0.61 where the photos show
  0.82: the tone curve darkens the middle tones. Dropped for values set against our own renders.
- **The green only on faces looking up.** Result: the sides under the canopy rail stayed blue-grey; on 601 they
  are camouflaged down to the strakes. Dropped for the height test (`BARAK_Z_CAMO`), which keeps the intakes' sides
  grey.

### 1.3 The F-16I Sufa model

`shared/extra/models/f16/f16i.glb` is the same F-16 base with the Sufa layer (`tools/f16/sufa.py`, §2; docs/f16i.md
§8.1 lists what it adds:
FlightGear's conformal fuel tanks and P&W nozzle, our nose fairings, and the paint and markings of one real jet,
F-16I 846 of 201 Squadron: its camouflage, colours and fin art; the game draws each jet's tail number, §1.6).
It keeps every part, hinge, helper and station of the F-16D, so arming, animation and the afterburner work
unchanged. `util/gltf.gd` `detailed()` returns it for `f16_h.gltf` whenever the F-16 switch is on Sufa
(`Settings.sufa(100)`), with Models on Original too: the 1998 game has no Sufa.

| item | value |
|---|---|
| triangles | 61 688: the F-16D's plus the CFTs (352 faces), the nozzle (16 × 13 faces), the nose fittings and the four tail-box fairings |
| textures | the paint on its own atlas: colour and relief 4096 px, occlusion / roughness / metal 2048 px; 60 MB in memory for the whole model |
| file size | 10.5 MB (KTX2) |

The paint (`tools/f16/sufa_paint.py`; docs/f16i.md §8.1): the skin has its own UV atlas in place of FlightGear's
livery. The camouflage and the small details are flat drawings (SVG, in metres) of the left side, right side, top,
belly and fin. Each texel of the atlas finds its place on the jet and reads the drawing its face looks toward. Panel
lines and screws also go into the relief and roughness maps. `python3 tools/f16/sufa_paint.py <dir>` writes the drawings alone.
The colour texture is stored as BC7, which the graphics card reads as it is, so the lettering stays sharp and the
larger texture costs no more memory than the smaller uncompressed one.

Cost on the Intel Iris Xe (2026-12-30): with two 600 gal tanks, up close at 1920 × 1080, 0.13 ms less GPU time than the
model before it (the two shown in turn, 40 pairs), and 19 MB more texture memory in flight, up to 27 MB with both tank sizes in it.

Checks: `tests/godot/test_sufa_model.gd`: with Barak the F-16 is the original or the F-16D as before; with Sufa
`f16i.glb` loads under both Models settings, keeps every helper of the original within 1 cm, and the player's and
the AI's F-16s in mission 221 use it; the Arming screen shows the Sufa's art, weights and the F-16's nine boxes.

#### Tried and dropped (2026-12-30)

- **FlightGear's livery repainted, at 2048 px** (the build of 2026-10-29: 846's right side mirrored to the left, our
  noise pattern on the wings). Result: beside photos it read too orange and yellow, with many small patches and bold
  lines, and lettering could not be read. Dropped for the factory pattern on our own atlas.
- **The colour texture as ETC1S**, as the other jets'. Result: Godot loads it uncompressed: 22 MB at 2048 px, which
  would be 85 MB at 4096 px. Dropped for BC7.

#### Tried and dropped (2026-10-29)

- **The photo laid onto the side view with a plain 2D fit** (three points: the radome's tip and the fin's leading
  edge). Result: the fin matched, but the bands on the CFTs and the canopy's side landed up to 0.7 m off, as 846's
  photo looks from ahead and below. Dropped for a camera fitted to nine points in 3D, the photo laid onto the
  model's surfaces through it.
- **846's tan at the photos' luminance ratio to the sand** (albedo (0.66, 0.48, 0.33), then (0.70, 0.50, 0.32), with
  the F-16D's gloss). Result: in the game, in shade, the tan read maroon to brick-red and the sky's reflection
  tinted it violet; the orange swoosh read red. Dropped for (0.76, 0.56, 0.37), the orange (0.90, 0.58, 0.22) and
  the paint 0.25 rougher.
- **The pattern read before the scene was updated** (as the F-16D's build still does). Result: the rudder's texels
  took their places at the origin, so the rudder kept the livery's sand under the fin's tan. Fixed on the Sufa's path
  only; the F-16D's stabilator tops still come from those stale places (open: fixing it there changes f16d.glb).
- **Our noise camouflage in the FS chips' colours, 107 Squadron's markings and tail 457** (the build of
  2026-10-28/29). Result: beside photos of the jets it read too dark and too green, its blotches random where the
  jets have bands across the fuselage, and 457 is not a real number. Replaced by one real jet, 846, on the
  user's decision of 2026-10-29.

- **The CFTs painted from the skin under them** (the 2026-10-28 build: each CFT corner took the livery of the
  fuselage or wing straight below). Result: the tanks' steep sides took one row of texels each, so they read as one
  long smooth dark-brown band. Dropped for the CFTs' own UVs, painted with our camouflage.
- **FlightGear's own camouflage pattern, recoloured.** Result: mostly sand with brown and little green, unlike the
  photos' equal measure. Dropped for our pattern; the colour mapping (`recolour`) stays for the underside's grey and
  the radome.
- **Our pattern without balancing.** The three fields' plain maximum gave 12 % brown, 57 % sand and 31 % green over
  the airframe (too few blotches to average out). Dropped for the shifted fields (a third each).

#### Tried and dropped (2026-10-28)

- **Recolouring by texture regions.** Boxes round the livery's top view and fin, recoloured to the camouflage
  colours. Result: parts of the underside that share those rows (the right wing's lower skin, the ventral fins)
  turned green, and the underside's panel lines took a green tint, as FlightGear's pale green and its underside
  grey are only 0.05 apart. Dropped for the face normals: texels of faces underneath take only the grey.
- **Painting over the fin badge by relaxing it to the colours round it** (as the F-16D's old roundel). Result: a
  blurred brown blob with a pink stain from the stripes, plain on the fin. Dropped: each relaxed texel now takes the
  nearer of the FS tan and sand, which leaves crisp camouflage patches.
- **A free F-16I model online** (Sketchfab, FlightGear, GitHub). Found: FlightGear's F-16 has the CFTs and the P&W
  nozzle but no F-16I or IAF Sufa livery; Sketchfab's downloadable "F-16I Sufa" models (by KojfDiscord, 300 000+
  triangles) are labelled CC BY but are extracted from War Thunder, whose rights are Gaijin's, so their licence is
  not valid; the other CC BY F-16s there (Block 50/52, Block 60, F-16D "Brakeet") have no CFTs or are works in
  progress. Dropped for our own build from the FlightGear F-16 (GPL 2.0 or later).

### 1.4 The cockpit view's own jet

Looking aside or back from the cockpit shows the own jet's cockpit model (docs/views.md §4.3). With the F-16D
(Models: Detailed) or the Sufa, this model is the detailed F-16 itself, so the seat, tub, canopy frame, rear cockpit
and conformal tanks seen from the seat match the jet seen from outside. With Models on Original and the F-16
version on Barak it stays the original's `f16_bc`.

`AircraftModel.detailed_cockpit()` builds it once per flight (about 25 ms) from the shared model:

- **The eye** is the front pilot's eye: the `pilot` frame plus `F16_EYE_IN_PILOT` (0.85 m above the jet's axis, on
  the centre line). It sits 1.47 m aft of the original's eye (`Camera`), because FlightGear's cockpit sits further
  aft on the airframe than the 1998 model's. The model is shifted by −eye, so this eye is at the camera. The cockpit
  camera's near plane is 0.1 m (0.5 m otherwise), as the seat's sides and headrest are 0.2–0.4 m from the eye.
- **Looking back** the head rises 0.1 m and leans 0.1 m forward (`terrain_view.gd` `LOOK_BACK_LEAN`, blended in
  from 90° to 150° of head yaw), as a pilot checking six looks over the headrest. From the seated eye the headrest
  top is 0.05–0.08 m above the eye, so straight back the seat filled the view. In Modern IAF's 3D cockpit
  the head also bends forward looking down (`LOOK_DOWN_LEAN`, up to 0.2 m forward and 0.06 m down from 25° to 60°
  of head pitch; modern-iaf/docs/cockpit.md §5.3).
- **The cut**: as the original's cockpit model, it ends at the eye. Every triangle wholly ahead of the eye is left
  out, so the nose, the instrument panel and the front of the canopy never show over the cockpit art.
- **Left out**: the front pilot's body (the crew mesh's surfaces after the first `F16_SEAT_SURFACES`, the ACES II
  seat's; tools/f16/base.py `cockpit` joins seat then pilot), the canopy glass (from inside it fogs the whole view; the original hides
  the canopy there too; in Modern IAF the canopy is clear from the seat in every state, its tint seen from outside
  only), the gear legs and the open gear doors. The closed doors show. With the 3D cockpit (both
  games, cockpit.md "Looking down at the pilot") also the interior in the front seat's well: 0.36 m either side of
  the centre line (`F16_SEAT_HALF_WIDTH`; the seat is 0.25), from 0.12 m under the eye (`F16_LAP_BELOW`) down, to
  `F16_CONSOLE_AFT` behind it. The rear cockpit's footwell runs on under the front seat (inferred from its place,
  0.98 m aft with the rear tub); kept, it would stand in the seat's well as a black slab.
  With the 3D cockpit the whole front seat is left out too: `f16.glb` has it (modern-iaf/docs/cockpit.md §5.15).
- **Kept**: the front seat with its headrest 0.56 m behind the eye (its headrest, pitot tubes, parachute container
  and back structure at FlightGear's full detail, `SEAT_SEEN`; the rest of both seats decimated to 30 %; both
  pilots' helmet and visor whole, `PILOT_WHOLE`, the rear pilot's helmet subdivided once and smooth, `REAR_SMOOTH`;
  the rest of the pilots 10 %), the canopy frame and rails, the canopy's actuator, the rear tub with its
  seat and pilot, the spine, wings, tail and the stores on their stations.
- **Materials**: FlightGear gives the seat and tub roughness 0.5, which shone with sky-blue glare; the cockpit
  model's copies are matte (roughness 0.9, specular 0.2). FlightGear maps the canopy frame into the livery, so on
  the Sufa it took the camouflage; here it is FS 36118 gunship grey (`F16_FRAME_COLOUR`); with the 3D cockpit dark
  grey (`F16_FRAME_INSIDE`, the frame's inside as the photos show it, cockpit.md "3D cockpit"). The jets seen from
  outside keep their materials.
- **The canopy's centre bow** stands upright between the two seats, about 0.6 m behind the eye, 0.07 m deep, as on
  the real two-seater (§1, the canopy between the seats). Seen from the seat it is frame grey as the rest of the
  frame.

Checks: `tests/godot/test_detailed_cockpit.gd` (the seat surfaces end where the pilot's begin, the eye on the centre
line, nothing ahead of the eye, the seat back 0.4–0.7 m behind it, no gear, the rear crew kept, the frame grey, the
seat matte while the outside jets' seat keeps its material; in mission 231
Original keeps `f16_bc`, Detailed and the Sufa use the cut model). `tests/godot/_cockpit_show_shot.gd` scenes
`cockpit_f16_back`, `cockpit_f16_rback` and `cockpit_f16_lback` take the look-back pictures.

### 1.5 The wingtip rails and the pylons on a clean jet (2026-11-09)

FlightGear maps its wingtip rails onto a tan strip of the livery and its six wing pylons onto one grey texel of
the livery's margin. On a jet with no stores (a clean jet, or after its missiles are fired) they showed as flat,
untextured blocks: a beige rail beside the camouflage, plain blue-grey plates under the wing. The pylons' tops were
open. `store_paint` (tools/f16/base.py, §2 step 4) caps the pylons' tops (one face each; the rails have no
holes) and lays every face of the rails and pylons out flat at 36 px per m on its own place of the livery
(`STORE_ISLAND`, a free grey rectangle no other face uses). The build paints that place `STORE_PAINT` after the
layer's paint, so the rails and pylons take the paint's material and the occlusion bake's shading on both jets.
Stores still hang where they did; the centreline pylon keeps its own grey.

The colour is FS 36375 light ghost grey, sRGB (166, 173, 180)[^fs36375], as rendered. The pylons of IAF F-16D 039
in flight are a near-neutral grey, a little bluer than red (in that overcast photo's shade, 66 / 72 / 75)[^f16d039].
Painted FS 36375 itself, the rails rendered a saturated blue-grey in the look-back (mean 104 / 118 / 142 over the
rails' pixels): seen from the cockpit they lie mostly in the sky's blue light. `STORE_PAINT` is therefore a warm
grey, sRGB (215, 210, 195), set from the renders' per-channel gain. A warmer try, (225, 211, 185), rendered
neutral in the look-back (123 / 123 / 122) but beige in the sun outside (176 / 165 / 154), so it was dropped
(2026-11-09). With (215, 210, 195) the rails' pixels render a light, near-neutral grey: in the four look-backs
(both jets, left and right) means 110–127 / 117–131 / 131–141, a little cool in the shade as FS 36375 is; outside
in the sun on the Sufa's left rail 170–175 / 167–170 / 171.

Before (left) and after (right), with no stores, from the 3D cockpit looking back:

![F-16D Barak looking back left from the 3D cockpit, before and after](img/f16_railcaps_back_barak.jpg)
![F-16I Sufa looking back right from the 3D cockpit, before and after](img/f16_railcaps_back_sufa.jpg)

From outside, side on and from behind the left wing:

![F-16D Barak side on, before and after](img/f16_railcaps_side_barak.jpg)
![F-16I Sufa side on, before and after](img/f16_railcaps_side_sufa.jpg)
![F-16D Barak's left wingtip rail from behind, before and after](img/f16_railcaps_quarter_barak.jpg)

### 1.6 Tail numbers (2026-11-19)

Each jet shows its own tail number (the user, 19 November 2026: "other planes shouold have different tale numbers"):
the player's jet its `number`, every other jet (the AI's, the mission's other units, the jets parked at the bases)
one of its own, never the player's, and no two the same. The model's texture holds no number;
`shared/aircraft/tail_number.gd` draws it on each model with a tail file beside it (`<model>.tail.json`):

| field | what it holds |
|---|---|
| `number` | the player's jet's number (Modern IAF's unit record shows the same, its `tail`) |
| `others` | the other jets' numbers, real ones from the sources, in the order the jets take them |
| `bases` | per base (its ICAO), the numbers its parked jets take when its squadrons are not the player's: real ones of its own squadrons, in order |
| `squadrons` | per squadron (`squadron`), its jets' numbers (`tails`) and the `marks` they wear in place of the model's: its number's style and place and its art (the Barak's 109 and 105) |
| `jets` | per number, what that jet alone wears besides its squadron's marks: its own `name` (the text) and its `marks`, the painted name and the kill marks (the Baz's; a two-seater's or another fleet's go the same way) |
| `marks` | each place a number is painted: `foot` (y, z of the middle of the number's foot in the model's frame, m), `height` of a digit, `pitch` from one digit to the next, `x` (how far in and out from the centre plane the decal reaches on each side), `colour`, `digits` (how many of the number's last digits; all if absent); a mark on a surface seen from both sides (a thin fin) has instead `foot` [x, y, z] on the left side and `normal` [x, y], the face's outward normal there; `atlas` another digits' atlas; `art` a picture (a squadron's painted art) in place of the number, `foot` the middle of its bottom edge, its width from the picture's shape, `colour` only to tint it; `fade` 0 lays it all round instead of on the faces looking out (the Baz's dark radome); `inner` puts the mark on the inner face of each of two fins (the Baz's bands); `region` [x, y, width, height] is the part of the picture that is the mark (pixels: one picture holds a fleet's names); `sides` [-1] puts it on the left side alone |

Each mark is two decals (Godot `Decal`), one a side, projected onto the faces looking out on that side (`normal_fade`
0.5), so the far side of the fin stays clear; the number reads front to back on the left side, as on the real jet. On
a flying model (`AircraftModel.create`) the decals hang on its root frame, so they turn with it as it sits nose up on
its wheels (§1.1). A mark with a `normal` is a quad on each side instead, 5 mm off the face and seen
from outside only: a decal would draw on both sides of a one-surface fin, mirrored on the far one. A mark fades out
from 1.2 km (`FADE`; a digit is under a pixel there). The digits are ours (`tools/f16/digits.py`, a rounded sans
traced from 846's 8, 4 and 6; the other digits drawn in the same hand), in one atlas,
`shared/extra/models/tail_digits.png` (0 to 9, white on clear); 109 Squadron's thin ones (`tail_digits_thin.png`,
`digits.py ... thin`, measured on 034's: 0.12 m wide and 0.024 m strokes for 0.31 m, a 0 with straight sides). A
mark's texture is the number set from the atlas on clear white, coloured by the mark's colour. An `art` mark's texture
is its picture as it is (`shared/extra/models/f16/art/`, ours: SVGs drawn over the photos, `render.sh` makes the PNGs
at 4 mm a pixel; with the mirrored copies and mipmaps about 4 MB of video memory); on the right side it is mirrored,
so the paint faces forward on both sides as on the jets (034's eagle faces the nose on its left side, 027's on its
right).

Which jet shows which number: `AircraftModel.create(plane, type, on_ground, tail)`, `tail` 0 the player's jet (the
flight scene, the hangar's turntable, the front end's model view), k ≥ 1 the k-th other jet's number in the list,
`NEXT` the next one in this flight (`TailNumber.next`, one count per model, started again at each flight). The AI's
jets (`ai_flights.gd`), the mission's other units of a model with a tail file (`terrain_view.gd`) and the jets parked
at the bases (`base_furniture.gd`, decals over the parked jets' merged mesh; each keeps its number by its place when
its base is drawn again) each take the next, in the order the flight makes them; the TSD target window numbers its units in their order. A base with its own list (`bases`, the ICAO `airbases.gd`
passes) numbers its parked jets from that list instead, with its own count. An AI jet keeps its k on its entity
(`tail`): after the FlyTSD's Fly the jet taken over keeps its number in the player's hands, and the player's old jet,
given to its brain or left falling, keeps the player's number.

Only real numbers are drawn (the user, 19 November 2026: "make sure the planes numbers you choose are real"): the
numbers of jets of that type in service, with their squadrons, from f-16.net's airframe
databases[^f16net-idfaf][^f16net-f35i], checked against photographs where Commons has one. Written-off, stored and test-centre jets are left
out. The Baz's list holds two types, F-15C and F-15A (below). The rule for which number a jet takes:

1. the player's squadron's numbers, in number order;
2. then the base's other squadrons' numbers of the same type;
3. then the type's other real numbers (other bases, or the squadron open in the source);
4. past the end of all of them the list starts again (`number()`): no number is made up.

A base whose parked jets belong to another squadron (Hatzerim's Sufas, 107 Squadron) has its own list in `bases`; its
parked jets take that list from the start, and the flying jets reach those numbers only after step 3.

| jet | the player's | the others' (real; how many known) | drawn today |
|---|---|---|---|
| F-16I Sufa (`f16i.tail.json`) | 846 of 201 Squadron, Ramon | Ramon: 201 Squadron's 22 others (201, 808 to 892)[^c-sufa201], then 253 Squadron's 27 (253, 404 to 488)[^c-sufa253], then 119 Squadron's 20 (403 to 499, 839)[^c-sufa119]; Hatzerim (`bases` LLHB): 107 Squadron's 25 (803 to 898)[^c-sufa107] | Ramon's parked (up to 12) and the AI's: 201 Squadron's numbers alone cover them; Hatzerim's parked (up to 6): 107's |
| F-16D Barak (`f16d.tail.json`) | 034 of 109 Squadron, Ramat David (Block 30)[^c-barak034], upgraded to Barak 2020 as every IAF F-16C/D[^he-f16] (the user, 19 November 2026: "Keep the 034 as Barak 2020") | Ramat David: 109 Squadron's 20 others (022 to 088, Block 30)[^c-barak109], then 105 Squadron's 25 (603 to 687, Block 40)[^c-barak105]; then 612, its squadron open (f-16.net's last unit for it, 110 Squadron, closed in 2017[^w110]) | Ramat David's parked (up to 4) and the AI's: 109's numbers alone cover them |
| F-35I Adir (`f35i.tail.json`) | 937 of 116 Squadron, Nevatim | 116 Squadron's 13 others (930 to 967), then 140 Squadron's 23 (901 to 983)[^c-adir], then 117 Squadron's 2 (904, 909), then 10 delivered jets whose squadron is open (947 to 992); all three squadrons at Nevatim | Nevatim's parked (up to 5) and the AI's: 116's numbers alone cover them |
| F-15C Baz (`f15c.tail.json`) | 802 "Panther" of 133 Squadron, Tel Nof | 133 Squadron's 12 others (658 to 698, 848), then 106 Squadron's 15 (505 to 583, 810 to 840), each with its own name (modern-iaf/docs/research/f15baz.md §2.6) | Tel Nof's parked (4) and the AI's: 133's numbers alone cover them |

The Sufa's number stands on the fin in black and on each intake in dark blue, as on 846; the decal on the intakes
reaches out 0.7 m at most, short of the chin pylon and the pod on it.

The Barak wears its squadron's markings, by its number (`squadrons`; the user, 19 November 2026: "Fix the Barak
problem. Make sure the tail art match"). The FlightGear livery's 547 of 101 Squadron is a real Barak's number, but a
single-seat F-16C's (Block 40, USAF 90-0874)[^f16net-idfaf], and 101 Squadron
flies F-16Cs only[^w101]. Ramat David's F-16Ds fly with 105 and 109 Squadrons; the player's is a 109 Squadron jet,
034, whose left side a clear photo shows[^c-barak034]. The markings were measured on photos laid onto our fin (four
corners of the fin, the photo's perspective taken out; about 0.1 m, inferred) and drawn by us:

| squadron | number | art |
|---|---|---|
| 109 "The Valley" (034[^c-barak034], 027[^c-barak027]) | thin black digits low on the fin under the eagle: 0.31 m tall, 0.185 m apart, foot 1.04 m up and 4.91 m aft of the model's origin | a pale sand eagle across the fin's middle, its far wing raised and its near wing spread, head and talons forward (1.15 × 1.3 m); near the tip the squadron's badge, a red disc 0.28 m across with a light rim, a white crescent and a dark eagle (`art/f16d_109.svg`) |
| 105 "Scorpion" (682[^c-barak105], 667[^c-barak667]) | bold black digits low at the leading edge: 0.42 m tall, 0.25 m apart (our default digits; 682's of 2021 show stencil breaks, 667's of 2010 none) | a pale sand scorpion, its claws forward and down, its tail's segments up the trailing edge to the sting under the tip; below the sting the squadron's badge, an upright oval with a white rim (`art/f16d_105.svg`); a red chevron edged white on each side of the tail box under the fin, pointing forward, flatter than the jets' to fit our shorter box (0.39 × 0.15 m; `art/f16d_105_chevron.svg`) |

The model's fin is plain: `tools/f16/barak.py` (`fin`) paints the livery's 101 Squadron art (its skull, badge, red
disc and stripes) and its 547 over and repaints the fin and rudder as on 034: tan, grey-green over the top from
about 2.8 m up at the leading edge, dipping under the badge's aft half to 2.45 m at the trailing edge, and a sand
dome on the root's aft half, over the livery's panel lines. Every Barak shows that fin under its own squadron's art. 612, its squadron open, shows the number alone.
The pale sand is the colour of the photos' eagle and scorpion against the fin's sand in the same light (027: the
same; 034 and 682: a little lighter and greyer), sRGB (0.88, 0.81, 0.72).

The Adir's is low-visibility pale grey, the whole number on each side of the nose and again low on each fin's outer face, just above the root and ahead of the rudder hinge
(quads: the fins are one surface; docs/f35i.md §5.2).

Every single-seat Baz wears its own Hebrew name on the nose, beside its number, and its kill marks, on the left side
alone (`jets`; the user, 24 December 2026: "in baz it also should change the plane name"). The names are our own
drawing, `tools/f15baz/names.py`: Hebrew script from a font file (the script's argument; by default Gveret Levin, SIL
OFL, https://github.com/google/fonts/tree/main/ofl/gveretlevin, kept outside the repo), leaning forward with
the line rising aft and every letter clear of the next, its strokes widened by a round outline to the weight the photos
show, set per jet at the size, place and shade of blue its photo shows, or at the fleet's usual place where no photo is
clear enough to measure. All are in one picture, `names.png` (white on clear, 1.5 mm a
pixel, 1024 × 2806); the game keeps it in main memory and makes a texture of the names of the jets it draws only
(about 0.5 MB each). The kill marks are parts of 802's row, `kills.png`: one to four roundels, or the forward half of one
for a shared kill. The script writes the `jets` block too. Which jet has which name, and what proves it:
modern-iaf/docs/research/f15baz.md §2.6.

The Baz's others include F-15As, although the model is an F-15C: 133 Squadron flies them, they carry the same upgrade
as the F-15Cs, and photos show the same outside (modern-iaf/docs/research/f15baz.md §2.6).

Check: `modern-iaf/tests/test_baz_model.gd` (every Baz listed wears its own name, on its left side alone, unmirrored; no
number, name or drawing twice), `tests/godot/test_sufa_model.gd` (the player's jet 846, the AI's other numbers, none twice; the FlyTSD's Fly;
every listed number drawn once, then the first again, no ranges; Hatzerim's parked jets take its list; the Barak and
the Adir draw theirs; a 109 Barak wears 109's art, mirrored on the right, a 105 Barak 105's and its chevron, 612
none), `modern-iaf/tests/test_sim_look.gd` (Ramon's
parked Sufas, each its own number) and `modern-iaf/tests/test_hangar.gd` (each unit record's tail the number drawn on
the player's jet).

## 2. Rebuilding the F-16D

You need Blender 4 or 5, `basisu` (`brew install basis_universal`), a FlightGear F-16 checkout and your converted
install (`tools/setup-cli.sh`):

```sh
git clone --depth 1 https://github.com/NikolaiVChr/f16.git /tmp/f16
blender -b --python tools/f16/rig.py -- /tmp/f16 assets/converted/planes/f16/f16_h.gltf shared/extra/models/f16/f16d.glb barak
blender -b --python tools/f16/rig.py -- /tmp/f16 assets/converted/planes/f16/f16_h.gltf shared/extra/models/f16/f16i.glb sufa
python3 -I tools/f16/digits.py shared/extra/models/tail_digits.png   # the tail numbers' digits (§1.6)
python3 -I tools/f16/digits.py shared/extra/models/tail_digits_thin.png thin   # 109 Squadron's thin digits
shared/extra/models/f16/art/render.sh   # the squadrons' art, SVG to PNG (rsvg-convert)
```

`F16D_FAST=1` skips the occlusion bake (about 1 minute) for quick geometry tries. `F16D_DEBUG=1` prints every
object's bounds. The scripts use `tools/plane/kit.py` (`import_ac` reads FlightGear's AC3D files) and
`tools/plane/glb_ktx2.py` (the KTX2 pass).

The build is the F-16 base plus one variant layer, in `tools/f16/`:

| file | what it holds |
|---|---|
| `rig.py` | the entry: loads the base and the layer named by the last argument |
| `base.py` | the F-16 base: every step below, and the paint tools the layers share (`recolour`, `texels`, `camo_weights`, `skin_bvh`, the FS colours) |
| `barak.py` | the F-16D Barak layer: the GE F110 nozzle, three spine vents, the Barak's colours (`livery`, constants `BARAK`, `BARAK_Z_CAMO`), the fin as 034's (`fin`, `BARAK_FIN`, §1.6), the matte paint (`MATTE`, as the Sufa's) |
| `sufa.py` | the F-16I Sufa layer (§1.3, docs/f16i.md §8.1): FlightGear's CFTs and P&W F100 nozzle, two taller spine vents, the nose and tail-box fairings (`nose_fairings`), 846's fin art (`fin_art`) |
| `sufa_paint.py` | the Sufa's paint: the camouflage, colours and small details as drawings, the UV atlas and its maps (§1.3) |

The air intake's duct and the fan (`base.py` `duct`) have their own material on both jets: a warm off-white, as
on photos of F-16 intakes[^f16duct-denmark][^f16duct-hill], its occlusion the sky's light left at each depth behind
the lip, pale at the lip and black at the fan (the rule of the F-15's, docs/f15i.md §7.1).

A layer is a module with `SPINE_VENTS` (the spine's vents), `MATTE` (added to the paint's roughness), `nozzle()`,
`fg_parts(body)` (its FlightGear parts, added before the two-seat stretch so they stretch with the skin),
`own_parts(body)` (parts made on the finished airframe) and `livery(albedo, skin)`. Another F-16 variant is another
such module: copy `barak.py` and change what differs. The two-seat stretch is in the base, so a single-seat
variant needs it made a layer setting first.

The steps:

1. imports `f16.ac` (FlightGear's single-seat F-16C) and the layer's nozzle and parts (`nozzle`, `fg_parts`), and
   drops the parts the game draws itself (flames, lights, USAF markings);
2. makes it two-seat: everything above the canopy sill between the front seat and the fin root is stretched so the
   canopy ends 0.95 m further aft; a second tub, seat and pilot go 0.98 m behind the first; rebuilds the canopy's
   centre bow, takes out the single seater's bulkhead and opens the rear cockpit (`canopy_bow`, §1); adds the
   centreline pylon;
3. moves it 1.05 m aft so its wing lies on the original's wing;
4. moves each pylon onto the original's station and compresses the oleos so the wheels touch at `height`; caps the
   wing pylons' open tops and lays the pylons and the wingtip rails out on their own place in the livery
   (`store_paint`, §1.5);
5. opens the main gear doors for LdgDr and closes the nose door for LdgDrUp;
6. builds the IAF dorsal spine (`dorsal_spine`, constants `SP_*`): rounded-box sections every 0.1 m, lofted over
   the fuselage and flared into it. Its front is the canopy glass's rear edge, an arch 0.38 m wide whose top is
   0.945 m, so the glass runs on into it. It widens to 0.68 m by 1 m aft of the glass, eases down to 0.878 m and runs
   level from there to its end: 0.40 m wide under the fin, ending in a round cap 0.08 m aft of the nozzle's exit,
   with a dark floor over the nozzle. The layer's dark vents (`SPINE_VENTS`) sit on each side ahead of the fin: three
   on the F-16D, two taller ones on the F-16I, whose `own_parts` adds a blister and a fairing on each side of the tail
   box and the nose fairings (docs/f16i.md §8). Before that (`lower_fin`)
   FlightGear's fin and rudder are stretched down 0.27 m (`FIN_DROP`, `fin_z`; the rudder's hinge with them), their
   tip kept, and its tail root fairing is squashed to meet them: FlightGear's fin root is level with the canopy's
   top, where on the real jet the canopy stands 0.25 m above the fin's root and the spine; its fin tip is right
   (4.90 m above the static ground; the F-16's published height is 4.88 m). The spine has its own UV island (`SP_ISLAND`, 78 px per m: a plain grey
   rectangle of the livery that no other face uses, above the inner canopy frame's UVs). `spine_island` paints it
   from the livery of the fuselage round it, unfolded at its true size: each section's arc is laid on the fuselage
   top from foot to foot, going out from each foot and folding back over the top (a mirror fold on each side, at
   a quarter of the arc's excess over the foot-to-foot width), so the panel lines and rivets keep their size and the
   paint runs on unbroken at the foot (the fuselage's own UVs, spread over the section's arc, about twice the width
   under it, would stretch the panel lines and rivets to twice their height). The fuselage faces it covers are removed; FlightGear's aft light inside it is dropped; the blade antenna
   and the formation light are set onto it;
7. joins the parts, puts each origin on its hinge, adds the helpers; adds the canopy's actuator as two nodes, the
   body's origin on its foot and the rod's at the bow (`canopy_strut`, §1.2 "The canopy's actuator");
8. sets the wing roundels (`wing_roundels`, constants `ROUNDEL_ART` and `ROUNDELS`): the livery's roundel above the
   left wing near the tip is painted over with the colours round it, and its art is drawn as a circle at each IAF
   position. Above each wing it sits on the fixed panel forward of the flaperon, mid-chord, 43 % of the way from the
   fuselage side to the tip rail, 0.53 m across. Under the left wing it mirrors the livery's own roundel under the
   right wing. A ray cast onto the skin finds each position's texels. Photographs: SOURCES.md, change 8;
9. paints the livery by the layer's `livery`. The Barak's (`barak.py`, constants `BARAK`, `BARAK_Z_CAMO`; the
   Sufa has its own paint, `sufa_paint.py`, §1.3): FlightGear's brown, sand and pale green become the tan, sand and grey-green measured on
   photographs of IAF F-16Ds (§1.2, "The colours against photographs"); its pale green is nearly its grey, so above the strakes (0.15 m) and on faces
   looking up both become the green, and underneath the grey stays FS 36375. The stabilators' tops, grey in the
   livery, get our camouflage pattern (`camo_weights`) in the same colours;
   Then the pylons' and rails' place (`STORE_ISLAND`) is painted FS 36375, as the underside;
10. makes the maps: occlusion baked in Cycles, a normal map from the livery's thin dark lines (panel lines, rivets),
   roughness from the lines and the occlusion, plus the layer's `MATTE`;
11. exports the glb and re-encodes its textures as KTX2.

## 3. Checks

- `tests/godot/test_detailed_models.gd` (run by `tools/test.sh`): with the switch off the F-16 is the original
  model; with it on the detailed model loads once, has LODs and its textures, has every node of the original,
  keeps the helpers within 1 cm, has pylon or rail geometry at every store station (5 cm; tip rails 12 cm), has the
  IAF dorsal spine (its top level within 4 cm from behind the canopy to the fin, 0.20 to 0.32 m under the canopy's
  top, flat across), has every mesh inside the original's bounds + 1 m, has every part touching the body,
  has the afterburner ring on the nozzle's exit, animates (gear, doors, speed brakes, flaperons), and flies as the
  player's and the AI's jets in mission 231.
- `tests/godot/_model_shot.gd` (needs a window): real renders from outside, Original and Detailed, airborne with
  stores or on the ground. Pictures go to `assets/converted/research/f16d/` (`spine_close`, `spine_side` and `centre_pylon` for the dorsal
  spine and the centreline pylon). Run it through `tools/godot_window.sh`.

## 4. Open

- The Sufa's other antenna changes and 201 Squadron's real badge (docs/f16i.md §10).
- The livery's fuselage sides are stretched (FlightGear's UVs project from above and below). The spine's aft sensor
  is not modelled.
- Where the livery's old roundel was, near the left wing tip, the paint is a smooth blend of the colours round it:
  its panel lines and rivets are gone over 0.5 m.
- The canopy glass is plain tinted glass.

## 5. Detailed stores

With Models Detailed the stores below are FlightGear models (the F-16's; the Soviet ones the MiG-21bis's and the
MiG-29 9-12's) (`shared/extra/models/stores/<name>.glb`; sources,
authors and changes in `SOURCES.md` there). They show on every jet that carries them, on the pylons and in flight
(a missile flying, a bomb falling), and in the Reference viewer. The other stores keep their original models.

| game store (bdb name) | detailed model | triangles (original) |
|---|---|---|
| AIM-9D, AIM-9L, AIM-9M; the SA-13's missile | AIM-9M | 3 158 (≈ 300) |
| AIM-7B, AIM-7F, AIM-7M; Shrike | AIM-7F | 951 |
| AMRAAM | AIM-120B | 1 344 |
| AGM-65 | AGM-65D | 2 767 |
| AGM88 | AGM-88 | 1 631 |
| MK-82, MK-83, MK-84 | MK-82, MK-83, MK-84 | 4 319, 4 377, 4 409 |
| MK-82L | GBU-12 | 5 699 |
| MK-83L, MK-84L | MK-83 / MK-84 with the GBU-12's Paveway II kits (a GBU-16 / GBU-10 look; inferred) | 6 002, 6 050 |
| CBU-87, CBU-97 | CBU-87 (simplified from 23 500) | 4 890 |
| 2700LB, 2100LB (the F-16's tanks) | 370 gal, 300 gal tanks in the IAF livery's paint, greyed to the IAF tanks' grey (`PAINT_TANK`) | 2 102, 2 014 |
| 4006LB (Modern IAF's 600 US gal tank, `weapons/sufa/f16ftk600_m.gltf`) | 600 gal tank (5.736 m by 0.830 m) at the real 6.058 m by 0.828 m, painted by `tools/stores/store_paint.py` (as is Modern IAF's 370 gal tank, `f16ftk370.glb`; the 1998 game keeps `f16ftk.glb`) | 2 086 |
| 2002LB (Modern IAF's 300 US gal centreline tank, `weapons/sufa/f16ftk300_m.gltf`) | 300 gal tank at FlightGear's own size (4.515 m by 0.918 m by 0.594 m) and origin, in the tanks' grey | 2 014 |
| ECM | AN/ALQ-131 | 1 284 |
| FLIR | AN/AAQ-13 (LANTIRN) | 938 |
| Litening (Modern IAF's targeting pod, `weapons/sufa/litening_m.gltf`) | AN/AAQ-28 (Litening AT) at the real 2.20 m by 0.406 m, on the FLIR pod's place, painted by us (§5.7) | 2 059 |
| LANTIRN navigation pod (Modern IAF's, `weapons/sufa/lantirn_m.gltf`, `lantirn.glb`) | AN/AAQ-13 at the real 1.99 m, on the FLIR pod's place, painted by us (§5.7) | 938 |
| AIM-9X (the Sufa's, ours) | AIM-9X | 7 766 |
| GBU-31, BLU109 (the Sufa's) | GBU-31 | 2 944 |
| GBU-38 (the Sufa's) | GBU-54 (the laser JDAM: a GBU-38 with a laser nose) | 3 208 |
| BLU109 (the GBU-31(V)3) | GBU-31, slimmer to the BLU-109's 370 mm | 2 944 |
| GBU-32 (the Sufa's, the F-35I's) | GBU-31 at the GBU-32's 3.035 m | 2 944 |
| PYTH-5, GBU-39 (with its BRU-61/A rack), POPEYE | ours (§5.6) | 1 060, 840 (+ 492), 888 |
| AA-2 (and "Rockets", which shares its model) | R-3S (MiG-21bis) | 3 558 |
| AA-8 | R-60M (MiG-29 9-12) | 1 601 |
| AA-10 | R-27R (MiG-29 9-12) | 1 050 |
| AA-11 | R-73 (MiG-29 9-12) | 1 160 |
| R-27R, R-73 (Modern IAF's) | the same two at their real 4.08 m and 2.93 m, hung by the body's top | 1 050, 1 160 |
| 3500LB (the MiG-29's tank) | PTB-1500 (MiG-29 9-12) | 640 |

Kept original: the Hawk SAM's missile (it shares the AGM-88's model; `weapon_db.gd` marks it `detailed: false`),
the rocket pod (FlightGear's LAU-68 has 7 tubes, the game's box 19), the SA-8's Shafrir and every store with no open
model (Python 3 / 4, Shafrir, Walleye, GBU-15, M117, RBK-500, the AA-6, AS-14 and AS-16, the other jets' tanks). The
MiG-23's 2800LB tank shares the F-4's tank model (`f4ftk`), so it keeps the original, as the F-4's tank does.
The SA-13 and the Shrike show the detailed AIM-9 / AIM-7, as they showed the original AIM-9 / AIM-7. The Sufa's
records without an original model of their own (weapons.md §13) name ours (`weapons/sufa/…`); with Models Original
`util/gltf.gd` `STAND_INS` draws the original AIM-9, MK-84L, MK-82L, MK-83L, Python 4 and MK-82 (the GBU-39, at
0.8 scale) in their place; Modern IAF's Litening has the FLIR pod's original as its stand-in.

### 5.1 How they fit the game

The game reads no geometry from a store's model: its rack slots come from the original's `pilon` helper
(`player_weapons.gd` `_pilon_of` reads the original file), its station from the jet, its trail from its length. The
detailed model is built onto the original's frame (`tools/stores/build.gd`):

- scaled uniformly to the original's length, its middle on the original's middle;
- its axis (the mean of its nose's and its tail's centroids) on the original's axis; the tanks and pods (whose
  FlightGear mounts stand above the body) with their top on the original's top, where the pylon meets them;
- the laser bombs at their plain bomb's scale, so they keep its girth and are 41–47 % longer than the original's
  (which has the plain bomb's length), as the real ones;
- the Litening at its published size (`build.gd` `len` 2.20 m, `girth` to 0.406 m across: Wikipedia, "LITENING",
  https://en.wikipedia.org/wiki/LITENING), its top on the FLIR pod's top; FlightGear's pod (2.241 m by 0.404 m) has no
  mount of its own, so its body hangs straight from the chin station's lugs.

So loadouts, release points, arming screens (2D icons) and CCIP stay as they are. Across the axis the detailed
models keep FlightGear's proportions: their fins differ in span from the original's by up to ± 13 cm.

### 5.2 Loading and drawing

- The store models hang under the jet's `StoresMount` (`AircraftModel.stores_mount`, `PlayerWeapons.mount`), which
  follows the airframe as it sits on its oleos on the ground (`Sit1` / `Sit2`), so a store stays on its pylon there.
- `Gltf.STORES` maps the original's file to the detailed one; `Gltf.object(path, allow_detailed)` opens it with the
  switch on. With the switch on, every detailed store is in the mission's model list
  (`TerrainPreload.mission_models`): worker threads parse them with their LODs on the mission screens, and the
  flight waits for them as for the mission's other models. Their materials draw both sides of each face (one more
  shader variant than the original stores'); the jets and their stores enter the scene at the spawn behind the
  loading screen, where Godot compiles the pipelines (rendering.md §1.6).
- LODs: Godot's runtime LODs (`ImporterMesh.generate_lods`, 2–7 levels down to a few percent); beyond
  `PlayerWeapons.STORE_LOD_M` (800 m, past the F11 weapon view's 700 m fly-by) the original model draws instead
  (`visibility_range`).
- Textures: one 512 px JPEG per store in the glb (the F-16s' chin pods have three larger ones, §5.7), compressed to BC1 at the parse (`Image.compress`, the CPU encoder,
  ≈ 3 ms each): ≈ 3 MB of video memory for the first 16, against ≈ 23 MB uncompressed.
- Cost (estimated, not measured): an F-16 with nine detailed stores draws ≈ 20–35 k more triangles close up, a few
  thousand at a distance (the LODs) and the original's few hundred beyond 800 m; one draw per store and texture as
  before. Files: 5.2 MB in the repo (47 models; the five Soviet ones 0.65 MB, ours of §5.6 0.6 MB).

### 5.3 Rebuilding the stores

```sh
git clone https://github.com/NikolaiVChr/f16.git /tmp/fg/f16 && git -C /tmp/fg/f16 checkout ef4f192
git clone https://github.com/l0k1/MiG-21bis.git /tmp/fg/MiG-21bis && git -C /tmp/fg/MiG-21bis checkout 9ca6f5b
git clone https://github.com/Mercenary-Mercury/MiG-29_9-12.git /tmp/fg/MiG-29_9-12
git -C /tmp/fg/MiG-29_9-12 checkout d4a299b
IAF_DEFAULT_SETTINGS=1 godot --headless --path iaf-reborn -s ../tools/stores/build.gd -- /tmp/fg "$PWD/assets" [name …]
```

`STORES_STATS=1` prints each model's and each original's measurements and writes nothing.

### 5.4 Checks

- `tests/godot/test_detailed_models.gd`: every detailed store has its original's length (± 3 %; the laser bombs
  longer), its axis within 6 cm of the original's or its top within 2 cm, LODs, BC1 textures and the original as its
  far LOD; the Hawk keeps the original.
- `tests/godot/_stores_shot.gd` (needs a window): Original / Detailed pictures of loadouts on the F-16, F-15 and F-4
  on the ground, a Mk-84 falling and an AMRAAM in flight; the Mission Creator's MiG-29 and MiG-23 with the Soviet
  stores and an AA-10 in flight; the Sufa and the F-35I with the Python 5, GBU-39 racks and GBU-32, the F-15 with
  a Popeye and our stores with no record beside it, a Python 5 in flight.
- `test_detailed_models.gd` also checks the GBU-39's rack: its real 3.63 m, centred on the four slots, its bottom on
  the bombs' tops, the four bombs drawn under it, drawn to 800 m only.

### 5.5 Open

- The weapon's roll is not tracked: a near-vertical bomb turns 90° in roll (`_orient`'s up vector), as the original.
- The stores keep FlightGear's single 512 px colour texture (no normal or roughness maps; the chin pods have both, §5.7); the AIM-9D and AIM-9L show
  as the AIM-9M.
- A released GBU-39 shrinks to 0.8 of its real size: the record's `scale` (`modern_weapons.gd`, for the MK-82 it
  borrows with Models Original) applies to the weapon in flight, not on the pylon.

### 5.6 Our own stores

No open model exists for the Python 5, the GBU-39, its BRU-61/A rack, Modern IAF's TER-9/A and BRU-57/A racks, the Popeye, the GBU-28, the SPICE kits or the Spike NLOS
(graphics-research.md §3.13; the FlightGear F-22's GBU-39 is GPL-2.0-only and marked "By FGUK's Davinci F-35", an
unverified source). `tools/stores/build.gd` builds them from shapes in `tools/stores/ours.gd` (`parts()`): bodies of
revolution with colour bands, fins and boxes, flat colours (no texture), each surface its own material. The lengths,
diameters and spans are the published ones (`shared/extra/models/stores/SOURCES.md`); the profiles, fin planforms, bands
and colours are measured by eye on photos (inferred). Fitted as the FlightGear stores (§5.1): the Python 5 at the
AIM-9's scale on the Python 4 (3.05 m against its 3.06 m), the GBU-39 at the MK-82's scale on the MK-82, the Popeye to
its original's length (4.69 m, the real one 4.82 m).

| model | what it shows | differs from the real weapon (photos) |
|---|---|---|
| `pyth5` | shallow glass dome, two rows of four delta canards (X) right behind it, four long-chord rear wings (X) each with a trailing control surface, rail hangers; grey, darker guidance section, bare motor with red bands. Measured on a top-view photo: canard root chords 0.21 / 0.34 m, rear wing root 0.45 m plus 0.23 m of control surface; spans from the published 640 mm (inferred, the photo does not show X or +) | 16 surfaces against the 18 Wikipedia counts (open); no markings or rivets; the dome is dark glass (the real one clear, its seeker inside) |
| `gbu39` | long ogive nose, squarish (flat-sided) section, dark grey with a yellow band and a darker tail section, the folded wing pack on top, four tail fins (X) | its section is a rounded square (the real one has flat panels and a flat top); no lugs or stencils; wings folded only |
| `bru61` | squared beam with a keel below, at its real 3.63 m, the four bombs under it in two side-by-side pairs, fore and aft (`PlayerWeapons.RACK_PAIR`, inferred from the photos) | drawn only with Models Detailed over a station of four GBU-39s (`Gltf.RACKS`, `PlayerWeapons._rack`). The bombs are drawn there, not at the game's slots (4 m apart fore and aft, `BOMB_STATION_LENGTH`); each is still released from its slot, about 1 m from where it was drawn. No ejector pistons or sway braces |
| `ter9`, `bru57` | Modern IAF's racks of three Mk 82 (TER-9/A) and two GBU-38 (BRU-57/A), drawn over a station of those stores (`Gltf.OWN_RACKS`, `stores.gd` `rack_layout`): grey beams and ejector housings | sizes inferred (no published dimensions found), set by the bombs they carry |
| `gbu28` | the GBU-28 at its real 5.82 m (the MK-84's scale, on the MK-84L it stands in for): a slim grey Paveway III guidance section with a small dome and four canards (X), a long taper onto the olive BLU-113 body (368 mm) with a yellow band, a grey tail cone with four broad wings (X), two lugs; measured on the USAF photo of an F-15E releasing one | the wings' span is open (by eye); no stencils; wings shown open, as released |
| `popeye` | glass dome (dark, the real one gold-tinted), small fins (X) behind the nose, long-chord swept tail fins (X), yellow band | no datalink pod or fairings; the original's length |
| `spice1000`, `spice2000`, `spikenlos` | SPICE kits on the Mk 83 / Mk 84 (canards, mid-body strakes on the 2000, folded wings under the 1000, tail fins); Spike NLOS with its dark dome and long pop-out wings | `spice1000`: the `SPICE1` record's (weapons.md §13), its wings folded also after the release; `spice2000`: the `SPICE2` record's (Modern IAF's F-16s on stations 3 / 7 and 4 / 6, `modern-iaf/data/db/units/f16i.json`); `spikenlos`: no record uses it (real-weapons.md §1.8); lengths inferred from photos (open) |

Modern IAF's Python 4, EL/L-8222 and Pathfinder are Blender models (`tools/stores/own_stores.py`, on the parts of
`tools/enemy_models/missiles.py`): flat colours in one small palette texture, one material each (the Pathfinder then painted, §5.7). The sizes are published
([SOURCES.md](../shared/extra/models/stores/SOURCES.md)); the rest is read off photographs.

| model | what it shows | open or inferred |
|---|---|---|
| `pyth4` (3.00 m, 1 644 triangles) | the milky dome with its grey collar, two close rows of swept canards (X), the pair of upright roll fins, the bolted clamp, the ringed motor, a strake ahead of each swept rear wing. Matched to a photograph of a round on Baz 957 from the same camera, solved from the fins' tips and the body's edges: the second canard row reaches 0.35 m from the axis, so the published 0.50 m span is the X's width across | the rear wings take the same 0.50 m; in the photograph, blurred there, they reach further, 0.43 m from the axis against 0.35 m (open). No stencils |
| `ell8222` (2.40 m, 896 triangles) | the long white box with a rounded top, two lugs 14 in apart, the connector, the fasteners, the belly's step up near the aft end, the dark forked radome | from one small picture in the maker's data sheet. The radome forward and the 0.24 m side upright are inferred. No lettering |
| `pathfinder` (1.98 m by 0.248 m, 998 triangles) | the slim grey cylinder, its nose cut flat round a square amber window, the dark ring, the tapering tail, the deep plain pylon up to the intake | from photographs of Taiwan's F-16As; the pylon's depth and the stations along the pod are inferred, and so is the same pod on the Barak |

The GBU-32 and GBU-31(V)3 reuse the FlightGear GBU-31 (`build.gd` `k`, `girth`): the GBU-32 scaled to 3.035 m, so
its Mk 83 nose is the Mk 84's rounder one; the GBU-31(V)3 at 3.774 m and 0.804 of its girth, so its tail kit is
slimmer too, and it keeps the Mk 84's ogive and band (the real BLU-109 has a narrower nose).

### 5.7 The chin pods' paint

`tools/stores/store_paint.py` paints Modern IAF's three F-16 chin pods: `litening.glb`, `lantirn.glb` and
`pathfinder.glb`. The shapes stay FlightGear's (the Pathfinder's is ours). The tube is drawn unrolled in metres, its two
ends as seen from ahead and from behind, with the drawing tools of the Sufa's paint (`sufa_paint.Sheet`). Each pod has a
colour sheet (2048 × 1024, BC7), relief and roughness (1024 × 512, BC1), about 4 MB of video memory with the mipmaps.
The 1998 game's FLIR and ECM pods keep FlightGear's textures.

| pod | paint and details | photographs |
|---|---|---|
| Litening | dark neutral grey, the turning head a little lighter; two rows of four bare-metal latches a side, the head's round-ended screwed cover, the ring with its catches and green tape, worn yellow support marks, a red mark and two white labels; a pale coated window and a dark blue one in screwed frames | F-16D 678 (its colour, latches and tape) and 027 (its labels); the Gripen's pod and the one on Rafael's stand (covers); US Marine Corps pods (windows, tail grille) |
| AN/AAQ-13 | dark grey-green, the radome lighter and smoother; the amber window in its screwed frame, screw rows on the joints, the red, white and black radiation warning, black and yellow caution labels | F-16I 421 (colours, places of the marks); F-15E pods (joints, window, warning) |
| Pathfinder | light grey; joints and screws, the amber window in its frame | none openly licensed; no lettering for that reason |

The warning's headline is the only wording a photograph shows clearly; other small print is drawn as unreadable lines.
The greys are set against the jet's own grey in the same photograph. Left out: the Rafael lettering of the maker's
show pod, since neither jet's pod shows it. The photographs are listed in
[SOURCES.md](../shared/extra/models/stores/SOURCES.md).

```sh
# after build.gd (litening, lantirn) or own_stores.py (pathfinder)
python3 tools/stores/store_paint.py shared/extra/models/stores/{litening,lantirn,pathfinder}.glb
```

`modern-iaf/tests/_sufa_paint_shot.gd` shows them (scenes `p_right`, `p_right_nose`, `p_left`, `p_left_nose`; the load by
`SHOT_LOAD`), `modern-iaf/tests/_store_pictures.gd` makes the Loadout screen's pictures again.

## 6. The detailed F-15C

The F-15 has a detailed model only on machines where setup made it: the step `models` (docs/setup.md) downloads the
FlightGear F-15 and converts it into `assets/converted/models/f15/f15c.glb`. Its licence (GPL-2.0-only) keeps it out
of our GPL-3.0-or-later repo, but anyone may use and change it, so it is handled like the game's own data: fetched
and converted on the player's machine, never committed or distributed (graphics-research.md §3.7). Without the file
(setup offline, or not run since) every F-15 keeps the original model with Models Detailed.

Measurements taken on the FlightGear F-15 model are committed: points sampled on its surfaces, shapes fitted to
them and UVs into its texture atlas (the F-15I's 3D cockpit uses them, docs/f15i.md §4.1). The model and its
textures are never committed.

| item | value |
|---|---|
| source | Richard Harrison's (Zaretto) F-15C, `github.com/Zaretto/fg-aircraft` `aircraft/F-15` at commit 062cb58 (2020-01-03): 3D model by Enrique Laso, rig by Richard Harrison, cockpit textures by GeneB; GPL-2.0-only (docs/credits.md) |
| download | 9 files, about 17 MB, into `assets/source/f15/` (kept; each checked against its pinned SHA-256): `f15c.ac`, the nozzles, the pilot, the front cockpit, the grey livery, `common.png`, the seat and the IAF patch |
| triangles | 42 400 (original: 7 100); runtime LODs as the F-16D |
| textures | the livery 2048² (JPEG), the gear / nozzle / intake atlas 1024², seat 512², pilot patch 512 × 256; compressed to BC1 / BC3 at the parse, about 5 MB of video memory (24 MB as RGBA8) |
| file size | 3.4 MB |
| livery | the IAF F-15C **802 "Panther"** (פנתר) of 133 Squadron (§6.2): FlightGear's grey F-15C (USAF 80-0007) with its US markings painted out (tail codes, fin-tip bands, fin flash, the USAF crests), tinted to the Baz's bluish grey, and our own markings: roundels on the nose and wings, the name, four kill marks, the tail number on the nose and fins, the Baz bird on the outer fins and 133 Squadron's black band with an eagle's head on the inner fins |
| crew | one pilot (FlightGear's, with the IAF patch) on an ACES II seat in the front cockpit tub |

### 6.1 The conversion

The converter is Rust, in setup itself (`crates/iaf-tools/src/f15.rs`, `iaf_formats::ac3d`; CLI `iaf-convert
f15-detailed <assets>`): it needs no Blender or other outside program, and takes about 2 s. A Godot-side script
(as tools/stores/build.gd) would need a Godot run inside setup; the Rust step runs in the setup wizard's own
pipeline and in tools/setup-cli.sh alike. It:

1. reads `f15c.ac` and keeps the single-seat F-15C: the stores and their rails, the two-seat canopy, the conformal
   tanks, the ladder, the collision hull and the canopy's rivet heads, inner glass, mirrors and lamps are left out
   (the rivet heads alone are 60 000 triangles); the nozzles' 16 petals are ringed as `nozzle-L/R.xml` turns them;
   the cockpit tub, glare shields and ACES II seat come from `f15c-interior-front.ac`, the pilot from `pilot.ac`;
2. turns it into the game's frame (FlightGear: x aft, y right, z up; AC3D files: x aft, y up, z left) and scales it
   by 0.982 to the original's length, its middle on the original's, its main wheels on the original's `height`;
3. moves FlightGear's wing and centreline pylons (SUU-59) so each foot meets StationB / StationH / StationE;
4. splits the moving parts under the original's names — AilerL/R, FlapL/R, ElevaL/R (the stabilators), RuddeL /
   Rudde, SpdbrU (the speed brake), Hook, LdgF/L/R (each leg with its wheel and lights), canopy (frame and glass),
   pilot — each with its origin and `<part>1/2` helpers on f15c.xml's hinge line, the axis turned the original's way.
   The doors that stand open with the gear down (the nose door on the strut, the outer main doors) go to LdgDr opened
   by f15c.xml's angles (110°, 90°) and to LdgDrUp shut; the other doors shut with the gear both up and down and stay
   in the body. FlightGear's other moving extras (wing bend, intake ramps, engine fans, refuelling door) stay still;
5. copies the original's helpers (stations, gun, eye, wingtips, height) and puts EngineL/R at each nozzle's exit,
   EngineL1/R1 above it by the exit's radius;
6. paints the livery (above, §6.2; `ERASE`, `CRESTS` hold the places in the 2048² skin): a painted-out marking is
   filled with the mean of its neighbours until it settles, so the grey runs on smoothly; the skin is tinted
   (`TINT`); each marking (`MARKS`: our PNG, its centre and width in metres on the jet's left, the way the surface
   faces) is projected onto every livery triangle that faces that way within 0.2 m, both sides, each texel sampled
   3 × 3 on its triangles, so it lands by its place on the jet whatever the skin's layout;
7. writes the glb: smooth normals from AC3D's crease angles, one material per texture or colour (canopy glass tinted
   and blended, its material named `canopy_glass`: only Modern IAF's cockpit views read that name, reborn's look is
   the same), the textures as JPEG / PNG inside.

**The cut.** A concave source polygon is cut into triangles that stay inside it (`f15::triangles`, with the `earcut`
crate), in every model `f15::pieces` reads.

### 6.2 The livery: F-15C 802

The detailed F-15 wears the markings of one real jet: **F-15C 802** (USAF serial 80-0122), the first F-15C of the
Israeli Air Force, at Tel Nof since August 1981, named **"Panther"** (פנתר) and in 133 Squadron's markings, with
four Syrian kill marks from June 1982[^airhistory802][^twz]. It is chosen because:

- the original's own F-15 (`f15.png`) has a black fin-tip band with a white emblem over a grey Baz, tail number 808:
  133 Squadron's band, as 802 wears it[^commons802];
- 802 is the best documented Baz with free photos: four CC BY 4.0 photos from 2017 show its nose, name, kills,
  roundel and both fins[^commons802];
- it flew in 1998, the game's year, with the same unit and its 1982 kills.

The photos are from 2017. Whether 802 wore the name, the bird and the band in 1998 is open.

| marking | where (from photos) | size (m) | drawn as |
|---|---|---|---|
| roundel, fuselage | each side under the canopy, centre 4.30 m behind the nose tip and 0.34 m under the canopy sill (its top just under the sill) | 0.57 | white disc, blue Star of David to 0.79 of the radius[^commons802][^commons818] |
| roundel, wings | above and under each wing on the outer panel, 4.9 m from the centre line, mid-chord | 0.60 | the same roundel[^underside][^above] |
| name "פנתר" | the left side alone, behind the radome joint, centre 2.49 m behind the nose tip | 0.47 × 0.20 | blue Hebrew script, our strokes traced over the photo[^commons802] |
| kill marks | the left side alone, above the name, centre 3.09 m behind the nose tip | 4 × 0.19 | Syrian roundels: red, white, black, three green stars[^commons802] |
| tail number, nose | each side, on the left below the kill marks, centre 3.27 m behind the nose tip | 0.29 × 0.15 | blue square-cut digits[^commons802] |
| red emblem | outer face of each fin, at the top | 0.13 × 0.24 | a red crowned drop (its meaning open)[^commons802] |
| bird of prey | outer face of each fin, middle | 0.94 × 1.41 | black line drawing, facing forward, our own simplified one[^commons818][^twz] |
| tail number, fins | outer face of each fin, low | 0.68 × 0.35 | black digits[^commons818] |
| squadron band | inner face of each fin, 2.14–3.09 m above the datum, under a grey tip | 0.95 high | black, a white eagle's head facing forward, our own drawing[^commons802][^underside] |

The sizes and places are measured on the photos, scaled by the roundel (0.57 m) and the radome (2.2 m), within
about 10 % (inferred: the camera angles). The nose roundels are about 15 % smaller than the IAF F-15I livery's of FlightGear
(0.66 m) and 0.2 m higher; the wing roundels are 0.6 m instead of 0.8 m, 0.5–0.75 m further inboard and
0.25–0.4 m further forward. The
upper wing roundels are seen on one IAF Baz from above[^above]; that both wings carry them is inferred. 802's right
side carries the tail number alone, no name and no kill marks: three sharp air-to-air photos of November 2022 show
it[^twz], as photos of eight other jets do (modern-iaf/docs/research/f15baz.md §2.6).

The paint: the IAF's air superiority scheme is FS 36320 Dark Ghost Grey and FS 36375 Light Ghost Grey, from the
F-15A/B in 1976[^ak]. FlightGear's grey is neutral; the photos of 802, white-balanced on its roundel's white, show a
bluish grey (red : green : blue about 0.89 : 0.95 : 1). The converter scales the skin's channels by 0.90, 0.95, 1.0
(inferred). 802's radome is the body's grey with a dark tip, as FlightGear's.

The markings are our own drawings, SVG in `crates/iaf-tools/data/f15-livery/` with the PNGs the converter reads
(`render.sh` makes them with rsvg-convert on a developer's machine; setup reads only the PNGs). The photos are
references only and are not in the repo.

### 6.3 How it fits the game

As the F-16D (§1.1): the descriptor stays the original's; `detailed_descriptor` takes the hinge axes, both
afterburners (EngineL / EngineR) and LdgDrUp from the model. Its speed brake and hook are modelled shut in place, so
they show also shut (the original F-15's hide when shut). The hinge axes lie within 8° of the original's (the
rudders' sweep); the gear legs swing about FlightGear's first retraction axis only (FlightGear also turns the main
wheels flat), so a leg in transit takes a simpler path. `util/gltf.gd` maps `f15_h.gltf` to the file under
`assets/` (DETAILED's paths without `res://`), parses it with LODs and compresses its textures (`_made_by_setup`).

### 6.4 Checks

- `tests/godot/test_detailed_models.gd` `_check_f15` (skipped when setup has not made the file): with the switch off
  the original; on, the setup's model with 30–70 k triangles, every node of the original, the helpers within 1 cm,
  pivots on their parts with axes within 20° of the original's, the pylons under StationB / E / H (5 cm), two
  afterburners on the detailed nozzles, the livery compressed, the gear and doors' visibility, and the player's F-15
  in mission 311.
- `cargo test -p iaf-tools f15`: the sources pinned, the frames, and the whole conversion on `assets/source/f15`
  when it is there; `cargo test -p iaf-formats ac3d`; `cargo test -p iaf-setup` (the step skips offline).
- `tests/godot/_model_shot.gd` with `SHOT_JET=0`: the before / after pictures (on the ground from the front-left and
  rear, in flight from the side, above and below, the gear and surfaces moving mid-roll, a loadout on the pylons; the
  livery's nose, left and right sides and both fins' faces).
- `cargo test -p iaf-tools f15` `marks_land_in_place`: a square of skin round the nose roundel's place takes the
  roundel on both sides.

### 6.5 Tried and dropped

- 2026-10-28: painting the US markings out column by column (from the colour above to the colour below) left vertical
  streaks on the fins, whose paint is lighter at the leading edge; replaced by the settled mean of the neighbours.
- 2026-10-28: FlightGear's IAF F-15I livery (69 Squadron) as it is: real IAF markings, but the F-15I's desert
  camouflage on an F-15C, where the original's F-15 is a grey Baz.
- 2026-10-28: FlightGear's F-15I roundels cut out and laid on the grey skin: too large on the nose (0.66 m) and
  wings (0.8 m), the wing ones too far out; replaced by our own roundels at 802's places (§6.2). Its radio call plate
  (tail number 269, an F-15I) is no longer copied: the plate's object is left out of the model anyway.
- 2026-10-28: the nose markings placed by the side photo of 818 on landing: 0.24 m too low, as the jet flew nose up;
  placed again by the canopy sill on 802's photos. The wing roundels at 4.7 m from the centre line sat just
  outboard of the pylons, inboard of the photos' place; moved to 4.9 m.

### 6.6 Open

- Where a US marking was painted out, the panel lines are gone. FlightGear's small USAF stencils stay.
- The markings are as sharp as the 2048² skin allows: about 7.5 mm per texel on the nose, 13 mm on the fins.
- The meaning of 802's red fin emblem, and which markings it wore in 1998, are open (§6.2).
- The cockpit view's own-jet model (`own_bc`, the original's `f15_bc`) stays the original's (the F-16D's is its
  own detailed model, §1.4). The
  front cockpit shows its tub, glare shields and seat, without the instrument panel (its textures are SGI `.rgb`
  files, which the converter does not read).
- No original model as the far LOD (as the F-16D; the stores have it).
- The gear legs retract about one axis (above); the nozzles keep their modelled opening.

### 6.7 The F-15I Ra'am

The Extras switch **F-15 version** (Baz (F-15C) / Ra'am (F-15I)) draws every F-15 as the IAF's two-seat strike
Eagle, whatever Models says, when setup made `assets/converted/models/f15/f15i.glb`. The switch also changes the
flight data, radar, gun and weapons ([f15i.md](f15i.md)); the cockpit stays the F-15C's. Setup's `models` step makes it from
the same FlightGear files as the F-15C plus two (`livery.IAF.jpg`, `f15-interior-back.ac`), with
`f15::build(…, raam = true)`:

| item | value |
|---|---|
| source | the Zaretto F-15 above (§6), GPL-2.0-only, the F-15D / F-15E parts of the same `f15c.ac` |
| triangles | 60 400 (the F-15C's 42 400 with the two-seat canopy, conformal tanks and their pylons, the rear cockpit and a second pilot) |
| file size | 4.1 MB |
| livery | FlightGear's "IAF 235-69 SQ HAMMERS": 69 Squadron's three-tone desert camouflage over light grey, tail number 269 on the fins and the nose, the eagle's head on the outer fins, IAF roundels on the nose and wings; the inner fins' black bands painted out and the nose numbers recoloured blue, as photos of 227, 232 and 259 show (`f15::livery_i`, f15i.md §7); flat paint (metallic 0, roughness 0.9; the F-15C keeps 0.1 / 0.6), as the FS colours are (`f15::FLAT_PAINT`) |
| crew | two pilots on ACES II seats, front and rear cockpit tubs (the rear one at f15c.xml's "Backseater" offset) |

Everything else is the F-15C's conversion (§6.1): the same scale (0.982), helpers, hinges, gear doors, pylons and
afterburners. The conformal tanks' pylons stay empty: the game hangs the F-15's stores on the original's stations.

**The back panel.** The rear instrument panel's plate is single-sided and has slivers wound backwards in the source; the
conversion turns them to face the way the plate does (`f15::face_one_way`).

**Pictures.** The model and its textures are never committed, as §6 says. Pictures rendered from the Ra'am (screenshots,
the public site's pictures) may be committed and published; the FlightGear F-15's credit (the 3D model's authors and the licence) is in
docs/credits.md's F-15 row and on the sim's Attributions screen, which the public site's footer points to.

**Arming art.** The Arming screen shows the front view of the Ra'am setup makes for Modern IAF (the same `models`
step makes it: `assets/converted/own/planes/f15i/arm_front.png`, arm.json's `front`; docs/f15i.md §7.1), in the
arming greens as the Sufa's (`tools/plane/kit.py` `arm_front_view`, f16i.md §8.1), with the conformal tanks' stations
C, D, F and G on the tanks' racks.

**Measurements.** The Ra'am's 3D cockpit commits measurements taken on this model: points sampled on its shell
(`tools/f15i/arch.py` `INNER` and `FACE_Y`, `sill_wall.json`, `sill_cap.json`, `wall_r.json`,
`panel/coaming_fit.json`), the strips cast on it in `shared/extra/models/cockpit3d/f15i.glb`, and UVs into its atlas
(`build.py` `FG_DECALS`). The model and its textures are never committed; setup makes the shell (`cockpit_fg.glb`).

The real F-15I[^raam-side][^raam-front][^raam-rear]: two seats under one canopy, conformal fuel tanks with tangential
pylons, F100-PW-229 engines, a desert camouflage of sand, tan and green over light grey, and an eagle's head on the
outer fins. What differs on ours (open):

- the F-15E's larger main wheels and bulged gear doors are not modelled (FlightGear's F-15C gear);
- FlightGear's livery is a fan's painting (jet 235's pattern, by its name). Checked 2026-11-02 against the one free
  photo of 269 (right side, 2001, flat light): the radome, the tan swath along the canopy rail, the sand round the
  roundel and the nose number agree; the blotches' fine edges are not readable there and differ from jet to jet
  (f15i.md §7). The wing roundels' places: not checked;
- the camouflage looked washed out on renders: measured on a render against 234's sunlit photo (2026-11-02, f15i.md
  §7), the semi-gloss material reflected the sky over the warm colours (the sand's blue / red 0.97 against 0.81 on the
  photo). The livery is flat paint now (sand blue / red 0.94; the blotches stand apart). The rest of the cool cast is
  the scene's sky light (open);
- the rear cockpit's instrument panel is dark grey (its textures are SGI `.rgb` files, as the front's);
- the cockpit view stays the F-15C's (the Real HUD is the F-15E's, f15i.md §4).

## 7. The detailed MiG-29

With Models Detailed every MiG-29 (the AI's and parked ones) is the FlightGear MiG-29 9-12, the jet of the
original's own MiG-29 (a Fulcrum-A). Its licence (GPL-3.0) lets it ship in the repo:
`shared/extra/models/mig29/mig29.glb` (sources and changes in `shared/extra/models/mig29/SOURCES.md`).

| item | value |
|---|---|
| source | `github.com/Mercenary-Mercury/MiG-29_9-12` at commit d4a299b: external model by Enrique Laso Leon, FDM, cockpit and submodels by Sergey "Mercenary_Mercury" Salov; GPL-3.0 |
| triangles | 29 800 (original: 6 400); runtime LODs as the F-16D |
| textures | FlightGear's two 2048² PNG atlases, repainted (below), the pilot 1024², the seat 512²; compressed to BC1 / BC3 at the parse |
| file size | 2.0 MB |
| livery | a Syrian MiG-29 (§7.2): two-tone grey above (light grey with large dark grey blotches, our pattern), light grey below, FlightGear's dark radome and green wheel hubs; the Syrian roundel on the wings and the Syrian flag on the fins (ours) |
| crew | one pilot on a K-36DM seat |

### 7.1 The conversion

A developer runs `iaf-convert mig29-detailed <src dir> <assets>/converted/planes/mig29 <out.glb>`
(`crates/iaf-tools/src/mig29.rs`). It downloads the pinned files into `<src dir>` and converts them with the F-15's
machinery (§6.1):

1. reads `MiG-29.ac` (FlightGear's frame) and leaves out the mirrors inside the canopy and the side numbers; adds the
   pilot and seat at `Cockpit.xml`'s offsets;
2. scales it by 0.997 to the original's whole length (its body and parts: 17.33 m, as the real jet's 17.32 m), its
   middle on the original's, its main wheels on the original's `height`. The wings stay FlightGear's: 11.4 m span
   (the real jet's 11.36 m; the original's 12.7 m);
3. splits the moving parts under the original's names on `MiG-29.xml`'s hinge lines: AilerL/R, FlapL/R, ElevaL/R
   (the stabilators), RuddeL / Rudde, SpdbrU (the upper air brake; the lower half stays shut in the body), LdgF/L/R
   and canopy. The gear doors open by `MiG-29.xml`'s angles in LdgDr and stay shut in LdgDrUp;
4. copies the original's helpers, puts EngineL/R on the nozzles' exits, and adds two things of our own:
   - **pylons**: the original's nine stations hang 0.5 m below FlightGear's wing, and C, D, F and G lie ahead of its
     leading edge (the original's wing is lower, wider and longer in chord). The original draws its pylons always,
     so ours are always drawn too, from each station up to the skin, shaped as the real jet's three a wing: D / F,
     C / G and B / H are the real inner, middle and outer pylons (2.1, 1.9 and 1.3 m long; the inner two reach
     forward of the leading edge, as the real ones do); A / I, outboard of the real outer pylon, are short stubs
     (0.6 m); E is the centre line tank's pylon (1.6 m);
   - **the drag chute** (`Parach`, shown only when deployed): an orange cone at the original chute's place and size;
5. repaints FlightGear's Soviet grey-green livery as a Syrian MiG-29's: each skin texel in one of FlightGear's paint
   colours takes the light or dark grey of our camouflage pattern (smooth 3D noise, blotches about 3 m across, by
   the texel's place on the jet) where the skin faces up or sideways, light grey where it faces down, keeping its
   shading; the white side-number panels go with it. The gear, nozzles and intake tunnels keep FlightGear's colours;
6. writes the glb; the `Insignia` object's two red stars become our Syrian roundel on the wings (`insignia_clip`) and
   our Syrian flag on the fins (`flag_clip`), each cut out by its alpha.

### 7.2 How it fits the game

As the F-15C (§6.3): the descriptor stays the original's; `detailed_descriptor` takes the hinge axes, both
afterburners and LdgDrUp from the model. The hinge axes lie within 11° of the original's, but the main legs': they
swing forward and turn as they fold, about FlightGear's slanted axis (58° off the original's lateral one), as the
real jet's do. `util/gltf.gd` maps `mig29_h.gltf` to the glb (`DETAILED`) and compresses its PNG textures
(`MIG29_DIR`).

The game's MiG-29s are Syrian: the original model wears the Syrian roundel (red, white with two green stars,
black; 1980–2024[^syr-roundel]) and the flag on its fins, over light grey with large dark blotches. Syria's MiG-29s
wear a two-tone grey[^twz-syria]; the exact pattern and shades are open, so ours follows the original's (two greys,
large blotches) with our own pattern. The real MiG-29 9-12[^mig-side][^mig-front]: a dark radome, green wheel hubs,
three pylons under each wing and the centre line tank between the engines. What differs on ours (open):

- four pylons a side (the original's stations): the outermost a short stub where the real jet has none;
- the camouflage pattern and its greys are ours, not measured on a Syrian jet; the fin flag's size and place follow
  FlightGear's star;
- the nozzles keep their modelled opening; the intake doors, the LERX flaps and the lower air brake stay still;
- no original model as the far LOD.

### 7.3 Checks

- `tests/godot/test_detailed_models.gd` `_check_mig29`: with the switch off the original; on, the detailed model with
  15–40 k triangles, every node of the original, the helpers within 1 cm, the pivots on their parts with axes near
  the original's (65° for the main legs), a pylon touching every station, two afterburners, compressed textures, the
  gear, doors and chute shown as the original's.
- `cargo test -p iaf-tools mig29`: the sources pinned, the mirrored hinges, the roundel and the flag, and the whole build on
  `assets/source/mig29` when it is there.
- `tests/godot/_model_shot.gd` with `SHOT_TYPE=mig29:180 SHOT_JET=0`: the MiG-29 in the player's jet's place.

## Sources

[^f16net-idfaf]: f-16.net, "F-16 Aircraft Database: Israel Defense Force / Air Force F-16s" and each jet's airframe
    page (local serial, status, unit history), checked 19 November 2026:
    https://www.f-16.net/aircraft-database/F-16/serials-and-inventory/airforce/IDFAF/
[^f16net-f35i]: f-16.net, "F-35 Aircraft Database: Israel Defense Force / Air Force" and each jet's airframe page,
    checked 19 November 2026: https://www.f-16.net/aircraft-database/F-35/serials-and-inventory/airforce/IDFAF/
[^c-sufa201]: Wikimedia Commons, "F-16I Soufa 1.jpg" and "F-16I Soufa 2.jpg" (882 and 871 of "The One" squadron from
    Ramon, Kecskemét, August 2010); 844, 846, 849, 851 and 869 in 2025 photos (docs/f16i.md §8):
    https://commons.wikimedia.org/wiki/File:F-16I_Soufa_1.jpg, https://commons.wikimedia.org/wiki/File:F-16I_Soufa_2.jpg
[^c-sufa253]: Wikimedia Commons, 253 Squadron's F-16I 415 and 466 at Red Flag 16-4, August 2016:
    https://commons.wikimedia.org/wiki/Category:F-16I_(Israeli_Air_Force) (files "253 Squadron of the Israeli Air
    Force, also known as the Negev Squadron, is an F-16I (415) …" and "… (466) …")
[^c-sufa119]: Wikimedia Commons, "2024-10-26 Israeli strikes on Iran, F-16I -494 before the attack.jpg" (494 of 119
    Squadron at Ramon) and "Israeli Air Force F-16I 469 Tayeset 119 (IDFAF) "Bat (Ha' Atalef)" (28627003594).jpg":
    https://commons.wikimedia.org/wiki/File:2024-10-26_Israeli_strikes_on_Iran,_F-16I_-494_before_the_attack.jpg
[^c-sufa107]: Wikimedia Commons, "F-16I Sufa(896) 107 Squadron "Knights of the Orange Tail" (29223012136).jpg"
    (Hatzerim, August 2016); 803 and 827 in docs/f16i.md §8:
    https://commons.wikimedia.org/wiki/Category:F-16I_(Israeli_Air_Force)
[^c-barak109]: Oren Rozen, "RamatDavid 020517 Barak 03.jpg", Wikimedia Commons (109 Squadron's F-16D 074 at Ramat
    David, 2 May 2017): https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Barak_03.jpg
[^he-f16]: Hebrew Wikipedia, "ג'נרל דיינמיקס F-16 פייטינג פלקון", sections "דגמים" (Barak 1 the C/D, Barak 2 the CG/DG, the Block 40s) and "רקורד מבצעי" (the air force upgraded all its
    "Barak 1" (C/D) and "Barak 2" (CG/DG) to the "Barak 2020" model early in the 2010s), an encyclopedia, secondary,
    read 19 November 2026: https://he.wikipedia.org/wiki/F-16
[^c-barak034]: Zachi Evenor and MathKnight, "F-16D--Our-IDF-2018-IZE-239.jpg", Wikimedia Commons, CC BY 2.0 (F-16D
    034 of 109 Squadron, its left side, "Our IDF 70", 23 September 2018; the reference for its fin):
    https://commons.wikimedia.org/wiki/File:F-16D--Our-IDF-2018-IZE-239.jpg
[^c-barak027]: Oren Rozen, "RamatDavid 020517 Barak 02.jpg", Wikimedia Commons, CC BY-SA 4.0 (109 Squadron's F-16D
    027, its right side, Ramat David, 2 May 2017): https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Barak_02.jpg
[^c-barak105]: Yechezkel Hezi Shmueli, "ברק2020.jpg", Wikimedia Commons, CC BY-SA 4.0 (F-16D 682 of 105 Squadron,
    "the Scorpions", its left side in flight, 27 April 2021): https://commons.wikimedia.org/wiki/File:ברק2020.jpg
[^c-barak667]: Efi Elian, "F16D IAF 105 efi elian.jpg", Wikimedia Commons, GFDL (F-16D 667 of 105 Squadron, its
    right side in flight, 2010): https://commons.wikimedia.org/wiki/File:F16D_IAF_105_efi_elian.jpg
[^w101]: Wikipedia, "101 Squadron (Israel)" ("operates F-16C Fighting Falcon Barak II out of Ramat David Airbase",
    there since 2021 "alongside the 105 Squadron"): https://en.wikipedia.org/wiki/101_Squadron_(Israel)
[^w110]: Wikipedia, "110 Squadron (Israel)" ("deactivated in 2017"): https://en.wikipedia.org/wiki/110_Squadron_(Israel)
[^c-adir]: Wikimedia Commons, "121266 adir 951 PikiWiki Israel.jpg" (951 of the Golden Eagle squadron, 140) and
    "2016-12-12 First two F-35s in Israel.jpg" (901 and 902 at Nevatim):
    https://commons.wikimedia.org/wiki/File:121266_adir_951_PikiWiki_Israel.jpg,
    https://commons.wikimedia.org/wiki/File:2016-12-12_First_two_F-35s_in_Israel.jpg
[^f16net]: F-16.net forum, "F-16 B/D two seater version canopy" (a canopy shop's account: two transparencies in
    one frame, the centre strip part of the frame, the actuator's support yoke on it),
    https://www.f-16.net/forum/viewtopic.php?p=27770
[^blueflag]: U.S. Embassy Tel Aviv, "F-16I at Blue Flag 2015 - pic01.jpg", Wikimedia Commons, CC BY 4.0 (an F-16I
    taxiing, side on), https://commons.wikimedia.org/wiki/File:F-16I_at_Blue_Flag_2015_-_pic01.jpg
[^hatzerim]: Oren Rozen (derivative by Poliocretes), "Hatzerim 270416 Sufa-F-16I v01.jpg", Wikimedia Commons, CC
    BY-SA 4.0 (F-16I 893 parked, the canopy close),
    https://commons.wikimedia.org/wiki/File:Hatzerim_270416_Sufa-F-16I_v01.jpg
[^bayit432]: IDF Spokesperson's Unit, "F-16I (IAF).jpg", Wikimedia Commons, CC BY-SA 3.0 (F-16I 432 in its
    shelter, side on), https://commons.wikimedia.org/wiki/File:F-16I_(IAF).jpg
[^airhistory802]: AirHistory.net, photo 600613 of F-15C 802 (caption: 80-0122, the IAF's first F-15C, at Tel Nof
    in August 1981, "Panther", 133 Squadron markings, four Syrian kill marks of June 1982),
    https://www.airhistory.net/photo/600613/802
[^twz]: The War Zone, "These Are The Best Photos Of Israeli F-15 Baz Eagles We've Ever Seen" (kill roundels on the
    forward fuselage, 802 with four; 106 Squadron's red stripes and badge on the inner faces of the fins; the bird of
    prey across the Baz fleet), https://www.twz.com/these-are-the-best-photos-of-israeli-f-15-baz-eagles-weve-ever-seen
[^commons802]: MathKnight, "IAF-F-15C-Baz--Independence-Day-2017-Tel-Nof-IZE-082 / 084 / 086 / 086-kill-marks.jpg",
    Wikimedia Commons, CC BY 4.0, 2 May 2017, https://commons.wikimedia.org/wiki/Category:F-15C_Baz
[^commons818]: "McDonnell Douglas F-15C-28-MC Eagle (Baz) '818' (48644505872).jpg", Wikimedia Commons, CC BY-SA
    2.0, 28 August 2019 (106 Squadron, right side),
    https://commons.wikimedia.org/wiki/File:McDonnell_Douglas_F-15C-28-MC_Eagle_(Baz)_%E2%80%98818%E2%80%99_(48644505872).jpg
[^underside]: IDF Spokesperson's Unit, "Israel 75th Independence Day - Israeli Air Force Fly By LXVII.jpeg",
    Wikimedia Commons, CC BY-SA 3.0, 26 April 2023 (a 133 Squadron Baz from below: the wing roundels, the band),
    https://commons.wikimedia.org/wiki/File:Israel_75th_Independence_Day_-_Israeli_Air_Force_Fly_By_LXVII.jpeg
[^above]: דוידי ורדי, "95675 air combat falcons PikiWiki Israel.jpg", Wikimedia Commons, CC BY 2.5, 2019 (a Baz
    from above: a roundel on the upper wing),
    https://commons.wikimedia.org/wiki/File:95675_air_combat_falcons_PikiWiki_Israel.jpg
[^raam-side]: Oren Rozen, "Hatzerim 240613 Raam.jpg", Wikimedia Commons, CC BY-SA 3.0 (an F-15I taxiing, side on),
    https://commons.wikimedia.org/wiki/File:Hatzerim_240613_Raam.jpg
[^raam-front]: MathKnight, "IAF-F-15I-Raam--Independence-Day-2017-Tel-Nof-IZE-171.jpg", Wikimedia Commons, CC BY 4.0
    (front three-quarter, with stores),
    https://commons.wikimedia.org/wiki/File:IAF-F-15I-Raam--Independence-Day-2017-Tel-Nof-IZE-171.jpg
[^raam-rear]: "RamatDavid 020517 Thunder 01.jpg", Wikimedia Commons, CC BY-SA 4.0 (rear three-quarter),
    https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Thunder_01.jpg
[^mig-side]: "MiG-29 4103 Krzesiny RB11.jpg", Wikimedia Commons, CC BY-SA 3.0 (a Polish MiG-29 9.12A, side on),
    https://commons.wikimedia.org/wiki/File:MiG-29_4103_Krzesiny_RB11.jpg
[^mig-front]: "Mikoyan-Gurevich MiG-29 (9.12) '14 blue' (38100565051).jpg", Wikimedia Commons, CC BY-SA 2.0
    (front three-quarter), https://commons.wikimedia.org/wiki/File:Mikoyan-Gurevich_MiG-29_(9.12)_%E2%80%9914_blue%E2%80%99_(38100565051).jpg
[^syr-roundel]: "Roundel of the United Arab Republic (1958–1971), Roundel of Syria (1980–2024).svg", Wikimedia
    Commons, public domain, https://commons.wikimedia.org/wiki/File:Roundel_of_the_United_Arab_Republic_(1958%E2%80%931971),_Roundel_of_Syria_(1980%E2%80%932024).svg
[^twz-syria]: The War Zone, "We've Got A Close Up Look At Syria's MiG-29s And It Isn't Pretty" (a two-tone grey
    camouflage, touched up irregularly), https://www.twz.com/33353/weve-gotten-a-close-up-look-at-syrias-mig-29s-and-it-isnt-pretty
[^ak]: AK Interactive, Israeli Air Force colours (AK11752), product text: the air superiority grey scheme of FS 36320
    Dark Ghost Grey and FS 36375 Light Ghost Grey came with the F-15A/B at the end of 1976,
    https://ak-interactive.com/?p=256303
[^fs36375]: Encycolorpedia, "Federal Standard 36375 / #a6adb4", https://encycolorpedia.com/a6adb4: RGB (166, 173,
    180), AMS-STD 595 36375 Light Compass Ghost Gray.
[^f16d039]: מינוזיג, "F-16 IAF Israel Independence Day flyover.jpg", Wikimedia Commons, CC BY-SA 4.0 (IAF F-16D 039
    from below), https://commons.wikimedia.org/wiki/File:F-16_IAF_Israel_Independence_Day_flyover.jpg. Used only
    as a reference.
[^copenorth]: U.S. Pacific Air Forces, "A 354th Fighter Wing pilot performs preflight checks on a U.S. Air Force F-16
    during Cope North 2013", Wikimedia Commons, CC BY 2.0 (an F-16C side on, the canopy up),
    https://commons.wikimedia.org/wiki/File:A_354th_Fighter_Wing_pilot_performs_preflight_checks_on_a_U.S._Air_Force_F-16_during_Cope_North_2013.jpg.
    Used only as a reference.
[^sufashelter]: Israel Defense Forces, "First Female Pilot to Fly F-16I (Sufa) Aircraft", Wikimedia Commons, CC BY 2.0
    (an F-16I in its shelter, the canopy up),
    https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_First_Female_Pilot_to_Fly_F-16I_(Sufa)_Aircraft.jpg.
    Used only as a reference.
[^yemenxv]: IDF Spokesperson's Unit, "Israeli attacks on Yemen, January 2025. XV.jpg", Wikimedia Commons, CC BY-SA
    3.0 (an F-16I's two pilots under the raised canopy, from its right side: the actuator's body and rod),
    https://commons.wikimedia.org/wiki/File:Israeli_attacks_on_Yemen,_January_2025._XV.jpg. Used only as a reference.
[^iraqf16d]: Senior Airman Jordan Castelan, U.S. Air Force, "Iraqi F-16 (3).JPG", Wikimedia Commons, public domain
    (an Iraqi F-16D, the front cockpit from ahead and left with the canopy up: the actuator's body and rod),
    https://commons.wikimedia.org/wiki/File:Iraqi_F-16_(3).JPG. Used only as a reference.
[^f16duct-denmark]: "F-16B Denmark (ET 612) Tour de Sky 2014-08-10 03.JPG", Wikimedia Commons, public domain (the
    intake from the side and ahead),
    https://commons.wikimedia.org/wiki/File:F-16B_Denmark_(ET_612)_Tour_de_Sky_2014-08-10_03.JPG. Used only as a
    reference.
[^f16duct-hill]: U.S. Air Force, an airman of the 421st Fighter Squadron in an F-16's intake, Wikimedia Commons (DPLA
    4535fd503bc786359c61c265d25b318f), public domain,
    https://commons.wikimedia.org/w/index.php?search=4535fd503bc786359c61c265d25b318f. Used only as a reference.
