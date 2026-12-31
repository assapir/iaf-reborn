# F-15C Baz (Modern IAF): sources and licences

Modern IAF's Baz is made by setup on the player's machine (`iaf-sim models`, `crates/iaf-tools/src/raam.rs`;
modern-iaf/docs/research/f15baz.md §6) from the same FlightGear F-15 as the F-15I, GPL-2.0-only, never kept in the
repo or the game's distribution (its authors and terms: `shared/extra/planes/f15i/CREDITS.md`).

Ours in this repository: the paint's rules (`crates/iaf-tools/src/baz_paint.rs`), the points the game reads
(`crates/iaf-tools/data/baz/aircraft.json`), the digits (`digits_*.png`, `tools/f16/digits.py`), 802's name and the kill
marks (`name_802.png`, `kills.png`: `crates/iaf-tools/data/f15-livery/`), the other jets' names (`names.png`,
`tools/f15baz/names.py`: our drawing with the letters of the font Gveret Levin, SIL Open Font License 1.1,
https://github.com/google/fonts/tree/main/ofl/gveretlevin), the
radome (`radome.png`) and the tail numbers (`f15c.tail.json`). The rest is traced by `tools/f15baz/trace.py` (flat colours, no photo pixel) and is an adaptation of:

| part | photo | author | licence |
|---|---|---|---|
| the bird of prey (`crates/iaf-tools/data/baz/bird.png`), 133 Squadron's badge and band (`badge_133.png`, `band_133.png`) | "PikiWiki Israel 77274 f15 quotbazquot.jpg", https://commons.wikimedia.org/wiki/File:PikiWiki_Israel_77274_f15_quotbazquot.jpg | דוידי ורדי (Davidi Vardi) | CC BY 2.5, https://creativecommons.org/licenses/by/2.5/ |
| 106 Squadron's badge and stripes (`badge_106.png`, `stripes_106.png`) | "McDonnell Douglas F-15C-28-MC Eagle (Baz) '818' (48644369646).jpg", https://commons.wikimedia.org/wiki/File:McDonnell_Douglas_F-15C-28-MC_Eagle_(Baz)_‘818’_(48644369646).jpg | Alan Wilson | CC BY-SA 2.0, https://creativecommons.org/licenses/by-sa/2.0/ |

The greys' course and the small details (`crates/iaf-tools/data/baz/sheet_*.png`) are our own drawing
(`tools/f15baz/baz_sheets.py`; lettered in the font Heebo, SIL Open Font License 1.1, https://github.com/OdedEzer/heebo), after photographs on Wikimedia Commons, not
shipped:

| what | photo | author | licence |
|---|---|---|---|
| left side, intake | "IAF-F-15C-Baz--Independence-Day-2017-Tel-Nof-IZE-082", "-084", "-086" (802) | MathKnight and Zachi Evenor | CC BY 4.0, https://creativecommons.org/licenses/by/4.0/ |
| left side, fin; from above | "PikiWiki Israel 77274 f15 quotbazquot" (802); "PikiWiki Israel 77380 baz" (673) | דוידי ורדי (Davidi Vardi) | CC BY 2.5, https://creativecommons.org/licenses/by/2.5/ |
| right side | "RamatDavid 020517 Eagle 01" (560) | Oren Rozen | CC BY-SA 4.0, https://creativecommons.org/licenses/by-sa/4.0/ |
| right side, conformal tanks | "McDonnell Douglas F-15C Eagle (Baz)" '810' (48643730588, 48644086041), '818' (48644369646), '583' (48644374547) | Alan Wilson | CC BY-SA 2.0, https://creativecommons.org/licenses/by-sa/2.0/ |

The adaptations of the CC BY-SA photo are shared under CC BY-SA 4.0 (CC BY-SA 2.0 allows a later version), which is
one-way compatible with the GNU GPL 3.0 the repository uses.
