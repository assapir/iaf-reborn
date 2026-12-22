#import "src.typ": *

#to-line

The #term("HUD") is a holographic combiner showing a 21° by 28° field, with raster and stroke symbols, and it also carries FLIR video. It shows its data in numbered windows: digital readouts#to[section I, "Head-up display (HUD)", page 1-68, figures 1-22 and 1-23]. Its control panel is under the HUD (@cockpit).

=== The windows

#table(columns: (22%, 1fr), table.header[*Place*][*What it shows*],
  [Left], [Window 1: the airspeed in a box, its source letter to the left (C calibrated). Window 2: the angle of attack under it; window 2A under that, the true (T) or ground (G) speed while the UFC selects it, and under that the command ground speed (CG) while the UFC's DATA 2 selects it. Window 5: the gun rounds, and the missile count and type in priority. Window 6: the Mach number with the gear up. Window 7: the present g on the left and the allowed g on the right#to[section I, "HUD symbols", figure 1-22, page 1-70].],
  [Right], [Window 13: the altitude in a box, with B barometric or R radar when selected on the UFC. Window 14: the vertical velocity; 14A: the radar altitude. Window 17: the steering mode and destination (NAV, TCN, ILSN, GT). Window 18: the range and its source (R radar, G air-to-ground, N navigation, T TACAN). Window 19: the times (a missile's time to go, time to impact, time to release, the navigation time to go). Window 20: the course set, the target's aspect or the air-to-ground delivery mode (CDIP, AUTO, GUN, GUIDED), and the height-above-target sensor#to[section I, "HUD symbols", figure 1-22, page 1-70; "HUD format", figure 1-23, pages 1-73 to 1-79].],
  [Top], [The heading scale, 30° shown, with the command heading marker.],
  [Centre], [The pitch ladder on the velocity vector: 5° rungs to 85° either way, bent toward the horizon, dive rungs dashed; the longer horizon line; the zenith circle and the nadir circle with a cross#to[section I, "HUD symbols", figure 1-22, page 1-70].],
  [Right edge], [The radar altimeter thermometer, in the navigation and air-to-ground modes.],
  [Bottom], [The bank scale, in the navigation mode, with ticks at 0°, 10°, 20°, 30°, 45° and 60°.],
)

=== By master mode

- *Navigation and instrument.* The velocity vector (caged, a ghost vector), the aircraft waterline symbol, the steering cues of the TACAN, the ILS and the navigation steerpoint. With the master arm on, the gun cross stands 2° above the waterline#to[section I, "HUD format", figure 1-23 sheets 1 and 2].
- *Air-to-air.* The range scale at the right of the centre with its minimum and maximum range ticks, the closure at the range caret, and the steering circle (ASE) for a radar missile. Window 19 shows the radar missile's (MRM) time to go in seconds, as `35 SEC`. Before the launch it is steady: the missile's predicted time of flight, shown while the radar tracks a target between the maximum and minimum ranges. After the launch it flashes and counts down the time the radar must keep illuminating the target. When the target has turned to or beyond the missile's limit, the window shows LOST for 15 seconds#to[section I, "HUD window 19", page 1-81; "HUD format", figure 1-23 sheet 4]. The real symbols of the target designator box, the shoot cue and the gun reticle are in TO 1F-15E-34-1-1, which is not public: open.
- *Air-to-ground.* The delivery reticle, a 50 mil circle with a 2 mil pipper, at the computed impact point (CDIP), on the velocity vector (AUTO), or on the boresight of an electro-optical weapon; the target designator diamond; and the break X when the jet dives more than 3° and a 4 g pull-out reached in 2 s would end under 200 ft of radar altitude#to[section I, "HUD symbols", figure 1-22, page 1-71].

=== The HUD's controls

The pilot sets the HUD's brightness, the symbology and the source of the altitude and speed windows on the HUD control panel under the combiner and on the UFC (@ufc)#to[section I, "Upfront controls (UFC)", "Data 1 display", page 1-62]. The velocity vector is caged or uncaged by the throttle's laser fire button in the navigation and instrument master modes (@hotas).

#in-sim[
  - The HUD is the F-15E's, drawn on the 3D cockpit's combiner and labelled F-15E in the sim; the Israeli jet's own HUD software is not public, so the F-15E's is used. It draws windows 1, 2, 2A, 3 to 9, 13, 14, 14A and 15 to 20, the heading scale, the pitch ladder, the velocity vector, the waterline symbol, the gun cross, the radar altimeter thermometer, the bank scale, the air-to-air range scale and the air-to-ground reticle with its diamond and break X. Window 14 shows SNIFF or FLOOD while the radar is in that mode, and window 7 the target's Mach in the visual ident mode (@radar). The allowed g is the overload warning system's, from the gross weight, the Mach number and the stores#to[section I, figures 1-22 and 1-23; the sim's HUD is drawn from them].
  - In terrain following (@pods) the HUD draws the pitch command of the navigation pod: a box in manual terrain following, which the pilot flies the velocity vector into, and a bar in automatic terrain following. Both stop under the heading scale (inferred). The bank scale shows in the air-to-ground mode too, and the airspeed flashes outside the TF speed band (inferred).
  - Window 19's time to go shows in all the air-to-air modes, for the AIM-120 and the AIM-7. After the launch it counts the time to impact of the missile flying the longest, the AIM-120's too (inferred: the flight manual's count is the AIM-7's illumination time). A missile launched in FLOOD counts down from its first value in real time, as the flight manual says; the others follow the target's turns. LOST shows when a missile's predicted flight ends before it reaches its target (inferred: the sim's own reckoning of the missile's limit).
  - Where the avionics manual holds the symbol (the target designator box, the shoot cue, the missile seeker circle, the gun sight, the ILS steering bars), the sim draws the F-15A/C's, which is inferred.
  - The HUD's power and brightness are its knob on the HUD control panel (#row("HUD_BRT")). The UFC sets the speed's source (C, T or G) and the radar altitude in window 14A (@ufc). The HUD can be taken in command with the castle switch (@displays).
  - Window 2A, under the angle of attack, shows the true or ground speed (T or G) while the UFC selects it; window 1 stays calibrated. Window 4 shows IN CMD while the front seat commands the HUD. Window 16 shows the #term("INS") alignment's titling (@navigation).
  - In the NAV mode, with the HUD in command, #key("Laser designator") (the laser fire button) cages the velocity vector: it moves to the centre line and flashes, the pitch ladder follows it, and a dashed ghost vector marks the true velocity. While the laser fires, the button stops it instead. Snap-look and look-into-turn cage the vector too.
  - In terrain following the bank scale carries two carets at the bank limit, and windows 3 and 15 show OBST when a turn to the left or right would meet terrain the ride cannot clear. Windows 8 and 9 show the fly-up's name, LIMIT and NO TER, above and below the velocity vector. The rules of the carets and the cautions are inferred, as is showing LIMIT and NO TER side by side.
  - With an air-to-ground point designated (by the radar, or tracked by the targeting pod), the target designator box stands on it and window 18 shows its range as G. A radar or laser range also draws the range bar inside the reticle: one turn is 12,000 ft.
  - #term("Not modelled"): window 21 (the training cue: the sim's stores have no training mode), a laser firing legend (the flight manual shows none) and the other controls of the HUD control panel.
]
