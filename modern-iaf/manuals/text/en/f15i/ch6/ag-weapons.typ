#import "src.typ": *

#not-public

This section gives the cockpit procedure for each air-to-ground weapon. The delivery modes of the F-15E are the A/G #term("HUD") modes AUTO, CDIP and DIRECT, which the stick's auto acquisition switch steps (aft, in the A/G HUD)#to[section I, "Control stick", figure 1-13 sheet 3, page 1-46]. Their symbols and the weapon formats are in TO 1F-15E-34-1-1, which is not public.

=== What the jet carries

The IAF's F-15I carries the GBU-31 (the JDAM, with the BLU-109 warhead in its GBU-31(V)3 version), the GBU-28 laser bomb, the GBU-39 small diameter bomb, SPICE 1000 and, a fan site says, the Popeye. IAF photos of June 2025 show F-15Is loaded with BLU-109 bombs#footnote[IAF photos, June 2025, and The War Zone, the BLU-109 and SPICE 1000 reports (read 2 November 2026; not read again for this chapter).]#f15einfo.

=== Delivery modes

The GBU-28 takes a delivery mode; the GPS bombs do not (the HUD's window 20 shows GUIDED for them).

#table(columns: (18%, 1fr), table.header[*Mode*][*The reticle and the release*],
  [CDIP], [The reticle stands on the computed impact point. Fly it onto the target and press the release button.],
  [AUTO], [The reticle stands on the velocity vector, with the target box and a steering line on the target (the pod's point, else the designated point or the steerpoint). Hold the release button: the bomb leaves at the computed point, and window 19 counts down to it (TREL).],
  [DIRECT and MANUAL], [The reticle stands below the gun cross by the depression set on the UFC. Fly it onto the target and press: the bomb leaves at once.],
)

+ MASTER ARM to ARM (@stores).
+ Select the bomb: #key("Next air-to-ground weapon"). #then[The HUD shows the delivery reticle, a 50 mil circle with a 2 mil pipper, and the delivery mode in window 20: CDIP at the start.]
+ Change the mode with #key("A-G release submode: next (CCIP, DTOS, CCRP)"), the stick's auto acquisition switch aft, or on the UFC: #key("ICP LIST; F-15I UFC: MENU") twice, then button 2 (A/G DLVRY) and the mode's button (@ufc). MANUAL is chosen on the UFC.
+ For DIRECT or MANUAL, type the depression in mils on the A/G DLVRY submenu and press button 2 (HUD RET).
+ Release as the table says. #then[The bomb leaves and the count goes down.] The break X shows when the dive would end under 200 ft of radar altitude with a 4 g pull-out#to[section I, "HUD symbols", figure 1-22, page 1-71].

=== Guided bombs

- *GPS bombs (GBU-31, BLU-109, SPICE 1000).* Select the bomb; the sim's keys #key("GPS bomb PRE / VIS") and #key("GPS bomb next PRE target") choose between them. Fly to the release range the HUD gives and release. A press releases one bomb.
- *Laser bombs (GBU-28).* Select the bomb. The FLIR page comes up. #key("FLIR page") gives TGT IR command (on the right display when no display shows it); point the camera at the target with the cursor keys and fire the laser with #key("Laser designator"). In level flight set AUTO with the auto acquisition switch aft and hold the release: the bomb leaves by itself at the solution. The bomb flies to the laser spot; with the laser off it falls on the delivery mode's aim. On the real jet, the throttle's laser fire button fires the targeting FLIR's laser (@hotas).
- *Small diameter bombs (GBU-39).* Four to a rack in the sim's record; they are released as a bomb.

=== The gun on the ground

Weapon mode select aft, as in the air; the A-G HUD shows the gun's mode in window 20.

#in-sim[
  - The jet's loads are the sim's records (@stores). The weapon keys above are the sim's; that they act as the real switches is inferred. The CDIP reticle works as the sim's CCIP and AUTO as its CCRP; DIRECT and MANUAL behave alike. The order the switch steps the modes in, and that they act on the GBU-28 alone, are inferred.
  - The A/G RDR format draws the ground map in its RBM and HRM modes and the ground moving target (@radar); the ARMT format shows the stations and the selected bomb (@stores).
  - #term("Not modelled"): the WPN 1 and WPN 2 formats (none of the sim's stores for the #jet.short is a video weapon), the radar's beacon update, the programmable armament control set, and the LADD delivery (the jet carries no retarded bomb). #nig
]
