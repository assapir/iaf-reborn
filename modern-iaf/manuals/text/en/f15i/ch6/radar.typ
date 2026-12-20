#import "src.typ": *

#not-public

The radar is the AN/APG-70I. Raytheon lists the APG-70 on the late F-15C, D and E and on the F-15I and F-15S. It is a redesign of the APG-63 for reliability and maintenance, with gate arrays that added modes#footnote[Raytheon, the APG-70 radar's page, and Wikipedia, "AN/APG-63" (read 2 November 2026; not read again for this chapter).]. The Israeli set has "identical air-to-air capabilities" to the USAF's, and its ground map modes have a lower resolution (about a third)#wp-e. A fan site suspects that some further modes were deleted, and says it has "no direct proof"#f15einfo. Against fighter-sized targets the range is 56 NM (104 km), and 150 NM against large airliner-sized targets#wp-e.

=== The crew's controls

The flight manual's tables show what the crew's switches do on the radar formats (@hotas):

- *Air-to-air.* The stick's auto acquisition switch: forward gives the search's scan choices, the high data rate (SS / BST) and TWS / RAM, aft the vertical scan and the normal TWS, down the mode reject#to[section I, "Control stick", figure 1-13 sheet 3, page 1-46]. The throttle's TDC controls the acquisition symbol and, released, designates the target; held, it also gives the radar search mode (mini raster). The BOAT switch aft undesignates; forward is the missile reject. The COOLIE switch up gives a quick step; down, the missile boresight and the gun sight stiffen, and the look into the turn is enabled; inboard, the EWWS and the NCTR (non-cooperative target recognition) are activated; outboard, the IFF interrogates#to[section I, "Throttle quadrant", figure 1-14 sheets 2 and 3, pages 1-49 and 1-50]. The thumbwheel is the elevation and rate control of the antenna#to[figure 1-14 sheet 4, page 1-51].
- *Air-to-ground.* The air-to-ground radar format is on the monochrome displays only#to[section I, "Menu display", page 1-83]. The high resolution map (HRM), the real beam map (RBM) and the beacon (BCN) set are worked with the TDC's cursor control, the COOLIE's sequence point select, the laser fire button's freeze, and the auto acquisition switch's window size#to[section I, "Control stick", figure 1-13 sheet 3, page 1-46; "Throttle quadrant", figure 1-14 sheet 3, page 1-50]. The precision velocity update (PVU) uses the radar's map to correct the #term("INS") (@navigation).

The modes, their legends and the format's layout are in TO 1F-15E-34-1-1: open.

#in-sim[
  - The Ra'am's radar is the sim's: its range against a fighter is 104 km (56 NM), the APG-70I's figure; the AI's own sensor is scaled to it. Its modes are the sim's F-15 set: long-range search, track while scan, the short air combat mode, the boresight, the single-target track, the ground map and the ground moving target, with the sim's range scales (5 to 160 NM) and keys: #key("Cycle radar mode"), #key("Radar air / ground"), #key("Radar range up") and #key("Radar range down"), #key("Radar to standby"), #key("Radar boresight (hold)"), #key("Next target") and #key("Drop target lock"). The ground map has no resolution, so the Israeli set's coarser map changes nothing.
  - The radar's power is the SENSOR panel's RADAR switch (#row("RADAR"), the radar's power). The terrain-following radar switch (#row("TF_RADAR")) moves only: terrain following is not built for this jet.
  - No radar format is drawn on the MPDs in the 3D cockpit, which are blank (@displays), and the stick's and throttle's switches above have no model. #nig
  - #term("Not modelled"): the APG-70I's own modes (the high data rate, the raid assessment, the NCTR, the HRM, the RBM, the beacon and the precision velocity update), the radar's formats, and the AAI interrogator.
]
