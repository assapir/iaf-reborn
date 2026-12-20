#import "src.typ": *

#not-public

The LANTIRN system has two pods. The navigation pod carries a terrain-following radar and a wide-field infrared sensor for night low flying. The targeting pod carries an infrared sensor and a laser for finding, tracking and marking targets#to[section I, "LANTIRN Navigation Pod (NAV Pod)" and "LANTIRN Targeting Pod (TGT Pod)", the system's own headings; the description is in TO 1F-15E-34-1-1]. The F-15E carries them on the intake stations.

Israel bought the LANTIRN navigation pod and the Sharpshooter targeting pod for its F-15Is, in 1996 (30 LANTIRN sets at first)#footnote[Aviation Week and Space Technology, 11 October 1996, "Israel is buying both the LANTIRN navigation pod and the Sharpshooter targeting pod for its F-15Is" (read 2 November 2026; not read again for this chapter).]#baugher. The pod on photos of jet 215 (April 2024) hangs on the left intake station#footnote[Photos of F-15I 215, April 2024.].

=== The crew's controls

The sensor control panel on the front left console carries the navigation pod's power: the TF RADAR switch and the NAV FLIR switch (#row("TF_RADAR"), #row("NAV_FLIR")). The targeting pod's power, the TGT FLIR switch, is on the rear cockpit's sensor panel: the weapon systems officer sets it to STBY before taxiing#to[section II, the rear cockpit's before taxiing checklist, step 6 (page 212 of the public scan)]. The throttle's TDC controls the targeting FLIR's line of sight; its laser fire button fires and stops the laser; the auto acquisition switch gives the narrow or wide field of view, the return to cue, and track or untrack; the COOLIE switch up selects the next point of the sequence (@hotas). The TDC slews the navigation FLIR's electrical boresight; with the castle switch it snaps the look down, up, left or right#to[section I, "Control stick", figure 1-13 sheets 2 and 3; "Throttle quadrant", figure 1-14 sheet 3, pages 1-45, 1-46 and 1-50]. The formats on the displays are TGT IR for the targeting FLIR and TF for terrain following (@displays).

The terrain-following radar flies the jet automatically at a set height above the ground; the pilot's stick override is the paddle switch held. A bell tone says that automatic terrain following has gone to manual, and the voice calls "TF FAILED" and "Obstacle ahead"#to[section I, "Audio warning system" and "Control stick", figure 1-13 sheet 4, page 1-47].

#in-sim[
  - The SENSOR panel's switches are drawn: NAV FLIR is the navigation pod's power only (#row("NAV_FLIR")), TF RADAR moves only. The rear cockpit is #term("not modelled"): the targeting pod comes on with the generators, as the weapon systems officer would set its switch. The sim gives the Ra'am a built-in targeting pod (`flir`), as the F-35I's: the real pod's station is not a game station and no pod is drawn.
  - With a laser bomb selected, the sim's FLIR page can come up, and with the laser on (#key("Laser designator")) the GBU-28 flies to the camera's point (@ag-weapons). Its keys are #key("FLIR page"), #key("Laser designator") and #key("Laser arm").
  - #term("Not modelled"): the navigation pod's picture and terrain following, the TGT IR format on the displays, and the pods' crew controls. #nig
]
