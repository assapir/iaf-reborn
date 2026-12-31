# Credits

The credits roll when you quit from the menus, as in the original. The code is in iaf-reborn/menu/credits_roll.gd.

* **Trigger**: QUIT → "Are you sure you want to quit the game?" → Yes. The roll runs only when the game was started
  without arguments (`./iafjets`).
* **Content**: our credits first, in the original's fonts and colour, the game's version under "IAF-REBORN" (the
  `version` line, [release.md](release.md) §3); then the original's `credits.trx` over the
  `cr0..cr8` screens with `credits.wav`. How the original's roll works: docs/front-end.md §4.1.
* **End**: a key or a mouse button ends the roll, and then the game exits.

## Adding a credit

Every credit both games show is in **shared/credits.json**, one file the screens read; keep the credits out of the
scripts. This page is its human copy: `tools/doclint.py` checks that it names every source of its `"sim"` list.

| list | read by |
|---|---|
| `roll` | the original game's credits roll on Quit (`iaf-reborn/menu/credits_roll.gd`) |
| `attributions` | the original game's setup wizard: Attributions (`iaf-reborn/setup/wizard.gd`), one BBCode bullet each |
| `sim` | Modern IAF's setup wizard: Credits, and its front end's Credits page: `name`, `use` (the strings key of what it is for), `lines` (the licence lines); the game manual's Attributions appendix (modern-iaf/docs/manuals.md §3), which also shows each source's `licence` (its short name) and `link` |
| `made_with` | the tools the game and its manuals are made with, the same fields: Modern IAF's setup wizard and Credits page after `sim`, and the game manual's Attributions appendix |

Each `roll` entry is one line:

```json
{"style": "role", "text": "Created by", "he": "יוצר"},
{"style": "name", "text": "Assaf Sapir", "he": "אסף ספיר"},
```

* `text`: the English line.
* `he`: the Hebrew line (optional; without it the Hebrew roll shows `text`). Hebrew is drawn with Arial as the
  fallback font, because Gill Sans has no Hebrew letters.
* `style`: one of the original's line styles:

| style | looks like (credits.trx) | font |
|---|---|---|
| `heading` | "PIXEL TEAM", "EA TEAM" | Gill Sans (cr4.ttf) 20 pt (`\f0\fs40`) |
| `role` | "Creative Director" | Gill Sans Condensed (cr1.ttf) 20 pt (`\f1\fs40`) |
| `name` | "Ramy Weitz" | Gill Sans 20 pt (`\f0\fs40`) |
| `small` | "ROHR PRODUCTIONS LTD. & C.N.E.S" | Gill Sans 16 pt (`\fs32`) |
| `gap` | the empty line between groups | empty 12 pt line (`\fs24\par`) |
| `blank` | an empty full-size line | empty 20 pt line (`\fs40\par`) |
| `imagery` | the terrain imagery section (below) | its `text` as a `role` line, then `small` lines |

The original's own pattern is `gap`, a `role`, then one or more `name`s. A long line wraps inside the original's
margins: 70 px on both sides of the 640 px screen.

## Model credits

Each third-party model or picture carries its full credit next to it; the roll (`shared/credits.json` `roll`) shows a line
for each.

| Model | Based on | Licence | Full credit |
|---|---|---|---|
| Detailed F-16D and F-16I Sufa (docs/aircraft-models.md, docs/f16i.md §8.1) | the FlightGear F-16, https://github.com/NikolaiVChr/f16, by Erik Hofman, Nikolai V. Chr., J Maverick 16, Pensacola and the other authors in its `authors.txt`; its centreline pylon, and the Sufa's conformal fuel tanks and P&W nozzle, come from the same project; the Barak's paint is ours (`tools/f16/barak.py`), after photographs on Wikimedia Commons, not shipped: "F-16D--Our-IDF-2018-IZE-239" by Zachi Evenor and MathKnight (CC BY 2.0), "RamatDavid 020517 Barak 02" and "03" by Oren Rozen (CC BY-SA 4.0), "Operation Guardian of the Walls May 2021 (51191995533)" and "(51192554304)" by the IDF Spokesperson's Unit (CC BY-SA 3.0) and "XXXII" by Amit Agronov (CC BY-SA 3.0), "Landing and Take-Off Exercise (3)" by the Israel Defense Forces (CC BY-SA 3.0) | GPL 2.0 or later | `shared/extra/models/f16/SOURCES.md` (commit, authors, changes, the photo references) |
| 3D F-16 cockpit (docs/cockpit.md "3D cockpit") | the FlightGear F-16's cockpit (`Models/Cockpit/`), https://github.com/NikolaiVChr/f16, 3D work by J Maverick 16, textures and layout by Martin "Pegasus" Schmitt and Prohm "Rama" Snitwong, MFD / HUD / cockpit changes by Nikolai V. Chr., with Jonathan Redpath, Erik Hofman and the other authors in its `authors.txt` | GPL 2.0 or later | `shared/extra/models/cockpit3d/SOURCES.md` (commit, authors, files, changes) |
| Detailed stores (docs/aircraft-models.md §5), Modern IAF's Litening targeting pod among them | the FlightGear F-16's weapons and external stores (`Models/Armament/`; the Litening: its `LITENING_AT/AN-AAQ-28.ac`), https://github.com/NikolaiVChr/f16, 3D work by J Maverick 16, with Nikolai V. Chr., Erik Hofman and the other authors in its `authors.txt`; the tanks' paint from its IAF livery, Modern IAF's F-16 wing tanks and chin pods painted by us (`tools/stores/store_paint.py`), the pods after photographs on Wikimedia Commons, not shipped: "Deborah Lee James visit to Israel May 3 2015 (17177752590)" by U.S. Embassy Tel Aviv (CC BY-SA 2.0), "Rafael Litening Pod JAS-39C" by Boevaya mashina (CC BY-SA 4.0), "Spice Bomb and Litening Pod" by rhk111 (CC BY-SA 4.0), "RamatDavid 020517 Barak 02" by Oren Rozen (CC BY-SA 4.0), "USMC-01387" by US Marine Corps (public domain), "USMC-18304" by US Marine Corps (public domain), "Israeli F-16s at Red Flag" by MSgt Kevin J. Gruenwald, US Air Force (public domain), "F-15E LANTIRN pod" by US Air Force (public domain), "Ywsnp 1b (24176532899)" by Greg Goebel (CC BY-SA 2.0) | GPL 2.0 or later | `shared/extra/models/stores/SOURCES.md` (commit, authors, files, changes) |
| Detailed Soviet stores (docs/aircraft-models.md §5) | the FlightGear MiG-21bis's R-3S (AA-2), https://github.com/l0k1/MiG-21bis, by the OPRF MiG-21bis team (Petar Jedvaj, JMav-16, NikolaiVChr, pinto and the other authors in its `MiG-21bis-set.xml`); the FlightGear MiG-29 9-12's R-60M (AA-8), R-27R (AA-10, and Modern IAF's R-27R), R-73 (AA-11, and Modern IAF's R-73) and PTB-1500 tank, https://github.com/Mercenary-Mercury/MiG-29_9-12, by Sergey "Mercenary_Mercury" Salov | GPL 3.0 | `shared/extra/models/stores/SOURCES.md` |
| The pilot's body in Modern IAF's 3D cockpits, the man's and the woman's (modern-iaf/docs/cockpit.md §5.3) | MakeHuman and MPFB: the MakeHuman system assets (the base body and its game-engine skeleton), https://static.makehumancommunity.org/mpfb.html, made into the body with MPFB 2.0.18 for Blender; the flight suit: Coverall by Elvaerwyn, "elvs_male_coveralls_1" from the MakeHuman Suits03 asset pack, https://static.makehumancommunity.org/assets/assetpacks/suits03.html, recoloured, cut and fitted by us; the G-suit, harness, gloves, boots and kneeboard ours | CC0 1.0 (MakeHuman); CC BY, no version given (the coverall) | `shared/extra/models/cockpit3d/SOURCES.md` |
| Detailed MiG-29 (docs/aircraft-models.md §7; Modern IAF's weapons range draws its MiG-29 hulk, `shared/extra/models/mig29_hulk/`, from it) | the FlightGear MiG-29 9-12, https://github.com/Mercenary-Mercury/MiG-29_9-12 (commit d4a299b), external model by Enrique Laso Leon, FDM, cockpit and submodels by Sergey "Mercenary_Mercury" Salov; its pilot, K-36DM seat and default livery | GPL 3.0 | `shared/extra/models/mig29/SOURCES.md` |
| Yak-130 model: Iran's Yak-130 jets (modern-iaf/docs/campaign-plan.md §16.2) | the FlightGear Yak-130, https://github.com/FGMEMBERS/Yak-130 (commit ecc7910), by pjedvaj, StuartC and Tomaskom; its default livery repainted in Iran's colours with our markings; its crew and seats the FlightGear MiG-29 9-12's pilot and K-36DM seat (above) | GPL 3.0 | `shared/extra/models/yak130/SOURCES.md` |
| Detailed F-15 (docs/aircraft-models.md §6), Modern IAF's F-15I Ra'am (docs/f15i.md §7.1) and F-15C Baz (modern-iaf/docs/research/f15baz.md §6) and the shell of its and the F-15C Baz's 3D cockpits: the tub, seat, walls, windscreen arch, canopy and dial faces (`all-interior`; docs/f15i.md §4.1) | the FlightGear F-15C/D, https://github.com/Zaretto/fg-aircraft (`aircraft/F-15`, commit 062cb58), 3D model by Enrique Laso, rig and systems by Richard Harrison (Zaretto), cockpit textures by GeneB; its grey livery, its IAF F-15I livery (69 Squadron, tail 269; the F-15I Ra'am, §6.7), its rear cockpit and IAF pilot patch | GPL 2.0 only (the author, fg-aircraft issue #211); setup downloads and converts it on the player's machine (reborn's `models` step and Modern IAF's `sim-models`, the same files), so the repo and the game's distribution hold none of it. Pictures rendered from it may be committed and published (the public site's among them); its credit is in this file and on the sim's Attributions screen, which the public site's footer points to. Measurements taken on the model (points, fitted shapes, UVs into its texture atlas) are committed; the model and its textures never are | `crates/iaf-tools/src/f15.rs` (files, checksums, changes); `crates/iaf-tools/src/raam.rs` (the Ra'am) |
| F-35I Adir (docs/f35i.md) | "Lockheed Martin F35 Lightning II" by andertan, https://sketchfab.com/3d-models/lockheed-martin-f35-lightning-ii-db911de503c74285a8d506951df786d6 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/planes/f35i/CREDITS.md` |
| F-35I 116 Squadron badge | "IAF Squadron 116 Adir.png" by the IDF Spokesperson's Unit, https://commons.wikimedia.org/wiki/File:IAF_Squadron_116_Adir.png | CC BY-SA 3.0, https://creativecommons.org/licenses/by-sa/3.0/ | `shared/extra/planes/f35i/CREDITS.md` |
| F-15I paint, gear and pods: the Ra'am's (Modern IAF; docs/f15i.md §7.1) | our own: the paint's rules (`crates/iaf-tools/src/raam_paint.rs`), the drawn details (`tools/f15i/raam_sheets.py`), the gear and the pods' pylons (`tools/f15i/raam.py`), the pods' shapes the FlightGear F-16's (GPL 2.0 or later, above), after photographs on Wikimedia Commons, not shipped: "F-15I(4)" by י. א. פליישר (CC BY-SA 4.0), "F-15I vs Iranian strikes on Israel 02" by the IDF Spokesperson's Unit (CC BY-SA 3.0) and "Two F-15I Ra'am" by TSgt Kevin J. Gruenwald, US Air Force (public domain); 69 Squadron's fin art traced from "Hatzerim 240613 Raam" by Oren Rozen, https://commons.wikimedia.org/wiki/File:Hatzerim_240613_Raam.jpg; the camouflage pattern traced from "F-15I" by Heziss (Hezi Shmueli), https://commons.wikimedia.org/wiki/File:F-15I.jpg; the sides' camouflage and the small details drawn after "IAF-F-15I-Raam--Independence-Day-2017-Tel-Nof-IZE-162" and "-180" by MathKnight and Zachi Evenor (CC BY 4.0, https://creativecommons.org/licenses/by/4.0/), "F-15I(2)" and "F-15I(8)" by י. א. פליישר (CC BY-SA 4.0) and "F-15I Ra'am refule" by Tech. Sgt. Kevin Gruenwald, US Air Force (public domain) | CC BY-SA 3.0, https://creativecommons.org/licenses/by-sa/3.0/; CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ | `shared/extra/planes/f15i/CREDITS.md`; `tools/f15i/trace.py` (the photos, the landmarks, the tracing) |
| F-15C paint and markings: the Baz's (Modern IAF; modern-iaf/docs/research/f15baz.md §6) | our own: the paint's rules (`crates/iaf-tools/src/baz_paint.rs`), the drawn details (`tools/f15baz/baz_sheets.py`) after photographs on Wikimedia Commons, not shipped: "IAF-F-15C-Baz--Independence-Day-2017-Tel-Nof-IZE-082", "-084" and "-086" by MathKnight and Zachi Evenor (CC BY 4.0), "PikiWiki Israel 77274" and "77380" by דוידי ורדי (CC BY 2.5), "RamatDavid 020517 Eagle 01" by Oren Rozen (CC BY-SA 4.0), "F-15C (Baz) 810", "818" and "583" by Alan Wilson (CC BY-SA 2.0); the digits and the jets' names (`tools/f15baz/names.py`, lettered in the font Gveret Levin, SIL Open Font License 1.1, https://github.com/google/fonts/tree/main/ofl/gveretlevin); the bird of prey, 133 Squadron's badge and band traced from "PikiWiki Israel 77274 f15 quotbazquot" by דוידי ורדי (Davidi Vardi), https://commons.wikimedia.org/wiki/File:PikiWiki_Israel_77274_f15_quotbazquot.jpg; 106 Squadron's badge and stripes traced from "McDonnell Douglas F-15C-28-MC Eagle (Baz) '818'" by Alan Wilson, https://commons.wikimedia.org/wiki/File:McDonnell_Douglas_F-15C-28-MC_Eagle_(Baz)_%E2%80%98818%E2%80%99_(48644369646).jpg | CC BY 2.5, https://creativecommons.org/licenses/by/2.5/; CC BY-SA 2.0, https://creativecommons.org/licenses/by-sa/2.0/; the reference photos also CC BY 4.0, CC BY-SA 4.0; SIL OFL 1.1 (the names' font) | `shared/extra/planes/f15c/CREDITS.md`; `tools/f15baz/trace.py` |
| F-15I formation lights: their look (docs/f15i.md §4.1) | "Day and night, eagles fight (7010123).jpg" (US Air Force) on Wikimedia Commons, not shipped | public domain (US Government work) | `shared/terrain/night_lights.gd` `add_strips` |
| F-35I paint (docs/f35i.md §5.1) | our own drawings (`tools/f35i/skin_sheets.py`) after photographs on Wikimedia Commons, not shipped: the Red Flag-Nellis 23-2 photos of 901, 905 and 926 by William Lewis (US Air Force), "F-35I-Adir-0296" (William Lewis, edited by MathKnight), "IAF-F-35I-2016-12-13" by Major Ofer (Israeli Air Force), "The Southern Lions. Squadron 116. I" by the IDF Spokesperson's Unit, "IDF Squadron 116. II" by Amit Agronov (IDF Spokesperson's Unit) | public domain; CC BY-SA 4.0; CC BY 4.0; CC BY-SA 3.0 | `shared/extra/planes/f35i/CREDITS.md` |
| F-35I formation lights: their number, place, length and slant (docs/f35i.md §5.1) | "RAF Lakenheath conducts night flight operations (7385681).jpg" and "(7385683).jpg" (Senior Airman Koby Saunders, US Air Force), "Night ops at the Liberty Wing (7522266).jpg" (Airman 1st Class Olivia Gibson, US Air Force) and "F35 Lighting II Aerial Refuel 160621-M-CK339-056.jpg" (Lance Cpl. Jeremy Laboy, US Marine Corps) on Wikimedia Commons, not shipped | public domain (US Government work) | `shared/extra/planes/f35i/airframe.json` `exterior_lights` |
| F-15I cockpit references: the Ra'am's front panel and its fit (Modern IAF; docs/f15i.md §4.1) | the front panel's drawing, its texture and item outlines (`tools/f15i/panel/`) from TO 1F-15E-1, foldout FO-3 (US Air Force); its colours and fit after the USAF photographs "F-15e cockpit.jpg" and "F-15E Cockpit Cleaning.jpg" (TSgt R. Reynolds) on Wikimedia Commons, not shipped; the fuel selector's lever after "F-15 Eagle Cockpit.jpg" (USAF, DF-ST-82-05603) and "F-15J cockpit.jpg" (Sota Inoue, CC BY-SA 4.0), not shipped; the throttles (both F-15s') after NASA's "F-15 PCA (Propulsion Controlled Aircraft) simulation cockpit (EC90-227-1).jpg" (Wikimedia Commons, public domain), not shipped; the arch and the canopy's front frame (`tools/f15i/arch.py`) after those two and "Capt. Nicole M. Malachowski, 494th FS fighter pilot, sits in an F-15E Strike Eagle.jpg" (SSgt Tony R. Tolley, USAF), DF-ST-86-03910 (SSgt Donald S. McMichael, USAF), "F-15D Eagle Cockpit.jpg" (Theodore J. Koniares) and "F-15E cockpit.JPG" (Gothic2, CC BY 3.0), not shipped; the seat's frame and handles after "Egress, PHASE work on F-15E Strike Eagle" (USAF, DVIDS 7055891), not shipped; the canopy's hinge and opening measured on "F-15 at MAKS-2011 airshow.jpg" (Nockson, CC BY-SA 3.0) and "F-15C Eagle at the Cape Cod Air Show and Open House in 2007.jpg" (Ktr101, CC BY-SA 4.0), not shipped | public domain (US Government work) | `tools/f15i/panel/` |
| F-15C Baz cockpit references: the upgraded front cockpit (Modern IAF; modern-iaf/docs/research/f15baz.md §3.3) | the panel's and consoles' places and words from TO 1F-15A-1's cockpit foldouts (US Air Force); the F-15's look after USAF photo 150817-F-IO108-010 (National Museum of the United States Air Force), its stick grip (both F-15s') after "44th FS, 18th OSS provide STEM education 160422-F-GR156-141.jpg" (Senior Airman John Linzmeier, USAF, Wikimedia Commons), "F-15E Cockpit Cleaning.jpg" (TSgt R. Reynolds) and "F-15 Eagle Cockpit.jpg" (USAF), not shipped | public domain (US Government work) | `tools/f15c/` |
| F-35I cockpit references: the 3D cockpit's parts and paints (docs/f35i.md §4.6) | modelled by us after public-domain photographs: "BSDA Day 1 - Deputy Chief of Mission Michael Dickerson visit (55271792185).jpg" (U.S. Embassy Romania, 13 May 2026), "US Navy 120120-D-BW835-017 …" (Erin A. Kirk-Cuomo, US Department of Defense, the test jet CF-1), "F-35 training system, logistic system ready for operations 150630-M-EG514-000.jpg" (Cpl. Michael Thorn, US Marine Corps), all on Wikimedia Commons, and https://www.dvidshub.net/image/6241877 (A1C Brooke Moeder, US Air Force), https://www.dvidshub.net/image/5993318 (US Marine Corps, the demonstrator at MCAS Futenma) | public domain (US Government works) | `docs/f35i.md` §4.6 |
| S-300 launcher model: the S-300 battery's launchers (docs/ai.md §15.4) | "S-300 5P85 Launcher with 9M83 Missiles" by xFORTUNAx, https://sketchfab.com/3d-models/s-300-5p85-launcher-with-9m83-missiles-da2204450fda471a949e4100e62e14a4 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/s300_5p85/license.txt` |
| 30N6E radar model: the S-300's track radar on its 40V6M tower (docs/ai.md §15.4) | "30N6E 'Flap Lid' B Phased Array Radar" by aardque, https://sketchfab.com/3d-models/30n6e-flap-lid-b-phased-array-radar-12d2dea1efbf4296891e512b16c57880 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/radar_30n6e/license.txt` |
| Tor-M1 model (docs/ai.md §15.4) | "Tor-M1 SAM with 9M331 Missiles (Animated)" by xFORTUNAx, https://sketchfab.com/3d-models/tor-m1-sam-with-9m331-missiles-animated-4cc7af0120ac460b96aabd5135f63b70 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/tor_m1/license.txt` |
| ZSU-23-4 model (docs/ai.md §15.4) | "Lowpoly Zsu-23-4" by SIpriv, https://sketchfab.com/3d-models/lowpoly-zsu-23-4-53bea8003bfc4a80b429d4f1f5d9206c | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/zsu23_4/license.txt` |
| Shahed-136 model: the one-way attack drones (docs/ai.md §16) | "Shahed 136" by faintastic, https://sketchfab.com/3d-models/shahed-136-bc8754128c9d48c48baadeff1db8f0c7 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/shahed136/license.txt` |
| T-72 model: the enemy armour ground target (`target_t72`) | "Low Poly T-72 Tank - Game Ready" by Mr. The Rich, https://sketchfab.com/3d-models/low-poly-t-72-tank-game-ready-8c9d0d6640a244e39082cd9fdf565cef | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/t72/license.txt` |
| Ural-4320 model: the convoy ground target (`target_ural`) and the S-300 network's 54K6E2 command post | "Ural 4320" by Brout, https://sketchfab.com/3d-models/ural-4320-f953c51a5dbc4a15949f4dcc0905c4e8 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/ural4320/license.txt` |
| MAZ-543 model: the chassis of the S-300's 64N6E2, 96L6E and 30N6E2 radar trucks (docs/ai.md §15.4) | "MAZ-543 Uragan 9P117" by Muhamad Mirza Arrafi, https://sketchfab.com/3d-models/maz-543-uragan-9p117-2dcaca61c4b9470cb0d8705a12097cef (tagged by its author as made with AI) | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/radar_30n6e2/license.txt` (the same beside the other two) |
| Tamir model: Iron Dome's interceptor (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Tamir / Irondome Missile" by netanel246135, https://sketchfab.com/3d-models/tamir-irondome-missile-1687bfb21ae0442d995d1507c97fa49b | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/tamir/license.txt` |
| Emad model: an Iranian ballistic missile (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Emad" by JamesMartinCNS, https://sketchfab.com/3d-models/emad-fef04dfdbd2743e3b73dafaa70df6772 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/emad/license.txt` |
| Ghadr-1 model: an Iranian ballistic missile (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Ghadr-1" by JamesMartinCNS, https://sketchfab.com/3d-models/ghadr-1-3c00e3992c874da4ac4b43466cc94931 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/ghadr1/license.txt` |
| Shahab-3 model: an Iranian ballistic missile (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Shahab-3" by JamesMartinCNS, https://sketchfab.com/3d-models/shahab-3-4fd51670824f4553a9a3186fbbb26576 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/shahab3/license.txt` |
| Paveh model: an Iranian cruise missile (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Paveh" by Chenzoss, https://sketchfab.com/3d-models/paveh-a50623d70b8a4555bdeee0b282550159 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/paveh/license.txt` |
| Iron Dome launcher model (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Iron Dome Missile Defense System" by Chenzoss, https://sketchfab.com/3d-models/iron-dome-missile-defense-system-4c9aab0f3c014274b921e0a8c3638eee | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/irondome_launcher/license.txt` |
| Arrow launcher model (the Epic Fury campaign, modern-iaf/docs/campaign-plan.md) | "Israels Arrow-3 Missile Defense System" by Chenzoss, https://sketchfab.com/3d-models/israels-arrow-3-missile-defense-system-8da85bde4ad34980befc9f8dbd148b08 | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/arrow_launcher/license.txt` |
| Python 4, EL/L-8222 and Pathfinder models (docs/aircraft-models.md §5.6) | our own (`tools/stores/own_stores.py`); the Python 4's shape and paint after pictures on Wikimedia Commons, not shipped: "Rafael Python 4" by KGyST and "Python-4-and-5" by Hashekemist (CC BY-SA 3.0), "Misil Rafael Python 4" by Carlos E. Perez S.L (CC BY-SA 4.0) | the repository's | `shared/extra/models/stores/SOURCES.md` |
| Prologue models: the Kheibar Shekan, the Shahed-238, Arrow 2, Arrow 3, the Stunner and David's Sling's launcher (modern-iaf/docs/campaign-plan.md §16.9) | our own (`tools/enemy_models/missiles.py`); their shape and paint after photographs on Wikimedia Commons, not shipped: "Kheybar Shekan missile system.jpg" by M. Sadegh Nikgostar (CC BY 4.0), "Arrow 2 Missile experiment 2020 1.jpg" by the IDF Spokesperson's Unit (CC BY-SA 3.0), "Arrow anti-ballistic missile launch.jpg" and "Arrow-3 Feb-25-2013.jpg" by the US Missile Defense Agency (public domain), "Arrow 3, ILA 2024, Schoenefeld (ILA45487).jpg" by Matti Blume (CC BY-SA 4.0), "IAF-Arrow-3-חץ-px1066x666.jpg" by the Administration for the Development of Weapons and Technological Infrastructure (CC BY-SA 4.0), "Reuven Rivlin visit to Rafael, March 2018 (5343).jpg" by Amos Ben Gershom / GPO (CC BY-SA 3.0), "David-Sling-0016.jpg" by the IDF Spokesperson's Unit (CC BY-SA 3.0), "U.S., Israeli Officials Visit Juniper Cobra 2016 (24630139273).jpg" by the U.S. Embassy Tel Aviv (CC BY 2.0), "SecDef Austin visit to Israel April 2021 (51112419775).jpg" by Matty Stern (CC BY 2.0), "August 2024 National Aerospace Park tour for journalists (20).jpg" by Masoud Shahrestani (CC BY 4.0) | the repository's | `shared/extra/models/<id>/license.txt` |
| Shoulder-fired teams and enemy missiles: the Strela-2M and Igla teams, the S-300's 48N6E2, the Tor's 9M331, the Igla's 9M39 and the Strela's 9M32M (docs/ai.md §15.4) | our own (`tools/enemy_models/manpads.py`, `tools/enemy_models/missiles.py`); the men's bodies, clothes, shoes and skin from the MakeHuman system assets, https://static.makehumancommunity.org/, posed with MPFB 2 and recoloured by us; the shapes and paint after photographs on Wikimedia Commons, not shipped: "SA-7b", "SA-7b components", "SA-7a Strela", "Soldier with a SA-7b MANPADS", "Dayton, Ohio - SA-7b Grail", "SA-18 misil y lanzador" and "SA-16 and SA-18 missiles and launchers" (public domain); "9K38 Igla in the Belgrade Aviation Museum (cropped)" by David Holt (CC BY-SA 2.0); "UA DShV training Igla 01" and "02" by АрміяInform (CC BY 4.0); "9M330 surface-to-air missile of Tor system" and "Транспортно-пусковой контейнер с ЗУР 5В55 ЗРК С-300П - Парка Патриот 01" by Vitaly V. Kuzmin (CC BY-SA 4.0) | CC0 1.0 (MakeHuman) | `shared/extra/models/igla_team/license.txt` (one beside each model) |
| Control towers of Hatzerim, Ramat David and Tel Nof (modern-iaf/docs/base-furniture.md §5) | our own (`crates/iaf-avionics/src/scenery/base_buildings.rs`); their shape and paint after photographs on Wikimedia Commons by the IDF Spokesperson's Unit, not shipped: "ATC tower in Hazerim IAF base" 1 and 2, "ATC tower in Ramat David IAF base" 1 and 2, "ATC tower in Tel Nof IAF base", https://commons.wikimedia.org/wiki/File:ATC_tower_in_Tel_Nof_IAF_base.jpg | photographs CC BY-SA 3.0, https://creativecommons.org/licenses/by-sa/3.0/ | modern-iaf/docs/base-furniture.md |
| Campaign target models: the Emad launcher, the Matla-ul-Fajr radar, the Thar-Allah headquarters, the air force command centre, the Qods Aviation, Khojir and Isfahan plants and the hardened aircraft shelter (modern-iaf/docs/campaign-plan.md §16.10) | our own (`tools/enemy_models/targets.py`); their shape and paint after photographs on Wikimedia Commons, not shipped: "2019 Sacred Defence Week parade (229).jpg" and "(232).jpg" by Majid Asgaripour / Mehr News Agency (CC BY 4.0), "Sacred Defence Week parade 2016 in Tehran (164).jpg" by Hamid Reza Nikahd / Javan Online (attribution), "2023 IRGC Aerospace Force achievements Exhibition in Kermanshah (021).jpg" by Yahya Biabadi / Mehr News Agency (CC BY 4.0), "2023 IRGC Aerospace Force achievements Exhibition in Isfahan (10).jpg" by Morteza Salehi / Tasnim News Agency (CC BY 4.0), "Eqtedar 40 defence exhibition (2020) (048).jpg" by Mohammadreza Abbasi / Mehr News Agency (CC BY 4.0); the shelter after Vantor's satellite imagery of Isfahan's 8th Tactical Air Base (2026) as published by The War Zone, looked at only, and its OpenStreetMap outlines (ways 1198397958-61); the headquarters', the command centre's, the Qods and the Khojir plants' outlines from OpenStreetMap (© OpenStreetMap contributors); the launcher carries the Emad model above, both vehicles the Iveco Trakker model below | the repository's; the outlines ODbL 1.0, https://www.openstreetmap.org/copyright; the Emad model CC BY 4.0 | `shared/extra/models/<id>/license.txt` |
| Weapons range models: the strafe panel, the marking tyre, the towed target's sled and its tractor, the F-16 and MiG-29 hulks (modern-iaf/docs/data-formats.md §4, §5.2) | our own (`tools/enemy_models/range.py`), after the figures of AFI 13-212 volume 2 (US Air Force) and, not shipped, "Strafe run 150609-F-LM669-391.jpg" (US Air Force) and "Strafing targets on Holbeach range - geograph.org.uk - 641307.jpg" (CC BY-SA 2.0), both on Wikimedia Commons; the hulks are made from the FlightGear F-16 and MiG-29 above; the tractor is the Iveco Trakker model below; textures from ambientCG (CC0 1.0) | the repository's; the hulks GPL 2.0 or later (F-16) and GPL 3.0 (MiG-29); the tractor CC BY 4.0 | `shared/extra/models/<id>/license.txt` |
| Iveco Trakker model: the campaign targets' tractor (the Emad launcher, the Matla-ul-Fajr radar) | "2007 Iveco Trakker 420 6x4" by tonielpro520, https://sketchfab.com/3d-models/2007-iveco-trakker-420-6x4-711d1d0eae1e47d9b797d46634ee487e (the user's own download of 9 December 2026, `assets/source/campaign_models/`); repainted and baked by us onto our own low-poly tractor (`tools/enemy_models/targets.py`) | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ | `shared/extra/models/emad_tel/license.txt`, `shared/extra/models/matla_ul_fajr/license.txt` |
| Israeli radar and target barge models: the EL/M-2084 of Iron Dome and of David's Sling, the Super Green Pine (docs/ai.md §27.6) and the weapons range's target barge (modern-iaf/docs/data-formats.md §5.1) | our own (`tools/enemy_models/israel_radars.py`); the radars' shape and paint after photographs on Wikimedia Commons, not shipped: "Iron Dome radar.jpg" by the IDF / Natan Flayer (CC BY-SA 2.0), "MMR-Compact.jpg" and "MMR-Testing.jpg" by JamesBondonMission (CC BY-SA 4.0), "ELM-2080-2080S 1 825x515 0.jpg" uploaded by Devansh Bansal (CC BY-SA 4.0), and the manufacturer's brochure, looked at only; the barge after photographs by D. S. Resch, U.S. Marine Corps (https://www.dvidshub.net/image/8217959, public domain), not shipped | the repository's | `shared/extra/models/<id>/license.txt` |
| Eitam and tanker models: the Eitam (the IAF's G550 CAEW, docs/ai.md §24.3), the KC-46A Gideon and the 707 Re'em (modern-iaf/docs/research/air-refuelling.md §8.1) | our own (`tools/eitam/eitam.py`, `tools/tanker/build.py`); the Eitam's shape and paint after photographs on Wikimedia Commons, not shipped: 537 at Le Bourget 2008 by Aeroprints.com (CC BY-SA 3.0), 569 at Aero India 2009 by Sean D'Silva (GFDL 1.2), 537 in flight 2015 by Zigi (CC BY-SA 4.0); the tankers from published dimensions, the KC-46A's shape and paint after photographs of the IAF's Gideon on Wikimedia Commons by the IDF Spokesperson's Unit (CC BY-SA 3.0), its boom after US Air Force photographs there (public domain), the Re'em's shape and paint after photographs of the IAF's 707s on Wikimedia Commons by Mike Freer (GFDL 1.2), Amit Agronov (CC BY-SA 3.0), Alan Wilson (CC BY-SA 2.0), Oren Rozen (CC BY-SA 3.0 and 4.0), Jerry Gunner (CC BY 2.0) and William Lewis, US Air Force (public domain); none shipped (`shared/extra/models/tanker/SOURCES.md`) | the repository's | The Eitam (G550 CAEW), the KC-46A Gideon and the 707 Re'em are our own models (tools/eitam, tools/tanker). The Eitam's shape and paint after photographs on Wikimedia Commons: 537 at Le Bourget 2008 by Aeroprints.com (CC BY-SA 3.0), 569 at Aero India 2009 by Sean D'Silva (GFDL 1.2), 537 in flight 2015 by Zigi (CC BY-SA 4.0). The KC-46A's shape and paint after photographs of the IAF's Gideon on Wikimedia Commons by the IDF Spokesperson's Unit (CC BY-SA 3.0), its boom after US Air Force photographs there (public domain). The Re'em's shape and paint after photographs of the IAF's 707s on Wikimedia Commons by Mike Freer (GFDL 1.2), Amit Agronov (CC BY-SA 3.0), Alan Wilson (CC BY-SA 2.0), Oren Rozen (CC BY-SA 3.0 and 4.0), Jerry Gunner (CC BY 2.0) and William Lewis, US Air Force (public domain) |
| Ground equipment and parachutes (Modern IAF; modern-iaf/docs/base-furniture.md §5.1, docs/f15i.md §4.7) | our own (`tools/ground_kit/`); the equipment shaped after photographs on Wikimedia Commons, not shipped, by the U.S. Air Force (public domain), McKaby and Noah Wulf (CC BY-SA 4.0) and the IDF Spokesperson's Unit (CC BY 2.0); the pilot under the parachute from the MakeHuman body and the Coverall by Elvaerwyn above | the repository's; the body CC0 1.0, the flight suit CC BY | `shared/extra/models/ground_kit/license.txt`, `shared/extra/models/parachute/license.txt`; the photographs in base-furniture.md |
| The setup wizard's icon (docs/setup.md) and the Windows installer's | "Roundel of Israel.svg" by Zscout370, https://commons.wikimedia.org/wiki/File:Roundel_of_Israel.svg, with our "REBORN" banner | CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ | `iaf-reborn/setup/icon.svg`; its Windows icon `iaf-reborn/branding/icon.ico` (the installer, the shortcuts) |

The enemy models (Modern IAF) are Sketchfab downloads, made once from the user's own download of 22 November 2026
(`assets/source/enemy_models/`) by `tools/enemy_models/convert.py` and committed, so setup never needs a Sketchfab
login. Changes: the display props beside the vehicles left out (a spare missile, a reload rack); scaled to the real
vehicle; turned and set on the ground; joined, the big parts decimated; the textures shrunk to 1024 px at most (512 px
for the ZSU-23-4, the Shahed-136 and the T-72) and stored as JPEG; the Shahed-136 recoloured by us (the blue nose band black, the body a light grey, after Iranian photographs on Wikimedia Commons); the Tor-M1's animations left out. The 64N6E2 and 96L6E search radars and the 30N6E2 are our own models (`tools/enemy_models/radars.py`, docs/ai.md §15.4) on the MAZ-543 chassis from "MAZ-543 Uragan 9P117" (the user's own download of 24 November 2026): its R-17 missile, erector, cradle and launcher gear cut off, scaled to 11.66 m, its camouflage repainted the olive of the other S-300 parts, the textures stored as JPEG. The Eitam (the IAF's G550 CAEW) is our own low-poly model (`tools/eitam/eitam.py`, docs/ai.md §24.3), its markings ours (`tools/eitam/markings.png`, drawn with ImageMagick), its shape and paint matched to photographs on Wikimedia Commons (not shipped; credited in docs/ai.md).

The missile and launcher models (Modern IAF, for the Epic Fury campaign) are Sketchfab downloads, made once
from the user's own download of 6 December 2026 (`assets/source/campaign_models/`) by `tools/enemy_models/convert.py`
and committed, so setup never needs a Sketchfab login. Changes: scaled to the real size (the Tamir 3 m, the Emad and the
Ghadr-1 15.86 m, the Shahab-3 16.58 m; the Paveh's length is open, the Soumar's 7.24 m taken; the launchers, whose sizes
are not published, scaled from canisters that hold their missiles); turned nose or front along -Z (glTF), the missiles
centred on their middle and the launchers set on the ground; joined into one mesh and collapsed to at most 3,000
triangles a missile (6,000 for the Shahab-3), 12,000 a launcher; the textures shrunk to 512 px
(missiles) and 1,024 px (launchers) and stored as JPEG (the Ghadr-1 and the Shahab-3 have plain colours, no textures).
Matched by us to photographs on Wikimedia Commons (not shipped): "Iron Dome Battery Deployed Near Ashkelon.jpg"
(CC BY 2.0), "Sacred Defence Week parade, 2023, in Tehran (107).jpg" (the Paveh), "Sacred Defence Week parade, 2009, in
Tehran (010).jpg" (the Shahab-3) and "Ghaqr F Missile at the Anniversary of Islamic Revolution 2018 01.jpg" (the
Ghadr-1), these three CC BY 4.0. The Iron Dome launcher's box raised from about 26° to 68° on its frame with the cradle
under it, its erector struts replaced by two rams of ours, its arrow-headed mast by a thin one of ours, its blotched
brown texture evened to the IDF's sand; the Arrow launcher given a third row of canisters (six missiles, the source
four), the count after CSIS Missile Threat; the Paveh's
single fin under the tail and the stubs beside it replaced by four tan tail fins in an X, a dorsal fin added, and the
mirrored lettering on its right side turned to read correctly; the Shahab-3's fins rebuilt as flat plates on their
outline (the source's rounded fins tore open when collapsed), its back faces and bolts left out; the Shahab-3 and the
Ghadr-1 painted the yellow and the khaki of those photographs (the sources gold and grey). The three
Chenzoss models arrive at about 120,000 triangles each with one 2,048 px texture set; their origin is not stated on
their pages.

## Texture credits

Setup downloads these materials, as ambientCG publishes them, from our server or else from ambientCG, into
`assets/thirdparty/ambientcg/<id>/`. The repo holds them only baked into the campaign target models
(`tools/enemy_models/targets.py`: their colour and normal maps shrunk to 512 px and drawn into the models' textures).
They are CC0 1.0 (public domain): "All ambientCG assets are provided under the Creative Commons CC0 1.0 Universal
License"[^acg-licence]. CC0 asks for no credit; we give it anyway. One line names ambientCG in the setup wizard's
Attributions and in the roll (`shared/credits.json` `roll`, "Ground Textures and Model Detail"). Modern IAF's setup
downloads the same materials (its optional step "sim-textures", 2026-11-09) and names ambientCG in its Attributions and
its credits (`shared/credits.json` `sim`). The list lives in one place: `crates/iaf-tools/src/thirdparty.rs`
(`GROUND_TEXTURES`, `MODEL_DETAIL`, `SCENERY_WALLS` and `TREE_TEXTURES`, with each zip's pinned SHA-256). Setup composes
the scenery trees' foliage from the leaf sets' colour and opacity maps (`crates/iaf-tools/src/foliage.rs`).

| Material | Used for (docs/rendering.md) | Source |
|---|---|---|
| Asphalt027C | Ground textures (§1.4): runways and taxiways | https://ambientcg.com/a/Asphalt027C |
| Concrete040 | Ground textures: aprons | https://ambientcg.com/a/Concrete040 |
| Ground054 | Ground textures: sand | https://ambientcg.com/a/Ground054 |
| Ground062L | Ground textures: gravel desert | https://ambientcg.com/a/Ground062L |
| Ground037 | Ground textures: grass and fields | https://ambientcg.com/a/Ground037 |
| Ground109 | Ground textures: dry soil and scrub | https://ambientcg.com/a/Ground109 |
| Rock045 | Ground textures: steep slopes | https://ambientcg.com/a/Rock045 |
| PaintedMetal002 | Model detail (§9): stores and jets | https://ambientcg.com/a/PaintedMetal002 |
| Metal016 | Model detail: vehicles, ships, hangar shells, metal structures; the campaign target models (modern-iaf/docs/campaign-plan.md §16.10) | https://ambientcg.com/a/Metal016 |
| Concrete029 | Model detail: shelters and buildings | https://ambientcg.com/a/Concrete029 |
| Rubber004 | Model detail: tyres; the campaign target models (modern-iaf/docs/campaign-plan.md §16.10) | https://ambientcg.com/a/Rubber004 |
| Plaster003 | Scenery (docs/scenery.md §3): plaster walls; the campaign target models (modern-iaf/docs/campaign-plan.md §16.10) | https://ambientcg.com/a/Plaster003 |
| Bricks084 | Scenery: stone-clad walls | https://ambientcg.com/a/Bricks084 |
| Concrete034 | Scenery: concrete walls; the campaign target models (modern-iaf/docs/campaign-plan.md §16.10) | https://ambientcg.com/a/Concrete034 |
| CorrugatedSteel005 | Scenery: sheds; the campaign target models (modern-iaf/docs/campaign-plan.md §16.10) | https://ambientcg.com/a/CorrugatedSteel005 |
| LeafSet001 | Scenery trees (docs/scenery.md §3.2): broadleaf crowns | https://ambientcg.com/a/LeafSet001 |
| LeafSet019 | Scenery trees: pine and cypress crowns | https://ambientcg.com/a/LeafSet019 |
| Foliage001 | Scenery trees: palm fronds' leaflets | https://ambientcg.com/a/Foliage001 |
| Bark012 | Scenery trees: trunks | https://ambientcg.com/a/Bark012 |

The F-35I's skin, roundels, numbers, cockpit panel, 3D cockpit and displays are our own, as is the F-16D's dorsal spine, and the
detailed F-15's markings (the roundels; F-15C 802's name, kill marks, numbers, the Baz bird, 133 Squadron's band; drawn
from photos, `crates/iaf-tools/data/f15-livery/`).

## Tower runway numbers

The tower's runway-number clips the install lacks (`shared/extra/tower_numbers/`, docs/radio.md §1) are made by
`tools/tower_numbers.py` with Piper TTS in the voice en_US-john-medium by Bryce Beattie (rhasspy/piper-voices, MIT),
trained on LibriVox recordings (public domain). The clips are under the repository's licence; the folder's
`README.md` names the voice, its revision and the attribution.

## Imagery credits (automatic)

The `imagery` entry expands to "Terrain Imagery", followed by the `attribution` of every converted imagery layer
(`assets/converted/imagery/<id>/manifest.json`, written by `iaf-imagery`).

* Identical attributions are listed once (`shared/terrain/imagery_layers.gd attributions()`).
* The list builds itself. When a new source is converted, its manifest's `attribution` rolls. Example: the Survey of
  Israel 2015 photo, "© Survey of Israel 2015, via data.gov.il".
* When no layer is converted, the section is left out.

This section gives the CC BY (Creative Commons Attribution) credit (docs/imagery.md §6).

## Scenery credits

Setup makes the scenery (docs/scenery.md) from open data it downloads into `assets/source/scenery/` (the repo holds
none). The scenery manifest (`assets/converted/scenery/manifest.json`, written by `iaf-scenery build`) holds the
lines to roll in its `attribution`, and the licences in `licence`:

| Source | Credit line | Licence |
|---|---|---|
| OpenStreetMap (Geofabrik extracts: Israel and Palestine, Lebanon, Syria, Jordan, Egypt, Cyprus) | © OpenStreetMap contributors | ODbL 1.0[^osm] |
| Microsoft Global ML Building Footprints (Israel, the West Bank, Gaza, Lebanon, Syria, Jordan, Egypt, Cyprus) | Microsoft Global ML Building Footprints | CDLA Permissive 2.0[^ms] |
| GHS-BUILT-H R2023A | European Commission, Joint Research Centre (JRC) | free re-use with the source acknowledged[^ghsl] |
| Global Canopy Height 2020 (10 m) | Lang, Jetz, Schindler, Wegner; ETH Zürich EcoVision Lab | CC BY 4.0[^chm] |

The road layer (docs/scenery.md §6) and the rest of the theatre's scenery (§1.7) have their own manifests
(`assets/converted/roads/manifest.json`, `assets/converted/scenery/theatre.json`); the credits roll shows their
`attribution` too: OpenStreetMap with the extracts used. ODbL and CC BY ask for the credit. The files and their
checksums are `SCENERY`, `SCENERY_THEATRE` and `ROADS` in `crates/iaf-tools/src/thirdparty.rs`.

## The pilot guides' fonts

The pilot guide PDFs (`crates/iaf-tools/src/guide_pdf.rs`, [guides/README.md](guides/README.md#pictures-and-pdfs)) are set
in fonts built into the program, in `crates/iaf-tools/fonts/` with their licences:

- Heebo, "Copyright 2014 The Heebo Project Authors", under the SIL Open Font License 1.1 (`LICENSE-Heebo.txt`),
  Modern IAF's own font (§ Modern IAF's font) as static fonts at weights 400 and 700 (`Heebo-Regular.ttf`,
  `Heebo-Bold.ttf`, made by `tools/guide_fonts.py`): all the text, Hebrew included; italic is the same font slanted.
- Noto Sans Mono 2.014, "Copyright 2022 The Noto Project Authors", cut to Latin, punctuation, arrows, maths and
  geometric shapes by `tools/guide_fonts.py`, under the SIL Open Font License 1.1 (`LICENSE-Noto.txt`), from Arch
  Linux's `noto-fonts` package[^noto]: the code text.
- The arrows, maths operators, geometric shapes and Cyrillic of DejaVu Sans 2.37 (U+0400–052F, U+2190–22FF,
  U+25A0–25FF, cut out by `tools/guide_fonts.py`; the font keeps its name), "Copyright (c) 2003 by Bitstream, Inc.
  All Rights Reserved. Copyright (c) 2006 by Tavmjong Bah. All Rights Reserved. DejaVu changes are in public domain",
  under the Bitstream Vera Fonts licence and the Arev Fonts licence (`LICENSE-DejaVu.txt`), from Arch Linux's
  `ttf-dejavu` package[^dejavu]: the characters Heebo lacks.

Both games' release bundles carry the three licence files in `licenses/` (`tools/release/bundle.sh`); the original game's
wizard Attributions and credits roll name them (`shared/credits.json`).

The PDFs are written with these Rust libraries, built into the program: krilla[^krilla] (the PDF, its embedded font
subsets; with pdf-writer, subsetter and skrifa, MIT or Apache-2.0), rustybuzz[^rustybuzz] (text shaping, MIT),
unicode-bidi (Hebrew's right-to-left order, MIT or Apache-2.0) and unicode-linebreak (line-break opportunities,
Apache-2.0).

## Modern IAF data

The sim's data compiler (`iaf-sim`, modern-iaf/docs/data-formats.md) uses open data kept in the repo: OpenStreetMap
runway and apron ways (© OpenStreetMap contributors, ODbL 1.0[^osm]) in `crates/iaf-flight/data/real_runways.csv` and
the mission files, the five airbases' layouts in `modern-iaf/data/airbases/` (runways, taxiways, aprons, hangars and
shelters; modern-iaf/docs/airbases.md), and OurAirports' runway widths, lengths and field elevations (public domain).
The attribution the sim shows for them: "Airbase and runway data © OpenStreetMap contributors, available under the
Open Database Licence (ODbL) 1.0: openstreetmap.org/copyright". The sim's own setup wizard
(item A3) lists them on its Attributions page. Every other figure of the data files is a cited fact with its source in
the file.

The sim's cockpit display data (`modern-iaf/data/planes/_shared/cockpit/`, modern-iaf/docs/cockpit.md "Display data"):
the TSD map and the radar's ground-map picture are made from OpenStreetMap (© OpenStreetMap contributors, ODbL
1.0[^osm]): OSM's simplified land polygons from osmdata.openstreetmap.de, the boundary relations of Israel, the West
Bank's Areas A, B and C and Hebron's H1 (the areas mapped in OSM from geomolg.ps) and the Gaza Strip, and the large
lakes, via `tools/modern-iaf/cockpit_displays.py`. The RWR glyph sheet and the ADI ball are our own drawing (their SVG
sources in `tools/modern-iaf/cockpit/`). The line the sim's wizard and credits roll need: "TSD map © OpenStreetMap
contributors, available under the Open Database Licence (ODbL) 1.0: openstreetmap.org/copyright". The original game
takes the same map with Briefing map on Modern (setup's `extras` step, docs/front-end.md §8 "Modern map"): its setup
wizard's Attributions list "Modern TSD map (Extras: Briefing map Modern): © OpenStreetMap contributors (ODbL 1.0)",
and its credits roll (`shared/credits.json` `roll`) "Modern TSD Map: Map data © OpenStreetMap contributors
(openstreetmap.org/copyright), ODbL 1.0".

The sim's sound clips (`modern-iaf/data/sounds/`, made by `tools/modern-iaf/sounds.py`) are CC0 recordings from
freesound.org[^freesound] and tones we computed. CC0 asks for no credit; we name every author anyway: ikbenraar,
pillwave, 77Pacer, nuckan, qubodup, Seidhepriest, Jetrod, craigsmith (the USC Gold / Red / Sunset Editorial libraries;
also the canopy and the touchdown's tyre skid), LilMati, Rudmer_Rotteveel (also the afterburner and its light-off, from
an RNLAF F-16 take-off), pushkin, xkeril, elliott.klein, DeqstersLab, SoundDesignForYou and tranzfusion. The JFS
whine is a tone we computed; the F-15s' JFS, idle and afterburner are cut from daveincamas's "F15StartupPart1.WAV"[^jfs15],
"PracticeScramble.WAV"[^f15idle] and "AnotherPairOfF-15s-SecondWithAfterburner.WAV"[^f15ab] (CC BY 4.0: credited on
Modern IAF's Credits page and in the credits roll). Each clip's source page, licence and processing: `modern-iaf/data/sounds/SOURCES.md`.
The sim's voices are Kokoro text to speech[^kokoro] (Kokoro-82M v1.0 by hexgrad, Apache-2.0; its voice packs ship in
the same repository under the same licence) in the American voices af_heart, af_aoede, af_bella, af_kore,
af_sarah, af_nova, am_michael, am_puck, am_fenrir, am_eric, am_liam and am_onyx. Its training data is public-domain, permissively
licensed and synthetic speech, plus two CC BY sets it names: Koniwa `tnc` (CC BY 3.0) and SIWIS (CC BY 4.0). Their texts and voices: `modern-iaf/data/sounds/voices.json`; made by
`iaf-sim voices` (modern-iaf/docs/sound.md §5). The Hebrew voices of the radio and the instructor are machine-generated speech by BlueTTS BlueV3[^bluetts] (code and weights MIT, © 2025 Blue; the RenikudPlus Hebrew reader
Apache-2.0; the voices david, ariel, jonathan, yael, lily, shira and tamar CC BY 4.0, from speakers of LibriTTS-R by
Y. Koizumi et al.; the vocoder BigScience OpenRAIL-M, fine-tuned from Supertone's Supertonic-3), made once by
`iaf-sim voices --he` and kept in `modern-iaf/data/sounds/he/` (modern-iaf/docs/sound.md §3.1). The lines the sim's setup wizard and its credits roll show: the `sim` records of `shared/credits.json`.
The sim's music (`modern-iaf/data/music/`, modern-iaf/docs/sound.md §1.12), the main theme and the sting, is our own
work under CC BY-SA 4.0[^ccbysa] (`modern-iaf/data/music/LICENCE.txt`), made by `tools/modern-iaf/music/theme.py` from our
own MIDI. It is played by the FluidR3_GM SoundFont by Frank Wen (Copyright (c) 2000-2002, 2008 Frank Wen, MIT)[^fluidr3]:
the game ships only the rendered audio, not the SoundFont. The sim's setup wizard and Credits page list both
(`shared/credits.json` `sim`: "Modern IAF music", "FluidR3_GM"); the original game's Attributions and credits roll
list them as "Music (Modern IAF)".
The sim's terrain (`iaf-sim terrain`, modern-iaf/docs/terrain.md) is converted from the Copernicus DEM GLO-30
(Copernicus WorldDEM-30 licence[^cop-dem]), the ESA WorldCover 2021 Sentinel-2 composite (credited as "ESA WorldCover Sentinel-2", CC BY 4.0) and the Survey of
Israel 2015 photo (data.gov.il). The DEM's licence asks for two lines verbatim, which the sim's setup wizard (item A3)
and credits roll show with the imagery's: "produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus
Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved" and "The
organisations in charge of the Copernicus programme by law or by delegation do not incur any liability for any use of
the Copernicus WorldDEM-30". They are also in the theatre's `meta.json` (`attribution`, `notice`) and modern-iaf/docs/terrain.md §5.
The sim's scenery, roads and inland water (`iaf-sim scenery`, `iaf-sim airbases`; modern-iaf/docs/scenery.md) come from
the same downloads as the original game's scenery above (OpenStreetMap, Microsoft's footprints, GHS-BUILT-H, ETH's
canopy), with the same credit lines in their manifests' `attribution`. The Epic Fury map's buildings (`iaf-sim terrain-iran`,
modern-iaf/docs/scenery.md §10) come from Geofabrik's Iran and Iraq extracts of OpenStreetMap (ODbL 1.0[^osm]) and
Microsoft's footprints over Iran and Iraq (CDLA Permissive 2.0[^ms]): the sim's Attributions and Credits page name
both (`shared/credits.json` `sim`), and the map's `scenery/manifest.json` holds both lines in `attribution`.

Where GLO-30 has no tiles, the Epic Fury map's heights come from the Copernicus DEM GLO-90 (Copernicus WorldDEM-90
licence, the same terms): "produced using Copernicus WorldDEM™-90 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH
2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved" and "The organisations in charge of
the Copernicus programme by law or by delegation do not incur any liability for any use of the Copernicus WorldDEM™-90".
The project shares the converted ground, scenery and Epic Fury map as downloads (modern-iaf/docs/ground-package.md): each
carries its sources' credits and licence texts (`crates/iaf-tools/data/ground/LICENCE_*.txt`,
`CDLA-Permissive-2.0.txt`). The buildings in them, merged from OpenStreetMap's and Microsoft's, are offered under the ODbL
1.0.

The 1998 game's setup downloads more of our copies ([imagery-package.md](imagery-package.md)): the Survey's photo and the Sentinel-2 composite
cut into tiles (`LICENCE_survey.txt`, `LICENCE_sentinel2.txt`), the scenery's sources cut to what the game reads
(`LICENCE_scenery-sources.txt`), and the scenery's sources as their makers publish them
(OpenStreetMap, Microsoft, JRC, ETH; `LICENCE_sources.txt`). Nothing of the 1998 game is in any of them. The Survey's
own sheets are not shared.

The repo and the game carry one cut of OpenStreetMap: the coastline and the lakes over Modern IAF's theatre
(`crates/iaf-tools/data/ground/osm_israel.zip`, © OpenStreetMap contributors, ODbL 1.0[^osm]; its `LICENCE.txt` and the
extracts it comes from are inside).

The sim's flight data (`crates/iaf-tools/src/sim_fm0.rs`, modern-iaf/docs/flight-model.md) comes from NASA TP-1538[^tp1538], a
work of the U.S. Government (public domain; no credit required, named anyway), and from the public figures with their
sources in docs/real-aircraft.md, docs/f16i.md, docs/f15i.md and docs/f35i.md. The sim's 6-DoF (`crates/iaf-flight/src/sixdof/`) holds TP-1538's
aerodynamic tables, transcribed from the report's scan; the University of Minnesota's typed copy of them (its F-16
simulation package) served as the candidate checked against the scan (modern-iaf/docs/flight-model.md §9.1). The
6-DoF's F-35I gear geometry is from W. H. Mason's F-35A data (Virginia Tech), modern-iaf/docs/flight-model.md §9.9.

## Modern IAF's font

The sim's screens (its setup wizard first) use Heebo, `modern-iaf/data/fonts/Heebo-VariableFont_wght.ttf`, "Copyright
2014 The Heebo Project Authors (https://github.com/OdedEzer/heebo)", under the SIL Open Font License 1.1
(`modern-iaf/data/fonts/OFL.txt`), from Google Fonts[^heebo]. The wizard's Attributions page names it.

The sim's HUD, MFDs and panoramic display (and the F-15I's console legends) use Hershey's Roman Simplex stroke font (the
user's choice, Approvals A9),
`modern-iaf/data/fonts/HersheySimplex.ttf`, which `tools/modern-iaf/hershey_font.py` strokes into outlines from Kamal
Mostafa's `futural.jhf`[^hershey] (`tools/modern-iaf/fonts/`). Its terms ask for two acknowledgements, kept with the data
(`modern-iaf/data/fonts/HERSHEY.txt`) and on the wizard's Attributions page and the credits: "The Hershey Fonts were
originally created by Dr. A. V. Hershey while working at the U. S. National Bureau of Standards" and "The format of
the Font data in this distribution was originally created by James Hurt, Cognition, Inc."

The sim's night sky (modern-iaf/docs/terrain.md §17.1) draws the 5,080 stars to magnitude 6.0 of the
Yale Bright Star Catalogue, 5th revised edition (Hoffleit and Warren, 1991; public domain)[^bsc5], at their real places
for the flight's date, time and place. `tools/stars/bsc5_stars.py` keeps their places, magnitudes and colours in
`shared/terrain/stars_bsc5.json`. The wizard's Attributions page and the Credits page name it.

## Modern IAF's tools

`shared/credits.json` `made_with` names the tools the game and its manuals are made with; the sim's setup
wizard, its Credits page and the game manual's Attributions appendix list them after the sources: Godot Engine (MIT), godot-rust (gdext) (MPL-2.0), Typst
(Apache-2.0), which sets the manuals, and DejaVu Sans Mono (the Bitstream Vera Fonts licence; the DejaVu changes are
public domain), the manuals' fixed-width font, which Typst carries and the PDFs embed. Each record holds its link.
The release bundles' setup tools are credited there too, as "GDAL, PROJ and curl": conda-forge's builds of GDAL (MIT),
PROJ (MIT), curl (curl licence) and their libraries under their own licences (GEOS LGPL-2.1, librttopo and lzo
GPL-2.0, readline GPL-3.0 among them; compatible with the project's GPL-3.0), each package's licence files in the bundle's
tools folder, under licenses ([release.md](release.md) §1); the original game's Attributions has the same line.

## Modern IAF's pictures

The Hangar turns the jets' own models (§ Model credits); its stills for a model that does not load
(`modern-iaf/data/hangar/`) are renders of them, the F-16s' under the FlightGear F-16's GPL 2.0 or later, the F-35I's
under andertan's CC BY 4.0, credited where their models are. Attributions is one click from the Hangar's foot.

The public site's pictures (`site/full`, `site/src/content.py`) are renders from the game. Their models' credits,
the FlightGear F-15's among them (the Ra'am), are in this file (§ Model credits) and on the sim's Attributions screen,
which the site's footer points to.

The briefing's Arming page draws each jet's front view and its stores' side views, traced and rendered from our own
models (`modern-iaf/data/drawings/`, `modern-iaf/data/stores/`, `SOURCES.md` in each): the F-16s' from the FlightGear
F-16 (GPL 2.0 or later), the F-35I's from andertan's model (CC BY 4.0), the stores from the FlightGear stores (GPL
2.0 or later), each credited where its model is (§ Model credits, `shared/credits.json`) and in the page's footer.

The briefing's start-up switch pictures (`modern-iaf/data/switches/`, `SOURCES.md` there) are cut from the jets' 3D
cockpits: the F-16s' from the FlightGear F-16's cockpit (GPL 2.0 or later, § Model credits), the F-35I's from our own, the F-15s' from our own
in the FlightGear F-15's shell (GPL 2.0 or later, § Model credits).

## Modern IAF's logo

The logo (`modern-iaf/branding/`, drawn by `tools/modern-iaf/logo.py`; the user's pick of 19 November 2026) is our own
drawing: four F-35s over the two names, with a faint roundel behind them. The jets' outline is traced from the F-35I
model, so the logo carries that model's credit: "Lockheed Martin F35 Lightning II" by andertan, CC BY 4.0 (§ Model
credits). The F-35I record of `shared/credits.json` `sim` holds the line "The Modern IAF logo's aircraft outline is
traced from this model", and its use reads "the F-35I model and the logo's aircraft outline": the setup wizard's
Attributions, the front end's Attributions page and the game manual's Attributions appendix show both. The letters
are Heebo (§ Modern IAF's font) set as paths; the roundel is a ring and a six-pointed star drawn from simple geometry.

## Testing

* `tests/godot/test_credits.gd` checks:
  - the RTF (Rich Text Format) reader;
  - QUIT → msg 7 → Yes → the roll → exit;
  - that our lines and the imagery credits come before the original's;
  - that a key or click ends the roll;
  - the music fade and the end;
  - the Hebrew lines.

  Add a check there when you add a line that must always be present.
* To look at the roll, take a real-render screenshot. `CREDITS_Y` sets our first line's distance from the top in px
  (default 40):
  ```sh
  tools/godot_window.sh IAF_DEFAULT_SETTINGS=1 CREDITS_SHOT=/tmp/credits.png -- \
      --log-file /tmp/credits.log --path iaf-reborn -s ../tests/godot/_credits_shot.gd
  ```
  `CREDITS_LANG=he` takes the Hebrew roll.
* In the game: run `./iafjets`, then QUIT and Yes.

[^acg-licence]: ambientCG licence, https://docs.ambientcg.com/license/ (read 2026-10-22).
[^osm]: OpenStreetMap, "Copyright and License": https://www.openstreetmap.org/copyright
[^bluetts]: BlueTTS, the code and the licences of each file: https://github.com/maxmelichov/BlueTTS
[^kokoro]: Kokoro-82M, model card (licence, training data, the CC BY sets) and VOICES.md: https://huggingface.co/hexgrad/Kokoro-82M
[^jfs15]: daveincamas, "F15StartupPart1.WAV", freesound.org, CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/): https://freesound.org/people/daveincamas/sounds/221664/
[^f15idle]: daveincamas, "PracticeScramble.WAV", freesound.org, CC BY 4.0: https://freesound.org/people/daveincamas/sounds/221667/
[^f15ab]: daveincamas, "AnotherPairOfF-15s-SecondWithAfterburner.WAV", freesound.org, CC BY 4.0: https://freesound.org/people/daveincamas/sounds/221666/
[^freesound]: Freesound, the sounds' pages (CC0 1.0, https://creativecommons.org/publicdomain/zero/1.0/): https://freesound.org
[^ms]: Microsoft, Global ML Building Footprints, "License": https://github.com/microsoft/GlobalMLBuildingFootprints
[^ghsl]: European Commission, GHSL Data Package 2023, "Terms of Use" (in each GHS-BUILT-H tile's zip).
[^chm]: Lang et al. (2023), "A high-resolution canopy height model of the Earth", Nature Ecology & Evolution; data
    and licence: https://langnico.github.io/globalcanopyheight/
[^tp1538]: L. T. Nguyen et al., NASA TP-1538 (1979), "Simulator Study of Stall/Post-Stall Characteristics of a Fighter
    Airplane With Relaxed Longitudinal Static Stability": https://ntrs.nasa.gov/citations/19800005879
[^hershey]: hershey-fonts, Kamal Mostafa (`hershey-fonts/futural.jhf` and the Hershey Fonts licence in `COPYING`): https://github.com/kamalmostafa/hershey-fonts
[^heebo]: Google Fonts, Heebo (`ofl/heebo/Heebo[wght].ttf` and `OFL.txt`): https://github.com/google/fonts/tree/main/ofl/heebo
[^cop-dem]: "Licence for the use of the Copernicus WorldDEM-30", Article 6: https://documentation.dataspace.copernicus.eu/APIs/SentinelHub/Data/DEM/resources/license/License-COPDEM-30.pdf
[^bsc5]: The Bright Star Catalogue, 5th revised edition, ASCII file `ybsc5.gz` (the CDS catalogue V/50 layout), Harvard-Smithsonian Center for Astrophysics: http://tdc-www.harvard.edu/catalogs/bsc5.html
[^dejavu]: DejaVu Fonts, "License": https://dejavu-fonts.github.io/License.html
[^krilla]: krilla, a PDF library: https://github.com/LaurenzV/krilla
[^rustybuzz]: rustybuzz, a HarfBuzz port to Rust: https://github.com/harfbuzz/rustybuzz
[^noto]: Noto Sans Mono, the Noto Project: https://github.com/notofonts/latin-greek-cyrillic
[^ccbysa]: Creative Commons, "Attribution-ShareAlike 4.0 International": https://creativecommons.org/licenses/by-sa/4.0/
[^fluidr3]: fluid-soundfont, the FluidR3_GM SoundFont's package and its MIT licence: https://tracker.debian.org/pkg/fluid-soundfont
