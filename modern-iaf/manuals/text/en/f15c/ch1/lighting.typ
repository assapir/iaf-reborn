#import "../src.typ": *

=== Exterior lights

The controls are on the exterior lights panel and the miscellaneous panel, both on the left console#to[page 1-53].

#facts(
  [#row("EXT_LIGHTS")], [Green on the right wing tip, red on the left, white below the tip of the left fin. OFF, 1 to 5, BRT, FLASH. With the anti-collision lights on they burn steady and bright.],
  [#row("LT_ANTI_COLL")], [Three red lights: on the leading edge of each wing outboard of the intake, and below the tip of the right fin. OFF, ON.],
  [#row("LT_FORMATION")], [Six green strips: on the wing tips, the forward fuselage and the aft fuselage. OFF, 1 to 5, BRT.],
  [#row("LT_TAIL_FLOOD")], [Lights the fins for joining up at night. OFF, DIM, BRT.],
  [#row("LAND_TAXI")], [The landing and taxi lights on the nose gear strut. They are off with the gear handle up.],
)
The lights are the flight manual's#to[pages 1-53 and 1-54].

=== Interior lights

The controls are on the interior lights panel on the right console#to[pages 1-54 and 1-55].

- *Panels and instruments.* One knob each for the left console (#row("LT_CONSOLE")), the right console (#row("BAZ_LT_CONSOLE_R")), the flight instruments (#row("LT_INST")), the engine instruments (#row("BAZ_LT_ENG")) and the other instruments (#row("BAZ_LT_AUX")). #row("LT_STBY_COMP") lights the standby instruments.
- *Storm flood*, #row("LT_FLOOD"): four floodlights under the canopy sills.
- *Warning and caution lights*, #row("LT_WARN_CAUT"): turned to RESET, the knob takes these lights from their bright day level to a dim night range, and then sets their brightness. They go back to bright when the flight instruments' lights are off or the storm flood lights are at full.
- *The utility light* is the only cockpit light that works on the starter's generator.

#display("night", [The cockpit at night: the backlit labels, the displays and the instruments.], width: 90%)

#in-sim[
  - *Exterior.* The five controls work, with the generators on line.
  - *Cockpit.* At night the cockpit is lit by floodlights and backlit labels. The five panel and instrument knobs together dim the labels, and #row("LT_FLOOD") dims the floodlights: OFF is dark. #row("LT_STBY_COMP") lights the standby compass, as bright as #row("LT_INST") sets.
  - *Warning lights.* By day #row("LT_WARN_CAUT") sets the LOCK/SHOOT lights alone.
  - *#term("Not modelled").* The utility light.
]
