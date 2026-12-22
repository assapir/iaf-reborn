#import "src.typ": *

#not-public

This section gives the cockpit procedure for each air-to-ground weapon. The delivery modes of the F-15E are the A/G #term("HUD") modes AUTO, CDIP and DIRECT, which the stick's auto acquisition switch steps (aft, in the A/G HUD)#to[section I, "Control stick", figure 1-13 sheet 3, page 1-46]. Their symbols and the weapon formats are in TO 1F-15E-34-1-1, which is not public.

=== What the jet carries

The IAF's F-15I carries the GBU-31 (the JDAM, with the BLU-109 warhead in its GBU-31(V)3 version), the GBU-28 laser bomb, the GBU-39 small diameter bomb, SPICE 1000 and, a fan site says, the Popeye. IAF photos of June 2025 show F-15Is loaded with BLU-109 bombs#footnote[IAF photos, June 2025, and The War Zone, the BLU-109 and SPICE 1000 reports (read 2 November 2026; not read again for this chapter).]#f15einfo.

=== Unguided bombs

+ MASTER ARM to ARM (@stores).
+ Select the bomb: #key("Next air-to-ground weapon"). #then[The HUD shows the delivery reticle, a 50 mil circle with a 2 mil pipper, at the computed impact point (CDIP), and the delivery mode in window 20.]
+ Dive at the target and fly the pipper onto it. In AUTO the reticle sits on the velocity vector.
+ Press the weapon release button on the stick (@hotas). #then[The bomb leaves and the count goes down.] The break X shows when the dive would end under 200 ft of radar altitude with a 4 g pull-out#to[section I, "HUD symbols", figure 1-22, page 1-71].

=== Guided bombs

- *GPS bombs (GBU-31, BLU-109, SPICE 1000).* Select the bomb; the sim's keys #key("GPS bomb PRE / VIS") and #key("GPS bomb next PRE target") choose between them. Fly to the release range the HUD gives and release.
- *Laser bombs (GBU-28).* Select the bomb. The FLIR page comes up. With TGT IR on a display, #key("FLIR page") gives it command; point the camera at the target with the cursor keys and fire the laser with #key("Laser designator"). In level flight the HUD shows AUTO and the time to release (TREL): hold the release key until the bomb leaves by itself. The bomb flies to the laser spot; with the laser off it falls on the CDIP aim. On the real jet, the throttle's laser fire button fires the targeting FLIR's laser (@hotas).
- *Small diameter bombs (GBU-39).* Four to a rack in the sim's record; they are released as a bomb.

=== The gun on the ground

Weapon mode select aft, as in the air; the A-G HUD shows the gun's mode in window 20.

#in-sim[
  - The jet's loads are the sim's records (@stores). The weapon keys above are the sim's; that they act as the real switches is inferred. The CDIP reticle works as the sim's CCIP (inferred).
  - The A/G RDR format draws the ground map in its RBM and HRM modes and the ground moving target (@radar); the ARMT format shows the stations and the selected bomb (@stores).
  - #term("Not modelled"): the WPN 1 and WPN 2 formats (none of the sim's stores for the #jet.short is a video weapon), the radar's beacon update, the programmable armament control set, and the delivery modes DIRECT and AUTO as separate modes. #nig
]
