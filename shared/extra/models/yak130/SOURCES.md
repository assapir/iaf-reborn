# Yak-130: source and licence

`yak130.glb` is a derived work of the FlightGear Yak-130 and is licensed under the **GNU GPL, version 3**, as its
source is (its `License.txt`: the GPL 3.0 text).

## Source

- FlightGear Yak-130, https://github.com/FGMEMBERS/Yak-130, commit `ecc7910dfac87c198313c526959bf71c4c75426d`.
  Authors (its `Yak-130-set.xml`): pjedvaj, StuartC and Tomaskom.
- Files used: `Models/Yak-130.ac`, `Models/Liveries/Default.png` (the default livery, Russian Air Force 04),
  `Models/Liveries/Gear.png` and `License.txt`. Each is pinned by its SHA-256 in `crates/iaf-tools/src/yak130.rs`
  (`SOURCE`).
- The crew and seats: the FlightGear MiG-29 9-12's pilot and K-36DM seat
  (`shared/extra/models/mig29/SOURCES.md`, GPL 3.0).

## Changes

Made by `iaf-convert yak130-detailed <src dir> <mig29 src dir> shared/extra/models/yak130/yak130.glb`
(`crates/iaf-tools/src/yak130.rs`; modern-iaf/docs/campaign-plan.md §16.2):

- at FlightGear's size, placed with the middle of its length on the origin and its main wheels 1.35 m below it;
  the nose leg raised 5 cm, as loaded;
- the moving parts split and named as the 1998 game's, hinged on `Yak-130.xml`'s lines; the gear doors and the
  auxiliary intakes' doors opened by its angles (`LdgDr`) and kept shut (`LdgDrUp`, with the intakes' covers);
- two pilots (`pilot` in front, `pilotB` behind) and K-36DM seats added at its `Cockpit.xml`'s offsets;
- repainted: FlightGear's yellow primer and its Russian markings become Iran's 7-9701 (white, saffron orange, teal,
  a dark radome and fin cap) with our markings (`tools/enemy_models/yak130_markings.png`: IRIAF, 7-9701, the IRIAF
  roundel, the Iranian flag).
