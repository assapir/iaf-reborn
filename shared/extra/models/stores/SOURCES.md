# Detailed stores: sources and licence

The `.glb` files in this folder are derived works of FlightGear aircraft and keep their source's licence, but for our
own (below):

- the F-16's stores (most files): the **GNU GPL, version 2 or (at your option) any later version**; this repository
  distributes them under GPL-3.0-or-later;
- the Soviet stores (`aa2`, `aa8`, `aa10`, `aa11`, `r73`, `r27r`, `mig29ftk`): the **GNU GPL, version 3**, as the MiG-21bis and the
  MiG-29 9-12 are (their `License.txt` / `LICENSE`: the GPL 3.0 text).

## Source

- FlightGear F-16, https://github.com/NikolaiVChr/f16, commit `ef4f192f06243cf4061c2be794511db0576ac2f9`.
  Its `copyright.txt`: "This copyright notice extends to all files in this Flightgear F-16 package. Copyright (C)
  2023 Erik Hofman [See also the authors.txt file]", GPL version 2 or any later version.
- Authors (its `authors.txt`): J Maverick 16 (research, addition and 3D work of the weapons, stores and pods),
  Nikolai V. Chr. "Leto" (pylons and missile code), Erik Hofman (main author), Pensacola (liveries) and the other
  contributors listed there.

- FlightGear MiG-21bis (OPRF), https://github.com/l0k1/MiG-21bis, commit `9ca6f5b739aecb8d662ab89f7c73ff2203584c05`.
  Licence: its `License.txt`, GPL 3.0. Authors (its `MiG-21bis-set.xml`): Petar Jedvaj, David Culp, Raptor, Stuart
  Cassie, Gary Brown, Brendan Black, bugman, Tomaskom, Steve Brown, JMav-16, NikolaiVChr, Kokos, Rudolf339, alaxeijd,
  Colin Geniet, AxelPaccalin, Josh (Octal450) and pinto.
- FlightGear MiG-29 9-12, https://github.com/Mercenary-Mercury/MiG-29_9-12, commit
  `d4a299bf88412f579b2067874989a8088b2f6d66`. Licence: its `LICENSE`, GPL 3.0. Authors (its `MiG-29_9-12-set.xml`):
  Sergey "Mercenary_Mercury" Salov (FDM, cockpit, submodels, systems; the stores are its submodels), Enrique Laso Leon
  (external model).

## Files used

Under `Models/` in the FlightGear F-16, unless the row names another aircraft.

| our file | stands in for (the game's store) | FlightGear files |
|---|---|---|
| `aim9.glb` | AIM-9D / L / M, the SA-13's missile | `Armament/Weapons/AIM-9M/AIM-9M.ac`, `AIM-9M.png` |
| `aim7.glb` | AIM-7B / F / M, Shrike | `Armament/Weapons/AIM-7/AIM-7F.ac`, `AIM-7F.png` |
| `aim120.glb` | AMRAAM | `Armament/Weapons/AIM-120/AIM-120B.ac`, `AIM-120B.png` |
| `agm65.glb` | AGM-65 | `Armament/Weapons/AGM-65D/AGM-65D.ac`, `AGM-65D.png` |
| `agm88.glb` | AGM-88 | `Armament/Weapons/AGM-88/AGM-88.ac`, `AGM-88.png` |
| `mk82.glb`, `mk83.glb`, `mk84.glb` | MK-82, MK-83, MK-84 | `Armament/Weapons/MK-82/MK-82.ac`, `MK-83/MK-83.ac`, `MK-84/MK-84.ac` and their `.png` |
| `mk82lb.glb` | MK-82L | `Armament/Weapons/GBU-12/GBU-12.ac`, `GBU-12.png` |
| `mk83lb.glb`, `mk84lb.glb` | MK-83L, MK-84L | the MK-83 / MK-84 above with the GBU-12's guidance and tail kits |
| `cbu87.glb` | CBU-87, CBU-97 | `Armament/Weapons/CBU-87/CBU-87.ac`, `CBU-87.png` |
| `f16ftk.glb` | the F-16's 2700 lb (370 gal) wing tank | `Armament/External-stores/Fueltanks/370G.ac`, `Liveries/Block40/90-0874.png`, in the tanks' grey (Changes 4) |
| `f16ftk370.glb` | Modern IAF's 370 US gal wing tank (`tank-370`) | `Armament/External-stores/Fueltanks/370G.ac`; painted by `tools/stores/store_paint.py` (ours, after the photos in `../f16/SOURCES.md`) |
| `f16ftk600.glb` | Modern IAF's 600 US gal wing tank (`tank-600`) | `Armament/External-stores/Fueltanks/600G.ac`, `Liveries/Block40/90-0874.png`; FlightGear's 5.736 m by 0.830 m tank scaled to the real 238.5 in (6.058 m) by 32.6 in (0.828 m) of IMI's 600 gal F-16 tank (Solo Aviation, "External Fuel Drop Tanks: IMI - 600 Gallon fuel tanks", https://www.oocities.org/capecanaveral/5415/fuel.html): 5.6 % longer, 5.5 % slimmer than uniform; its fit checked on photos (looked at only): Commons "IAF-F-16I-2016-12-13.jpg" (Maj. Ofer, IAF, CC BY 4.0) and "F-16I-Sufa-803-pic02.jpg" (Zachi Evenor, CC BY 2.0); painted as the 370 gal tank |
| `f16ftkm.glb` | the F-16's 2100 lb (300 gal) centreline tank | `Armament/External-stores/Fueltanks/300G.ac`, `Liveries/Block40/90-0874.png`, in the tanks' grey (Changes 4) |
| `f16ftk300.glb` | Modern IAF's 300 US gal centreline tank (`tank-300`) | `Armament/External-stores/Fueltanks/300G.ac`, `Liveries/Block40/90-0874.png`; FlightGear's tank at its own size (4.515 m long, 0.918 m wide, 0.594 m high; no published size found: F-16.net's "about 12 feet long and 2½ feet wide", https://www.f-16.net/f-16-news-article1050.html, would hold about 200 US gal in this shape, so FlightGear's is kept; inferred) and origin (its attach point), unlike `f16ftkm.glb`, which is at the 1998 original's 5.296 m; in the tanks' grey (Changes 4); its fit checked on a photo (looked at only): Commons "Oferet-Yetzuka-F16I.jpg" (Yosi Yaari, CC BY-SA 3.0) |
| `ecmpod.glb` | ECM pod | `Armament/External-stores/AN_ALQ-131/AN_ALQ-131.ac`, `AN_ALQ-131.png` |
| `flrpod.glb` | FLIR pod | `Armament/External-stores/LANTIRN/AN-AAQ-13.ac`, `AN-AAQ-13.png` |
| `litening.glb` | Modern IAF's Litening targeting pod | `Armament/External-stores/LITENING_AT/AN-AAQ-28.ac`, `AN-AAQ-28.png` (the Litening AT), scaled to the real 2.20 m by 0.406 m; painted by us ("The chin pods' paint" below) |
| `lantirn.glb` | Modern IAF's LANTIRN navigation pod | `Armament/External-stores/LANTIRN/AN-AAQ-13.ac`, `AN-AAQ-13.png`, at the real 1.99 m; painted by us ("The chin pods' paint" below) |
| `aim9x.glb` | AIM-9X (ours, the F-16I Sufa's) | `Armament/Weapons/AIM-9X/AIM-9X.ac`, `AIM-9X.png` |
| `gbu31.glb` | GBU-31, GBU-31(V)3 (the Sufa's) | `Armament/Weapons/GBU-31/GBU-31.ac`, `GBU-31.png` |
| `gbu38.glb` | GBU-38 (the Sufa's) | `Armament/Weapons/GBU-54/GBU-54.ac`, `GBU-54.png` (the laser JDAM's look) |
| `gbu32.glb` | GBU-32 (ours) | `Armament/Weapons/GBU-31/GBU-31.ac`, `GBU-31.png`, scaled to the GBU-32's length |
| `gbu31v3.glb` | GBU-31(V)3 (ours, the BLU-109's) | `Armament/Weapons/GBU-31/GBU-31.ac`, `GBU-31.png`, slimmer to the BLU-109's girth |
| `aa2.glb` | AA-2 (and the "Rockets" record, which shares its model) | MiG-21bis: `Models/Stores/R-3S/r-3s.ac`, `r-3s.png` |
| `aa8.glb` | AA-8 | MiG-29 9-12: `Models/Submodels/R-60M/R-60M.ac`, `R-60M.png` |
| `aa10.glb` | AA-10 | MiG-29 9-12: `Models/Submodels/R-27R/R-27R.ac`, `R-27R.png` |
| `aa11.glb` | AA-11 | MiG-29 9-12: `Models/Submodels/R-73/R-73.ac`, `R-73.png` |
| `r73.glb`, `r27r.glb` | Modern IAF's R-73 and R-27R (the MiG-29A's and the Yak-130's) | `aa11.glb` and `aa10.glb` at the missiles' real lengths, 2.93 m (Wikipedia, "R-73 (missile)", https://en.wikipedia.org/wiki/R-73_(missile)) and 4.08 m (Wikipedia, "R-27 (air-to-air missile)", https://en.wikipedia.org/wiki/R-27_(air-to-air_missile)), 0.10 m and 0.135 m lower, so the body's top is at the pylon's foot |
| `mig29ftk.glb` | the MiG-29's 3500 lb centreline tank | MiG-29 9-12: `Models/Submodels/PTB-1500/PTB-1500.ac`, `PTB-1500.png` |

## Changes

Made by `tools/stores/build.gd` (re-runnable; docs/aircraft-models.md §5):

1. Scaled and placed on the original game model of the store it stands in for: its length on the original's
   length (the Sufa's AIM-9X, GBU-31 and GBU-38: at the scale of the AIM-9M / MK-84 / MK-82 fitted so, their real size),
   its axis on the original's axis (the tanks and pods: their top on the original's top, where the pylon
   meets it). The laser bombs keep their bomb's girth and so are longer than the original's.
2. MK-83L and MK-84L made from the plain bomb: its fuze, tail fins and arming wire removed, the GBU-12's Paveway II
   guidance section put on its nose and its tail kit (scaled to the bomb's girth) on its tail (a GBU-16 / GBU-10
   look; inferred).
3. CBU-87: the submunitions inside left out and the mesh simplified from 23 500 to about 4 900 triangles.
4. The 300 gal tank's own pylon left out. The tanks' paint is cut out of the IAF Block 40 livery (the texture the
   F-16D uses) to the part the tank's faces use, its near-white underside (about sRGB 197, 205, 207). Since
   2026-11-20 it is darkened by a colour factor, `PAINT_TANK` (sRGB 0.77, 0.78, 0.80, about sRGB 150, 159, 165 on that
   underside), to the medium grey of the IAF's tanks: the sunlit tanks on photos of F-16Is and F-16Ds read about
   sRGB 150 to 180 in each channel, a neutral grey with a little blue, lighter than the jet's camouflage (looked at
   and sampled only, not distributed): Commons "Israeli F-16s at Red Flag.jpg" (F-16I 421 with 600 gal tanks, 2009;
   Master Sergeant Kevin J. Gruenwald, USAF, public domain), "Fueling our allies (7273096).jpg" (an F-16D's 370 gal
   tanks from above, 2022; Staff Sgt. Christian Sullivan, USAF, public domain), "Lockheed Martin F-16D Barak, Israel -
   Air Force JP7236316.jpg" (F-16D 022 with 370 gal tanks; Aldo Bidini, GFDL 1.2) and "Oferet-Yetzuka-F16I.jpg" (F-16I
   857 with 600 gal tanks and a centreline tank, 2008; Yosi Yaari, CC BY-SA 3.0).
   The 370 and 600 gal wing tanks end in a flat disc 0.6 of the tank's width, between the two level fins, as the real
   ones do (photos looked at only, not distributed): the 370 on Commons "US Air Force (USAF) personnel assigned to the
   57th Aircraft Generation Squadron, use a bobtail aircraft tow tractor to transport external wing fuel tanks, on the
   flight line at Nell - DPLA - 7ff41e0a36d90264a717f06b45d5ee3c.jpeg" (two tanks from behind on a trailer; U.S. Air
   Force, public domain); the 600 on "Israeli F-16s at Red Flag3.jpg" (F-16I 427 from behind, "201" painted on the
   disc; Tech. Sgt. Michael R Holzworth, USAF, public domain) and "F-16I Soufa 2.jpg" (F-16I 871 from the side; KGyST,
   CC BY 3.0).
5. The seeker glass and lenses (see-through in FlightGear) made opaque dark glass.
6. Every face drawn from both sides (as FlightGear marks them), smooth normals within each object's crease angle,
   one mesh per store, textures re-encoded as JPEG (512 px or less; the Soviet missiles keep their 1024 × 512).
7. The AA-2, AA-8, AA-10 and AA-11 textures (white, with no baked shading) given a light grey paint factor
   (ours, set by eye).

The Arming screen icons in `shared/extra/weapons/arm/` are renders of these models (`tools/stores/icons.gd`) under
the same licence.

## Our own

`pyth5.glb`, `gbu39.glb`, `bru61.glb`, `ter9.glb`, `bru57.glb`, `popeye.glb`, `gbu28.glb`, `spice1000.glb`, `spice2000.glb`, `spikenlos.glb` and `f15ftk610.glb` are ours,
made by `tools/stores/build.gd` from the shapes in `tools/stores/ours.gd` (no third-party mesh or texture), under the
repository's licence (GPL-3.0-or-later). Their sizes come from these sources; the rest is measured by eye on the
photos (inferred):

- Python 5: 3.1 m, 160 mm, 640 mm span: Wikipedia, "Python (missile)", https://en.wikipedia.org/wiki/Python_(missile);
  photos: Wikimedia Commons, Category:Python-5 ("Python5 missile.jpg", "Python-5-missile-0004.jpg"),
  https://commons.wikimedia.org/wiki/Category:Python-5
- GBU-39: 1.80 m, 190 mm: Boeing, "Small Diameter Bomb" product card,
  https://www.boeing.com/content/dam/boeing/boeingdotcom/defense/weapons-weapons/images/small_diameter_bomb_product_card.pdf;
  BRU-61/A 143 × 16 × 16 in: the same card; photos: Commons, Category:GBU-39 Small Diameter Bomb ("BRU-61+4xGBU-39.jpg",
  "Boeing GBU-39 Small Diameter Bomb.jpg", "SDB3.jpg"), https://commons.wikimedia.org/wiki/Category:GBU-39_Small_Diameter_Bomb
- F-15 610 US gal tank (`f15ftk610.glb`): 610 US gal: USAF, TO 1F-15E-1 ("CENTERLINE 610 GAL FUEL TANK", the
  external tanks on the centreline and the inboard wing stations), https://archive.org/details/f-15-e; 240 in (6.10 m)
  long: T. H. Thomason, "Things under wings: F4H / F-4 Phantom", Tailspin Topics, June 2013 (his reading of a McDonnell
  stores drawing; his 26 in diameter could not hold 610 US gal, so the 0.82 m across is inferred from the capacity),
  https://tailspintopics.blogspot.com/2013/06/things-under-wings-f4h-f-4-phantom.html; the profile's shape measured from
  FlightGear's F-15 tank (Zaretto's `f15c.ac`, the shape's proportions only, no mesh taken); finless, as on the photo
  "Two F-15I Ra'am.JPEG" (TSgt K. Gruenwald, USAF, public domain),
  https://commons.wikimedia.org/wiki/File:Two_F-15I_Ra%27am.JPEG
- TER-9/A and BRU-57/A (Modern IAF's racks of three Mk 82 and two GBU-38): no published dimensions found; their
  shapes and sizes are inferred, set by the bombs they carry (a beam with slanted lower sides; a beam with a
  crosspiece and two ejector housings).
- Popeye: 4.82 m, 533 mm, 1.98 m span: Wikipedia, "Popeye (missile)", https://en.wikipedia.org/wiki/Popeye_(missile),
  and FAS, "AGM-142 Have Nap", https://man.fas.org/dod-101/sys/smart/agm-142.htm; photo: Commons "Popey missile.jpg",
  https://commons.wikimedia.org/wiki/Category:Popeye_(missile)
- GBU-28: 5.82 m overall, the body 4.04 m: Wikipedia, "GBU-28", https://en.wikipedia.org/wiki/GBU-28; 14.5 in (368 mm):
  FAS, "GBU-28", https://man.fas.org/dod-101/sys/smart/gbu-28.htm; photo: Commons "F-15E gbu-28 release.jpg"
  (USAF, 2003), https://commons.wikimedia.org/wiki/File:F-15E_gbu-28_release.jpg; the wings' span is open
- SPICE 1000 / 2000: the Mk 83 / Mk 84 bodies they fit (Rafael's SPICE brochure, https://omnirole-rafale.com/wp-content/uploads/2019/10/Spice.pdf),
  12 control surfaces in three groups (Wikipedia, "Spice (bomb)", https://en.wikipedia.org/wiki/Spice_(bomb)); photos:
  Commons "ILA Berlin 2012 PD 035.JPG" and "Spice bomb front.JPG"; their lengths are open (inferred from the photos)
- Spike NLOS: 1.7 m: Janes, "Rafael unveils sixth-generation Spike NLOS",
  https://www.janes.com/defence-news/rafael-unveils-sixth-generation-spike-nlos; photo: Commons "Spike NLOS Missile
  FSMU (ADAS 2016).jpg", https://commons.wikimedia.org/wiki/Category:Spike_NLOS; its diameter is open

The photos were looked at only; none is in the repository.

Every FlightGear-derived mesh and texture comes from the FlightGear aircraft above. The placement uses only measurements of the original models
(their lengths, axes and tops); no original game data is in these files.

### The Python 4, the EL/L-8222 and the Pathfinder

`pyth4.glb`, `ell8222.glb` and `pathfinder.glb` are ours, made by `tools/stores/own_stores.py` (Blender; no third-party
mesh or texture), under the repository's licence (GPL-3.0-or-later):

- Python 4: 3.00 m, 160 mm, 500 mm span: Wikipedia, "Python (missile)", https://en.wikipedia.org/wiki/Python_(missile);
  photos on Wikimedia Commons: "Rafael Python 4.jpg" by KGyST (CC BY-SA 3.0),
  https://commons.wikimedia.org/wiki/File:Rafael_Python_4.jpg, and "Misil Rafael Python 4.jpg" by Carlos E. Perez S.L
  (CC BY-SA 4.0), https://commons.wikimedia.org/wiki/File:Misil_Rafael_Python_4.jpg; drawing: "Python-4-and-5.png" by
  Hashekemist (CC BY-SA 3.0), https://commons.wikimedia.org/wiki/File:Python-4-and-5.png
- EL/L-8222: 2.40 m, 19 by 24 cm, and the picture its shape is read off (not shipped): ELTA Systems, EL/L-8212 / 8222
  data sheet, a copy at
  https://www.mycity-military.com/uploads2/18848_169139819_ELL-821222%20-%20Jamming%20Pod.pdf (second-hand)
- Pathfinder: 198.12 cm, 24.76 cm across: Forecast International, "Pathfinder/Sharpshooter - Archived 02/2004",
  https://www.forecastinternational.com/archive/disp_pdf.cfm?DACH_RECNO=556; its shape after photographs of Taiwan's
  F-16As (not openly licensed, not shipped): F-16.net, "ROCAF F-16A block 20",
  https://www.f-16.net/g3/f-16-photos/album39/album32/aaf

### The pods' paint

The textures of `litening.glb`, `lantirn.glb`, `pathfinder.glb` and `ell8222.glb` are ours, drawn by `tools/stores/store_paint.py`
(docs/aircraft-models.md §5.7): no pixel of FlightGear's textures or of a photograph is in them. Photographs looked at, on
Wikimedia Commons:

- "Deborah Lee James visit to Israel May 3 2015 (17177752590).jpg" by U.S. Embassy Tel Aviv (CC BY-SA 2.0),
  https://commons.wikimedia.org/wiki/File:Deborah_Lee_James_visit_to_Israel_May_3_2015_(17177752590).jpg
- "Rafael Litening Pod JAS-39C.jpg" by Boevaya mashina (CC BY-SA 4.0),
  https://commons.wikimedia.org/wiki/File:Rafael_Litening_Pod_JAS-39C.jpg
- "RamatDavid 020517 Barak 02.jpg" by Oren Rozen (CC BY-SA 4.0; the Barak's own pod, its labels),
  https://commons.wikimedia.org/wiki/File:RamatDavid_020517_Barak_02.jpg
- "Spice Bomb and Litening Pod.jpg" by rhk111 (CC BY-SA 4.0),
  https://commons.wikimedia.org/wiki/File:Spice_Bomb_and_Litening_Pod.jpg
- "USMC-01387.jpg" by US Marine Corps (public domain),
  https://commons.wikimedia.org/wiki/File:USMC-01387.jpg
- "USMC-18304.jpg" by US Marine Corps (public domain),
  https://commons.wikimedia.org/wiki/File:USMC-18304.jpg
- "Israeli F-16s at Red Flag.jpg" by MSgt Kevin J. Gruenwald, US Air Force (public domain),
  https://commons.wikimedia.org/wiki/File:Israeli_F-16s_at_Red_Flag.jpg
- "F-15E LANTIRN pod.jpg" by US Air Force (public domain),
  https://commons.wikimedia.org/wiki/File:F-15E_LANTIRN_pod.jpg
- "Ywsnp 1b (24176532899).jpg" by Greg Goebel (CC BY-SA 2.0),
  https://commons.wikimedia.org/wiki/File:Ywsnp_1b_(24176532899).jpg
