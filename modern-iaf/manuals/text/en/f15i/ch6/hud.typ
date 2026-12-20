#import "src.typ": *

#to-line

The #term("HUD") is a holographic combiner showing a 21° by 28° field, with raster and stroke symbols, and it also carries FLIR video. It shows its data in numbered windows: digital readouts#to[section I, "Head-up display (HUD)", page 1-68, figures 1-22 and 1-23]. Its control panel is under the HUD (@cockpit).

=== The windows

#table(columns: (22%, 1fr), table.header[*Place*][*What it shows*],
  [Left], [Window 1: the airspeed in a box, its source letter to the left (C calibrated; T true or G ground when selected on the UFC). Window 2: the angle of attack under it. Window 5: the gun rounds, and the missile count and type in priority. Window 6: the Mach number with the gear up. Window 7: the present g on the left and the allowed g on the right#to[section I, "HUD symbols", figure 1-22, page 1-70].],
  [Right], [Window 13: the altitude in a box, with B barometric or R radar when selected on the UFC. Window 14: the vertical velocity; 14A: the radar altitude. Window 17: the steering mode and destination (NAV, TCN, ILSN, GT). Window 18: the range and its source (R radar, G air-to-ground, N navigation, T TACAN). Window 19: the times (a missile's time to go, time to impact, time to release, the navigation time to go). Window 20: the course set, the target's aspect or the air-to-ground delivery mode (CDIP, AUTO, GUN, GUIDED), and the height-above-target sensor#to[section I, "HUD symbols", figure 1-22, page 1-70; "HUD format", figure 1-23, pages 1-73 to 1-79].],
  [Top], [The heading scale, 30° shown, with the command heading marker.],
  [Centre], [The pitch ladder on the velocity vector: 5° rungs to 85° either way, bent toward the horizon, dive rungs dashed; the longer horizon line; the zenith circle and the nadir circle with a cross#to[section I, "HUD symbols", figure 1-22, page 1-70].],
  [Right edge], [The radar altimeter thermometer, in the navigation and air-to-ground modes.],
  [Bottom], [The bank scale, in the navigation mode, with ticks at 0°, 10°, 20°, 30°, 45° and 60°.],
)

=== By master mode

- *Navigation and instrument.* The velocity vector (caged, a ghost vector), the aircraft waterline symbol, the steering cues of the TACAN, the ILS and the navigation steerpoint. With the master arm on, the gun cross stands 2° above the waterline#to[section I, "HUD format", figure 1-23 sheets 1 and 2].
- *Air-to-air.* The range scale at the right of the centre with its minimum and maximum range ticks, the closure at the range caret, and the steering circle (ASE) for a radar missile. The real symbols of the target designator box, the shoot cue and the gun reticle are in TO 1F-15E-34-1-1, which is not public: open.
- *Air-to-ground.* The delivery reticle, a 50 mil circle with a 2 mil pipper, at the computed impact point (CDIP), on the velocity vector (AUTO), or on the boresight of an electro-optical weapon; the target designator diamond; and the break X when the jet dives more than 3° and a 4 g pull-out reached in 2 s would end under 200 ft of radar altitude#to[section I, "HUD symbols", figure 1-22, page 1-71].

=== The HUD's controls

The pilot sets the HUD's brightness, the symbology and the source of the altitude and speed windows on the HUD control panel under the combiner and on the UFC (@ufc)#to[section I, "Upfront controls (UFC)", "Data 1 display", page 1-62]. The velocity vector is caged or uncaged by the throttle's laser fire button in the navigation and instrument master modes (@hotas).

#in-sim[
  - The HUD is the F-15E's, drawn on the 3D cockpit's combiner and labelled F-15E in the sim; the Israeli jet's own HUD software is not public, so the F-15E's is used. It draws windows 1, 2, 5, 6, 7, 13, 14, 14A, 17, 18, 19 and 20, the heading scale, the pitch ladder, the velocity vector, the waterline symbol, the gun cross, the radar altimeter thermometer, the bank scale, the air-to-air range scale and the air-to-ground reticle with its diamond and break X. The sim shows the allowed g as the jet's own limit, +8.1 g, at every weight (inferred)#to[section I, figures 1-22 and 1-23; the sim's HUD is drawn from them].
  - In terrain following (@pods) the HUD draws the navigation pod's cues as the F-16's LANTIRN does: the TF box, which the pilot flies the velocity vector into, LIMIT, NO TER and the fly-up's name; the bank scale shows in the air-to-ground mode too, and the airspeed flashes outside the TF speed band (inferred: the F-15E's TF symbols are in the avionics manual).
  - Where the avionics manual holds the symbol (the target designator box, the shoot cue, the missile seeker circle, the gun sight, the ILS steering bars), the sim draws the F-15A/C's, which is inferred.
  - #term("Not modelled"): windows 3, 4, 8, 9, 15, 16 and 21 (terrain following, in command, alignment, training), the true and ground speed in window 2A unless the UFC chose them, the ghost velocity vector, the laser cue and the missile's time to go. The HUD control panel and the take-command bars are not in the sim.
]
