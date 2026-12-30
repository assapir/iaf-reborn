#import "../src.typ": *

The flight instruments are dials with needles. Most take their data from the air data computer and the navigation set; the standby instruments below the centre of the panel work on their own.

=== Air data

Each side of the forward fuselage has a pitot-static mast, and each intake has its own pitot mast and static port. The pitot heat switch, #row("ANTI_ICE_PITOT"), heats all four probes#to[page 1-31]. The air data computer corrects the probes' data and works out the speeds, the height and the angle of attack. It checks them, and raises a flag or a light when they are bad#to[page 1-76].

=== The main instruments

#facts(
  [#row("ASI")], [One pointer reads the calibrated airspeed on the fixed scale, 50 to 1,000 kt, and the Mach number on a scale that turns behind it. Below 200 kt it shows the airspeed only.],
  [#row("ALT")], [A pointer and a counter that shows the height in steps of 20 ft.],
  [#row("VVI")], [The climb or descent.],
  [#row("ACC")], [The load factor now, and the greatest and the smallest since the last reset. The #term("HUD")'s figure is more exact.],
  [#row("AOA")], [The angle of attack (#term("AOA")) in units, 0 to 45. A T-shaped mark shows the approach's angle, 20 to 22 units.],
)
A flag, OFF, appears in the first three and in the angle of attack's dial when power or valid data are lost#to[page 1-59].

The flight manual gives every angle of attack in these units, and so does this manual where it quotes one. The sim draws 21 units at 11.4° (inferred).

=== Attitude indicator

#row("ADI_ball") shows pitch and bank on a ball: a line for every 5° of pitch, and a mark for every 10° of bank with larger ones every 30°. Two bars steer the jet: the bank bar to a TACAN course, a steerpoint or the localizer, the other to the glideslope. Flags show when a signal cannot be trusted#to[page 1-61].

=== Horizontal situation indicator <hsi>

#row("HSI_CARD") shows the jet from above, on a compass card that turns so that the heading is always at the top#to[pages 1-61 to 1-63]:

- *The heading marker*, set with #row("BAZ_HSI_HDG"), is a reminder of a heading.
- *The course arrow*, set with #row("BAZ_HSI_CRS"), is the course to fly.
- *The deviation bar*, the middle part of the arrow, shows the course's place beside the jet. With a TACAN or a steerpoint its full travel is 10°, with a localizer 2½°.
- *The bearing pointer* points to the station or the steerpoint.

#row("BAZ_STEER_MODE") chooses the source: NAV, TCN, ILS/NAV or ILS/TCN (@navigation).

#display("hsi_nav", [The horizontal situation indicator steering to a steerpoint: the heading at the top, the course arrow across the card with the deviation bar beside it, and the bearing pointer at the edge.], width: 46%)

=== Standby instruments

#facts(
  [#row("SBY_ASI")], [Works straight from the pitot and static pressures: 60 to 850 kt.],
  [#row("SBY_ALT")], [Works straight from the static pressure.],
  [#row("SBY_ADI_ball")], [A gyro of its own. It shows roll through 360°, and pitch to 90° up and 78° down. Pulling its knob, #row("SBY_CAGE"), cages it level, after a minute of power. The OFF flag shows no power or a caged gyro.],
  [#row("compass_card")], [A magnetic compass on the canopy arch.],
)
The figures are the flight manual's#to[page 1-59].

#in-sim[
  - *Instruments.* Every dial above, #row("CLOCK_H") and #row("CABIN_ALT") are driven.
  - *HSI.* The bearing pointer hangs straight down when its source gives no bearing. #row("BAZ_HSI_HDG") and #row("BAZ_HSI_CRS") also set the marker and the course of the colour display's HSI page (@displays).
  - *A hit.* It can take the navigation set's data and, with it, attitude hold. The dials go on reading.
  - *Standby attitude.* #key("Standby attitude knob pulled: cage (held) (F-15C, F-15I)"), or the mouse button held on #row("SBY_CAGE"), pulls its knob #then[the ball goes level and its OFF flag shows.] Cage it in level flight only: let go in a bank or a climb, it takes that attitude for level and comes back by about 4° a minute (the rate is inferred). Past 90° up or 78° down it tumbles half a turn in roll; cage it again. Without electrical power it goes on reading for 9 minutes with its OFF flag in view; then it stands still (inferred).
  - *Flags.* The airspeed's, the altimeter's and the vertical velocity's show without power and when the air data computer fails; the angle of attack's, without power.
  - *#term("Not modelled").* Pitot heat and icing; the air data computer's checks (its failure is in @emergency-air-data); the attitude indicator's trim knob.
]
