#import "src.typ": *

The jet's main flight data are on the #term("HUD") and on the displays: the attitude director (ADI) and the horizontal situation indicator (HSI) can be shown on any #term("MPD") or #term("MPCD")#to[section I, "Attitude director indicator (ADI)" and "Horizontal situation indicator (HSI)"]. Standby instruments back them up in both cockpits. Their data come from the pitot-static system and the air data computer#to[section I, "Pitot-static system" and "Air data computer"].

#grid(columns: (1fr, 1fr), column-gutter: 14pt,
  display("adi", [The ADI format, on the right MPD.], width: 100%),
  display("hsi", [The HSI format, steering to a point.], width: 100%),
)

=== Air data

Each side of the forward fuselage has a pitot-static mast, and each intake has its own pitot mast and static port, so each intake's controller gets its own side's data. The pitot heat switch (ON, OFF) on the right console, #row("ANTI_ICE_PITOT"), heats all four probes#to[section I, "Pitot-static system" and "Pitot heat switch"].
The air data computer corrects the probes' data, computes the speeds, the height and the angle of attack, checks them, and raises a caution when they are bad; it has no controls#to[section I, "Air data computer"]. The angle-of-attack probes on both sides of the nose heat themselves in the air#to[section I, "Angle-of-attack (AOA) probes"].

=== The instruments

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("ASI")], [Works straight from the pitot and static pressures: 60 to 850 kt#to[section I, "Standby airspeed indicator"].],
  [#row("ALT")], [Works straight from the static pressure. The pressure setting is set on the front one only#to[section I, "Standby altimeter"].],
  [#row("ADI_ball")], [A gyro of its own, with roll through 360° and pitch to 90° up and 78° down; past these stops it tumbles. Pulling its knob, #row("SBY_CAGE"), cages it level; it needs a minute of power first. The OFF flag shows no power or a caged gyro#to[section I, "Standby attitude indicator"].],
  [#row("VVI")], [From the air data computer; an OFF flag when it has no power or no valid data#to[section I, "Vertical velocity indicator"].],
  [#row("AOA")], [Front cockpit only: 0 to 45 units (#term("AOA")). A T-shaped index marks the approach's angle of attack, 20 to 22 units#to[section I, "Angle-of-attack (AOA) indicator"].],
  [*Standby compass*], [On the canopy arch, front cockpit only#to[section I, "Standby magnetic compass"].],
)

The flight manual gives every angle of attack in units of this scale, and so does this manual where it quotes one. Their relation to degrees is open.

=== Radar altimeter and low altitude warning

The radar altimeter measures the height over land and water. Its RDR ALT switch on the left console (#row("RDR_ALT")) has OFF, ON and OVERRIDE#to[section I, "Radar altimeter" and "Radar altimeter switch"].
The LOW ALT light, at the top of the instrument panel in both cockpits, comes on when the jet has climbed above a radar height set on the upfront control and then goes below it, and the voice says "Low altitude". It stays on until the jet climbs above that height again, the radar altimeter is turned off, the height is changed, or the warning is turned off on the upfront control#to[section I, "Low altitude warning light" and "Low altitude voice warning"].

#in-sim[
  - *HUD.* The #term("HUD") draws the F-15E's flight symbols: the airspeed and the height in boxed windows, the angle of attack, the Mach number and the g, and the heading scale.
  - *Instruments.* The standby airspeed, altimeter, attitude, angle of attack and vertical velocity, the clock, the cabin altimeter, the fuel quantity and the three hydraulic gauges are driven. The MPDs and the MPCD draw the F-15E's formats (@displays) and the UFC its rows (@ufc); the engine monitor display shows each engine's #term("RPM"), temperature, fuel flow, nozzle position and oil pressure (@engine).
  - *Compass.* The compass control panel works the AHRS heading: SLAVED follows the magnetic heading, DG drifts with the earth's turn less the latitude set, COMP reads the detector; #key("Compass PUSH TO SYNC (held)") synchronises it. The AHRS heading shows on the HSI with the displays.
  - *A hit.* Damage to the instruments shows on the damage page only: the gauges go on reading (the sim's own rule).
  - *Radar altimeter.* #row("RDR_ALT") at ON powers it, and the HUD shows the radar height; OFF and OVERRIDE turn it off.
  - *Low altitude warning.* Its height is set and enabled on the UFC's MENU 1. #then[The voice says "Low altitude" once as the radar height falls through that height after the jet was above it, and once when the radar altimeter is turned off.] The LOW ALT light comes on with the call and stays on until the jet is above the height again, the height is set lower or the warning is turned off. It also comes on below 75~% of the terrain-following set clearance with the gear up, and with the warning on while the radar altimeter is already off, both with no call.
  - *Standby attitude.* #key("Standby attitude knob pulled: cage (held) (F-15C, F-15I)"), or the mouse button held on #row("SBY_CAGE"), pulls its knob #then[the ball goes level and its OFF flag shows.] Cage it in level flight only: let go in a bank or a climb, it takes that attitude for level and comes back by about 4° a minute (the rate is inferred). Past 90° up or 78° down it tumbles half a turn in roll; cage it again. Without electrical power it goes on reading for 9 minutes with its OFF flag in view; then it stands still (inferred).
  - *OFF flags.* The angle of attack's and the vertical velocity's show without power and when the air data computer fails.
  - *#term("Not modelled").* Pitot heat and icing; the air data computer's checks (its failure is in @emergency-air-data).
]
