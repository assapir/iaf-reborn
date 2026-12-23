#import "src.typ": *

#not-public

The LANTIRN system has two pods. The navigation pod carries a terrain-following radar and a wide-field infrared sensor for night low flying. The targeting pod carries an infrared sensor and a laser for finding, tracking and marking targets#to[section I, "LANTIRN Navigation Pod (NAV Pod)" and "LANTIRN Targeting Pod (TGT Pod)", the system's own headings; the description is in TO 1F-15E-34-1-1]. The F-15E carries them on the intake stations.

Israel bought the LANTIRN navigation pod and the Sharpshooter targeting pod for its F-15Is, in 1996 (30 LANTIRN sets at first)#footnote[Aviation Week and Space Technology, 11 October 1996, "Israel is buying both the LANTIRN navigation pod and the Sharpshooter targeting pod for its F-15Is" (read 2 November 2026; not read again for this chapter).]#baugher. The pod on photos of jet 215 (April 2024) hangs on the left intake station#footnote[Photos of F-15I 215, April 2024.].

=== The crew's controls

The sensor control panel on the front left console carries the navigation pod's power: the TF RADAR switch and the NAV FLIR switch (#row("TF_RADAR"), #row("NAV_FLIR")). The targeting pod's power, the TGT FLIR switch, is on the rear cockpit's sensor panel: the weapon systems officer sets it to STBY before taxiing#to[section II, the rear cockpit's before taxiing checklist, step 6 (page 212 of the public scan)]. The throttle's TDC controls the targeting FLIR's line of sight; its laser fire button fires and stops the laser; the auto acquisition switch gives the narrow or wide field of view, the return to cue, and track or untrack; the COOLIE switch up selects the next point of the sequence (@hotas). The TDC slews the navigation FLIR's electrical boresight; with the castle switch it snaps the look down, up, left or right#to[section I, "Control stick", figure 1-13 sheets 2 and 3; "Throttle quadrant", figure 1-14 sheet 3, pages 1-45, 1-46 and 1-50]. The formats on the displays are TGT IR for the targeting FLIR and TF for terrain following (@displays).

The terrain-following radar flies the jet automatically at a set height above the ground; the pilot's stick override is the paddle switch held. A bell tone says that automatic terrain following has gone to manual, and the voice calls "TF FAILED" and "Obstacle ahead"#to[section I, "Audio warning system" and "Control stick", figure 1-13 sheet 4, page 1-47].

#in-sim[
  - The navigation pod is built into the jet, on the right intake (no station is drawn). NAV FLIR (#row("NAV_FLIR")) powers it at STBY and ON; at ON, once the infrared has warmed up, its picture shows on the #term("HUD"), its gain set by #row("NAV_FLIR_GAIN"). TF RDR (#row("TF_RADAR")) lets the terrain-following radar radiate and work only at ON. TF COUPLE (#row("TF_COUPLE")) or #key("ADV MODE (automatic TF)") gives automatic terrain following; the paddle (#key("Paddle switch: autopilot interrupted (hold)")) holds a fly-up off, and #key("MANUAL TF FLYUP switch") arms the fly-up in manual terrain following. The TF format shows the state, the terrain ahead with the set clearance and the fly-up; the HUD shows the TF box. TF RDR taken off ON in automatic terrain following gives TF FAIL: wings level and a pull, with TF FAIL flashing on the HUD until TF COUPLE is off or the radar is back at ON.
  - The rear cockpit is #term("not modelled"): the targeting pod comes on with the generators, as the weapon systems officer would set its switch. The sim's Ra'am carries the targeting pod without a game station for it, and no pod is drawn. The TGT IR format shows its picture, the zoom, WIDE or NARO and the laser; its push buttons zoom, change the field of view, fire the laser and return to the steerpoint.
  - With a laser bomb selected and the laser on (#key("Laser designator")) the GBU-28 flies to the pod's point (@ag-weapons). Its keys are #key("FLIR page") and #key("Laser designator").
  - #row("FLYUP_ENABLE") on the left wall, its guard lifted, arms the automatic flyup in terrain following flown by hand (#key("MANUAL TF FLYUP switch") too); at OFF the TF format shows MAN FLYUP OFF.
  - The UFC's NAV FLIR submenu sets the navigation FLIR to operate or stand by and its polarity, white hot or black hot (@ufc). The targeting pod's picture is white hot.
  - #term("Not modelled"): the targeting pod's crew controls of the rear cockpit. #nig
]
