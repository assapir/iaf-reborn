# F-15I Ra'am (Modern IAF): sources and licences

Modern IAF's Ra'am is made by setup on the player's machine (`iaf-sim models`, `crates/iaf-tools/src/raam.rs`;
docs/f15i.md §7.1) from the FlightGear F-15C/D by Zaretto (https://github.com/Zaretto/fg-aircraft, `aircraft/F-15`,
commit 062cb58; 3D model by Enrique Laso, rig by Richard Harrison, cockpit textures by GeneB), GPL-2.0-only. It is
downloaded and converted there and never kept in the repo or the game's distribution. The game's pictures of it (the
Arming art, the front drawing, the Hangar's still) are made by setup beside the model. Other pictures rendered from it,
such as the public site's, may be committed and published; the credit above is in docs/credits.md and on the sim's Attributions screen.

Ours in this repository: the paint's rules (`crates/iaf-tools/src/raam_paint.rs`), the gear, the pods' pylons, and the points
the game reads (`tools/f15i/raam.py`, written to `crates/iaf-tools/data/raam/`), the tail numbers (`f15i.tail.json`)
and the Arming data (`arm/arm.json`). The paint's label maps (`crates/iaf-tools/data/raam/pattern_top.png` and
`fin_art.png`, `tools/f15i/trace.py`: labels only, no photo pixel) are adaptations of:

| part | photo | author | licence |
|---|---|---|---|
| 69 Squadron's fin art (the eagle's head, the tip band, the badge) | "Hatzerim 240613 Raam", https://commons.wikimedia.org/wiki/File:Hatzerim_240613_Raam.jpg | Oren Rozen | CC BY-SA 3.0, https://creativecommons.org/licenses/by-sa/3.0/ |
| the camouflage pattern on the upper surfaces | "F-15I.jpg", https://commons.wikimedia.org/wiki/File:F-15I.jpg | Heziss (Hezi Shmueli) | CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ |
| the camouflage's course on the sides and the fins' inner faces, and the small details' places and wording (`sheet_*.png`, `tools/f15i/raam_sheets.py`: drawn anew, no photo pixel) | "IAF-F-15I-Raam--Independence-Day-2017-Tel-Nof-IZE-162" and "-180" (201), https://commons.wikimedia.org/wiki/File:IAF-F-15I-Raam--Independence-Day-2017-Tel-Nof-IZE-162.jpg, https://commons.wikimedia.org/wiki/File:IAF-F-15I-Raam--Independence-Day-2017-Tel-Nof-IZE-180.jpg | MathKnight and Zachi Evenor | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ |
| the same: the nose's and the conformal tank's print | "F-15I(2)", "F-15I(4)" and "F-15I(8)" (217), https://commons.wikimedia.org/wiki/File:F-15I(2).jpg, https://commons.wikimedia.org/wiki/File:F-15I(4).jpg, https://commons.wikimedia.org/wiki/File:F-15I(8).jpg | י. א. פליישר | CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ |
| the same: the upper side | "F-15I Ra'am refule" (250), https://commons.wikimedia.org/wiki/File:F-15I_Ra%27am_refule.jpg | Tech. Sgt. Kevin Gruenwald, US Air Force | public domain |

The pods are the F-16s' (`shared/extra/models/stores/litening.glb` and `lantirn.glb`, FlightGear's shapes, GPL-2.0-or-later,
in our paint; `shared/extra/models/stores/SOURCES.md`). Their pylons and places are set by eye on photographs on Wikimedia
Commons, not shipped:
"F-15I(4)" by י. א. פליישר (CC BY-SA 4.0), "F-15I vs Iranian strikes on Israel 02" by the IDF Spokesperson's Unit (CC BY-SA 3.0) and "Two F-15I Ra'am" by TSgt Kevin J. Gruenwald, US Air Force (public domain).

These adaptations are shared under CC BY-SA 4.0 (CC BY-SA 3.0 allows a later version), which is one-way compatible
with the GNU GPL 3.0 the repository uses.
