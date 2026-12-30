# Detailed F-16D and F-16I Sufa: sources and licence

`f16d.glb` and `f16i.glb` are derived works of the FlightGear F-16 and are licensed under the **GNU GPL, version 2 or
(at your option) any later version**, as their source is. This repository distributes them under GPL-3.0-or-later.

## Source

- FlightGear F-16, https://github.com/NikolaiVChr/f16, commit `ef4f192f06243cf4061c2be794511db0576ac2f9`.
  Its `copyright.txt`: "This copyright notice extends to all files in this Flightgear F-16 package. Copyright (C)
  2023 Erik Hofman [See also the authors.txt file]", GPL version 2 or any later version.
- Authors (its `authors.txt`): Erik Hofman (main author), Nikolai V. Chr. "Leto" (model, effects, pylons), J
  Maverick 16 (3D work: pilot model, stores, cockpit, exterior; liveries), Pensacola (liveries), Martin "Pegasus"
  Schmitt and Prohm "Rama" Snitwong (cockpit textures), Jonathan Redpath, Richard Harrison, Justin "pinto"
  Nicholson and the other contributors listed there.

## Files used

| file in the FlightGear F-16 | used for |
|---|---|
| `Models/f16.ac` | the airframe and its moving parts |
| `Models/nozzle-GE.ac`, `nozzle-GE.png`, `nozzle-ring.png` | the GE F110 nozzle |
| `Models/Cockpit/Main/cockpit.ac` and its textures | the two cockpit tubs |
| `Models/Cockpit/chair/chair.ac` and its textures | the two ejection seats |
| `Models/pilot_externalview.ac`, `Models/Pilots/*` | the two pilots |
| `Models/Liveries/Block40/90-0874.png` | the IAF desert livery (with 101 Squadron's art and tail 547, both painted over) |
| `Models/central-pylon.ac` | the centreline pylon (station E) |
| `Models/Armament/External-stores/Pylons/fuselage-pylon-right.ac`, `fuselage-pylon-left.ac` | the chin pylons (`PylonChinR`, `PylonChinL`; Modern IAF's chin pods) |
| `Models/F-16.xml`, `Models/Armament/loads_models.xml` | hinge lines, the nozzle's and the centreline pylon's placement, gear and door angles |

## Changes

Made by `tools/f16/rig.py ... barak`: the F-16 base (`tools/f16/base.py`) with the Barak layer
(`tools/f16/barak.py`; re-runnable; docs/aircraft-models.md §2):

1. Made two-seat: the canopy and the spine behind it stretched 0.95 m aft, a second tub, seat and pilot.
2. Given the IAF dorsal spine: the large avionics hump of Israel's F-16D Block 30 / 40 ("Brakeet"). It is a new
   mesh made by the script (a loft of rounded-box sections), not taken from FlightGear. It starts at the canopy
   glass's rear edge, at its width and height, and runs level, 0.25 m under the canopy's top, to a box under the fin
   that ends in a round cap just aft of the nozzle. Three vents sit on each side ahead of the fin. FlightGear's fin
   and rudder are stretched 0.27 m down onto it, their tip kept, and their root fairing squashed to meet them:
   FlightGear has the fin's root level with the canopy's top, its tip at the F-16's published height. FlightGear's blade antenna and formation light are set onto it. Its paint is the
   livery of the fuselage round it, unfolded at its true size onto its own UV island (a plain part of the livery), so
   the panel lines keep their size. Shape from:
   - photographs on Wikimedia Commons, used only as references (no image is in the model): IAF F-16D 027 parked,
     side on, by Oren Rozen (CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Barak_02.jpg):
     the spine's top level from the canopy's rear frame to the fin, the canopy's top 0.25 m above it, the vents;
     F-16C 333's tail by Oren Rozen (CC BY-SA 4.0,
     https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Barak_01.jpg): the tail box's round end; F-16C 557 by
     MathKnight and Zachi Evenor (CC BY 4.0,
     https://commons.wikimedia.org/wiki/File:IAF-F-16C-Barak2020--Independence-Day-2017-Tel-Nof-IZE-190.jpg): the
     canopy standing above the fin's root on the single seater too; IAF F-16D 022, 046, 050 and 063 by Aldo Bidini (GFDL 1.2,
     https://commons.wikimedia.org/wiki/File:Lockheed_Martin_F-16D_Barak,_Israel_-_Air_Force_JP7236319.jpg and
     its neighbours JP7236316 / JP7236325 / JP7236336); F-16D 601 by Itayba (CC BY-SA 3.0,
     https://commons.wikimedia.org/wiki/File:IAF_F-16D.jpg). Used only as references; no image is in the model;
   - the model review at https://modelingmadness.com/review/mod/kolbrakeet.htm (the spine runs from the back of
     the canopy past the exhaust, where it becomes the tail extension);
   - the original game model's spine (`f16_h`) set its first shape (until 2026-10-29); its top climbs to the
     canopy's height at the fin, as FlightGear's fin root does, which the photographs above do not show.
3. Given FlightGear's centreline pylon, so a store on station E hangs from it, and its two chin pylons at its own place
   (grey, hidden until a chin station is loaded).
4. Placed on the original game model's frame: the wing on the original's wing, the pylons moved onto the
   original's stations (each touching its station), the oleos compressed so the wheels touch where the original's do.
5. The moving parts joined, named and hinged as the game expects; closed gear-door copies added.
6. The cockpit tub, seat and pilot meshes decimated; the front seat's headrest, pitot tubes, parachute container and
   back structure and both pilots' helmet and visor kept whole, the rear pilot's helmet subdivided once and smooth;
   the canopy's centre bow rebuilt as a smooth arch (a new box-section sweep made by the script on the hoop's outer
   edge).
7. New maps made from the livery: a panel-line normal map, an occlusion map baked from the model, roughness and
   metallic.
8. The livery's wing roundels set as on IAF F-16s. The livery has one roundel above the left wing near the tip and
   one under the right wing. The script paints over the upper one and copies its art to three places:
   - above each wing, on the fixed panel forward of the flaperon, mid-chord, 43 % of the way from the fuselage side
     to the tip rail, 0.53 m across (0.2 of the local chord);
   - under the left wing, at the mirror image of the livery's roundel under the right wing, which stays.

   Placement from these photographs, used only as references (no image is in the model):
   - above the wings: IAF F-16I 407 and F-16D 998, supplied by the user
     (https://global.discourse-cdn.com/infiniteflight/original/4X/c/f/f/cfff3df65beecdafa031d6c22b4576455e80fc89.jpeg,
     https://global.discourse-cdn.com/infiniteflight/original/4X/c/1/c/c1c0b748011b6162dd14dbc0e467781b2b57685b.jpeg),
     and an IAF F-16I from above by the Israel Defense Forces (CC BY 4.0,
     https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_IAF_Flight_for_Israel%27s_63rd_Independence_Day_(1)a.jpg);
   - under the wings: IAF F-16D 039 from below, Independence Day 2015, by מינוזיג (CC BY-SA 4.0,
     https://commons.wikimedia.org/wiki/File:F-16_IAF_Israel_Independence_Day_flyover.jpg). It shows a roundel
     under the left wing, just inboard of the outer pylon. The same place under the right wing is hidden by a
     fuel tank.
9. All textures re-encoded as KTX2 (Basis Universal).
10. The livery recoloured to the colours of IAF F-16Ds in service (`barak.py` `livery`; docs/aircraft-models.md): its own
    pattern kept, its brown, sand and pale green made the faded tan, sand and grey-green, down to the strakes, its
    grey kept below; the stabilators' tops camouflaged. Colours measured, each tone against the sand in the same
    light, on F-16D 027 (Oren Rozen) and 601 (Itayba), the photographs of change 2. Used only as references.
11. The wing pylons' open tops capped, and the wingtip rails and wing pylons given their own UVs on a free grey
    part of the livery, painted a warm grey that renders as FS 36375, with the paint's material and occlusion (both
    models; docs/aircraft-models.md §1.5).
12. The fin and rudder repainted as F-16D 034 of 109 Squadron wears them (`barak.py` `fin`): tan, grey-green over
    the top, a sand dome at the root, over the livery's panel lines; the livery's 101 Squadron art (skull, badge, red
    disc, stripes) and its tail number 547 painted over. The game draws each jet's squadron art and number on it
    (`art/`, `../tail_digits*.png`; docs/aircraft-models.md §1.6). References, not copied (no pixel is in the model):
    F-16D 034 by Zachi Evenor and MathKnight (CC BY 2.0,
    https://commons.wikimedia.org/wiki/File:F-16D--Our-IDF-2018-IZE-239.jpg) and 027 (change 2's photo).
13. The canopy's actuator added (`base.py` `canopy_strut`, in both models): our own two cylinders on the centre line,
    a near-black body from under the deck behind the front seat and a chromed rod up to the canopy's centre bow; the
    game holds them between the airframe and the canopy as it opens (docs/aircraft-models.md "The canopy's
    actuator"). References, not copied (no pixel is in the model): an F-16I with the canopy up by the IDF
    Spokesperson's Unit (CC BY-SA 3.0,
    https://commons.wikimedia.org/wiki/File:Israeli_attacks_on_Yemen,_January_2025._XV.jpg), an F-16I in its shelter
    by the Israel Defense Forces (CC BY 2.0,
    https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_First_Female_Pilot_to_Fly_F-16I_(Sufa)_Aircraft.jpg)
    and an Iraqi F-16D by Senior Airman Jordan Castelan, U.S. Air Force (public domain,
    https://commons.wikimedia.org/wiki/File:Iraqi_F-16_(3).JPG).

The model contains about 60 helper positions measured from the original game model (where the game hangs stores,
draws the afterburner and puts the wheels). They are coordinates only. Every mesh and texture comes from the
FlightGear F-16, except the dorsal spine's mesh, which the script makes (its paint is FlightGear's livery), the
canopy's actuator, which the script makes too, and,
in `f16d.glb`, the fin's camouflage, and in `f16i.glb`, the nose and spine fairings, the camouflage and the
markings, which the script makes too.

## The squadrons' art (`art/`)

Ours: drawings (SVG) made over photos laid onto our fin, rasterised by `art/render.sh`; the game draws them on each
Barak by its squadron (shared/aircraft/tail_number.gd). No pixel of a photo is in them. References, not copied:

- 109 Squadron's eagle and badge (`f16d_109.svg`): F-16D 034 and 027, the photos of change 12;
- 105 Squadron's scorpion, badge and chevron (`f16d_105.svg`, `f16d_105_chevron.svg`): F-16D 682 by Yechezkel Hezi
  Shmueli (CC BY-SA 4.0, https://commons.wikimedia.org/wiki/File:ברק2020.jpg) and 667 by Efi Elian (GFDL,
  https://commons.wikimedia.org/wiki/File:F16D_IAF_105_efi_elian.jpg).

## The F-16I Sufa (`f16i.glb`)

Made by `tools/f16/rig.py ... sufa`, the F-16 base with the Sufa layer (`tools/f16/sufa.py`; docs/f16i.md
§8.1): the F-16D above with these changes.

| file in the FlightGear F-16 | used for |
|---|---|
| `Models/Armament/External-stores/Fueltanks/CFT.ac` | the conformal fuel tanks, at their place in `loads_models-inner.xml` |
| `Models/nozzle-section.ac`, `nozzle-section.png` | the P&W F100 nozzle: 16 sections round the axis, as `nozzle.xml` places them |

1. The GE nozzle replaced by the P&W nozzle (F-16.xml's `PW_nozzle`, 4.617 m aft), its plates at rest.
2. The CFTs added and stretched with the fuselage for two seats.
3. The skin given its own UV atlas and painted by the script (`tools/f16/sufa_paint.py`): the F-16I's camouflage, its
   small details and stencils, our own drawings; FlightGear's panel lines kept where they fit the photos. The fin
   carries our drawing of 201 Squadron's art. The tail number is not in the model: the game draws each jet's in our
   own digits (`tools/f16/digits.py`, `../tail_digits.png`; docs/aircraft-models.md §1.6). References, not copied (no
   pixel is in the model):
   - 407 in flight, by Major Ofer, Israeli Air Force (CC BY 4.0,
     https://commons.wikimedia.org/wiki/File:IAF-F-16I-2016-12-13.jpg);
   - 421 at Red Flag, by Master Sergeant Kevin J. Gruenwald, U.S. Air Force (public domain,
     https://commons.wikimedia.org/wiki/File:Israeli_F-16s_at_Red_Flag.jpg);
   - 469 by Tomás Del Coro (CC BY-SA 2.0,
     https://commons.wikimedia.org/wiki/File:Israeli_Air_Force_F-16I_469_Tayeset_119_%28IDFAF%29_%22Bat_%28Ha%27_Atalef%29%22_%2828649997154%29.jpg);
   - 882 and 871 by KGyST (CC BY 3.0, https://commons.wikimedia.org/wiki/File:F-16I_Soufa_1.jpg and
     https://commons.wikimedia.org/wiki/File:F-16I_Soufa_2.jpg);
   - 846 in flight by the IDF Spokesperson's Unit (CC BY-SA 3.0,
     https://commons.wikimedia.org/wiki/File:Israeli_attacks_on_Yemen,_January_2025._III.jpg, ._IV.jpg and
     ._V.jpg);
   - 851 parked by MathKnight and Zachi Evenor (CC BY 4.0,
     https://commons.wikimedia.org/wiki/File:IAF-F-16I-Sufa--Independence-Day-2017-Tel-Nof-IZE-182.jpg);
   - the nose and its stencils close up by the Israel Defense Forces (CC BY 2.0,
     https://commons.wikimedia.org/wiki/File:Flickr_-_Israel_Defense_Forces_-_First_Female_Pilot_to_Fly_F-16I_%28Sufa%29_Aircraft_%282%29.jpg);
   - 893's nose by Amit Agronov (CC BY-SA 3.0,
     https://commons.wikimedia.org/wiki/File:Aviad_Dagan%2C_May_2021._VIII.jpg);
   - 869 parked by the IDF Spokesperson's Unit (CC BY-SA 3.0,
     https://commons.wikimedia.org/wiki/File:Israeli_attacks_on_Yemen%2C_January_2025._XIV.jpg);
   - 462 from below by Mussi Katz (CC0, https://commons.wikimedia.org/wiki/File:IAF_F-16_%2850758979212%29.jpg);
   - 833 from behind by Nehemia Gershuni-Aylho (CC BY-SA 3.0,
     https://commons.wikimedia.org/wiki/File:F-16I_Afterburner.jpg).
4. Our own nose fairings (meshes made by the script): the AIFF antenna row ahead of the windscreen and a sensor
   blister on each side of the nose. References, not copied: F-16I noses by the IDF Spokesperson's Unit (CC BY-SA
   3.0, https://commons.wikimedia.org/wiki/File:Aviad_Dagan,_May_2021._VIII.jpg and
   https://commons.wikimedia.org/wiki/File:Israeli_attacks_on_Yemen,_January_2025._XIV.jpg).
5. The F-16I's spine fittings (meshes made by the script): two taller vents a side in place of the F-16D's three,
   and a round blister and an oblong fairing on each side of the tail box under the fin. The spine's outline is the
   F-16D's. References, not copied: F-16I 890 by Oren Rozen (CC BY-SA 4.0,
   https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Sufa_01.jpg), 827 (the 107 Squadron photo above) and
   432 by the IDF Spokesperson's Unit (CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:F-16I_(IAF).jpg).
