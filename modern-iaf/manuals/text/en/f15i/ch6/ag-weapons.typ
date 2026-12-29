#import "src.typ": *

This section gives the cockpit procedure for each air-to-ground weapon. The delivery modes of the F-15E are the A/G #term("HUD") modes AUTO, CDIP and DIRECT, which the stick's auto acquisition switch steps (aft, in the A/G HUD)#to[section I, "Control stick", figure 1-13 sheet 3, page 1-46]. Their symbols and the weapon formats are in TO 1F-15E-34-1-1, which is not public.

=== What the jet carries

The IAF's F-15I carries the GBU-31 (the JDAM, with the BLU-109 warhead in its GBU-31(V)3 version), the GBU-28 laser bomb, the GBU-39 small diameter bomb, SPICE 1000 and, a fan site says, the Popeye. IAF photos of June 2025 show F-15Is loaded with BLU-109 bombs#footnote[IAF photos, June 2025, and The War Zone, the BLU-109 and SPICE 1000 reports.]#f15einfo.

=== Delivery modes

The GBU-28 takes a delivery mode; the GPS bombs do not (the HUD's window 20 shows GUIDED for them).

#grid-table((18%, 1fr), ([Mode], [The reticle and the release]),
  [CDIP], [The reticle stands on the computed impact point. Fly it onto the target and press the release button.],
  [AUTO], [The reticle stands on the velocity vector, with the target box and a steering line on the target (the pod's point, else the designated point or the steerpoint). Hold the release button: the bomb leaves at the computed point, and window 19 counts down to it (TREL).],
  [DIRECT and MANUAL], [The reticle stands below the gun cross by the depression set on the UFC. Fly it onto the target and press: the bomb leaves at once.],
  [LADD], [The loft: as AUTO, but you run in low and level and pull up on the HUD's cue. The bomb leaves by itself in the climb.],
)

+ MASTER ARM to ARM (@stores).
+ Select the bomb: #key("Next air-to-ground weapon"). #then[The HUD shows the delivery reticle, a 50 mil circle with a 2 mil pipper, and the delivery mode in window 20: CDIP at the start.]
+ Change the mode with #key("A-G release submode: next (CCIP, DTOS, CCRP)"), the stick's auto acquisition switch aft, or on the UFC: #key("ICP LIST; F-15I UFC: MENU") twice, then button 2 (A/G DLVRY) and the mode's button (@ufc). MANUAL and LADD are chosen on the UFC.
+ For DIRECT or MANUAL, type the depression in mils on the A/G DLVRY submenu and press button 2 (HUD RET).
+ For LADD, run in level, on the steering line, with the release button held. Over the last 10 seconds a bar above the velocity vector and a wider one below it close on it. When they meet, pull 4 g to a 45° climb. #then[The bomb leaves in the climb.] Then roll and pull away from the target.
+ Release as the table says. #then[The bomb leaves and the count goes down.] The break X shows when the dive would end under 200 ft of radar altitude with a 4 g pull-out#to[section I, "HUD symbols", figure 1-22, page 1-71].

#display("hud_cdip", [The HUD with a GBU-28 in CDIP: the delivery reticle on the computed impact point, the mode in window 20.], width: 60%)

=== Guided bombs

#block(sticky: true)[*GPS bombs (GBU-31, BLU-109, SPICE 1000).*]

+ Set MASTER ARM to ARM (@stores).
+ Select the bomb with #key("Next air-to-ground weapon"). #then[The HUD shows the bomb's release cues and count.]
+ Choose PRE or VIS with #key("GPS bomb PRE / VIS"), and step pre-planned targets with #key("GPS bomb next PRE target").
+ Fly into the release range the HUD gives and press #key("Release selected weapon"). A press releases one bomb. #then[The bomb leaves and guides to the target coordinates.]

#block(sticky: true)[*Laser bombs (GBU-28).*]

+ Set MASTER ARM to ARM (@stores).
+ Select the bomb with #key("Next air-to-ground weapon"). #then[The FLIR page comes up (@pods).]
+ Press #key("FLIR page") for TGT IR command (on the right display when no display shows it).
+ Point the camera at the target with the cursor keys.
+ Fire the laser with #key("Laser designator"). On the real jet, the throttle's laser fire button fires the targeting FLIR's laser (@hotas).
+ Press #key("Release selected weapon") inside range. In level flight set AUTO with the auto acquisition switch aft and hold the release: the bomb leaves by itself at the solution. #then[The bomb flies to the laser spot; with the laser off it falls on the delivery mode's aim.]

*Small diameter bombs (GBU-39).* Carried four to a rack in the sim's record; follow the GPS bomb steps above to release them.

=== The gun on the ground

Weapon mode select aft, as in the air; the A-G HUD shows the gun's mode in window 20.

#in-sim[
  - The jet's loads are the sim's records (@stores). The weapon keys above are the sim's; that they act as the real switches is inferred. The CDIP reticle works as the sim's CCIP and AUTO as its CCRP; DIRECT and MANUAL behave alike. LADD's cues, its 4 g pull and its 45° climb are the F-16's; the flight manual names the mode only. The order the switch steps the modes in, and that they act on the GBU-28 alone, are inferred.
  - The A/G RDR format draws the ground map in its RBM and HRM modes and the ground moving target (@radar); the ARMT format shows the stations and the selected bomb (@stores).
  - #term("Not modelled"): the WPN 1 and WPN 2 formats (none of the sim's stores for the #jet.short is a video weapon) and the radar's beacon update.
]

=== If a bomb misses or will not release <ag-weapons-faults>

#table(
  columns: (1fr, 1fr, 1.2fr),
  stroke: none,
  inset: (x: 6pt, y: 5pt),
  fill: (_, y) => if y == 0 { navy } else if calc.even(y) { paper },
  table.header(..([What you see], [Why], [What to do]).map(t => text(fill: white, weight: 600, size: 8.5pt, t))),
  [The bomb does not release.], [#row("MASTER_ARM") is at SAFE, or the gear handle is down.], [Set #row("MASTER_ARM") to ARM and raise #row("gear_handle").],
  [A GBU-28 falls unguided.], [The laser is not firing.], [Press #key("Laser designator") and keep the TGT IR spot on the target (@pods).],
  [A GPS bomb does not show in-range cues.], [No PRE target is selected or the jet is outside release range.], [Select a target with #key("GPS bomb next PRE target") and close to the HUD's release range.],
  [The break X flashes on the dive.], [A 4 g pull-out in 2 s would drop below 200 ft radar altitude.], [Pull up at once and re-attack from a higher altitude or shallower dive.],
)
