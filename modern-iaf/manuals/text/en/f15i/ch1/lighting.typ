#import "src.typ": *

=== Exterior lights

The exterior lights are worked from the exterior lights control panel and the miscellaneous control panel, both on the front cockpit's left console (#row("EXT_LIGHTS"))#to[section I, "Lighting equipment - exterior lighting"].

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("EXT_LIGHTS")], [Green on the right wing tip, red on the left, white below the top of the left fin. A knob: OFF, 1 to 5, BRT, FLASH. With the anti-collision lights on they burn steady and bright#to[section I, "Position lights"].],
  [#row("LT_ANTI_COLL")], [On the leading edge of each wing outboard of the intake and below the top of the right fin. A switch: OFF, ON#to[section I, "Anti-collision lights"].],
  [#row("LT_FORMATION")], [Six green strip lights: on the wing tips, the forward fuselage and the aft fuselage. A knob: OFF, 1 to 5, BRT#to[section I, "Formation lights"].],
  [#row("LT_TAIL_FLOOD")], [Light the fins for joining up at night: OFF, DIM, BRT#to[section I, "Vertical tail flood lights"].],
  [#row("LAND_TAXI")], [The landing and taxi lights on the nose gear strut: OFF, LDG LIGHT, TAXI LIGHT. They are off with the gear handle up#to[section I, "Landing and taxi lights"].],
)

=== Interior lights

The interior lights' controls are on the interior lights control panel on the right console of each cockpit: #row("LT_CONSOLE"), #row("LT_INST"), #row("LT_FLOOD")#to[section I, "Interior lighting"].

- *Instrument and panel lights* (INST PNL): every instrument and panel of the front instrument panel, the displays, the upfront control (#row("LT_UFC")), the standby compass (#row("LT_STBY_COMP")) and the #term("HUD") have their own lighting#to[section I, "Instrument lighting"].
- *The utility light* in the front cockpit is the only cockpit light that works on the starter's generator#to[section I, "Instrument lighting"].
- *Chart light* (#row("LT_CHART")): on the canopy bow, for the pilot's lap#to[section I, "Chart lights"].
- *DISPLAY* (#row("LT_DISPLAY")): DAY or NIGHT, the displays' greatest brightness#to[section I, "Display lighting switch"].
- *WARNING CAUTION* (#row("LT_WARN_CAUT")): puts the warning, caution and advisory lights from their bright day level into a dim night range, set with the knob from RESET. They go back to day brightness when the power is lost, the INST PNL lights are off, or the storm flood lights are at full#to[section I, "Warning/caution lights control knob"].

#in-sim[
  - *Exterior.* #row("EXT_LIGHTS") sets the position lights: OFF, 1 to 5, BRT, FLASH (the Lights Master key goes to BRT). #row("LT_ANTI_COLL") flashes the anti-collision lights, #row("LT_FORMATION") sets the formation lights, #row("LT_TAIL_FLOOD") the tail floods, and #row("LAND_TAXI") the landing and taxi lights. All need the generators on line.
  - *Cockpit.* At night the cockpit is lit by the sim's own flood lights and backlit legends; #row("LT_CONSOLE") and #row("LT_INST") dim the backlit legends together (their mean); #row("LT_FLOOD") dims the flood lights. OFF is dark, full brighter than the middle. #row("LT_CHART") lights the chart light, #row("LT_STBY_COMP") the standby compass (as bright as INST PNL), #row("LT_UFC") sets the upfront control at night, and #row("LT_DISPLAY") at NIGHT halves the displays' brightness.
  - *Warning lights.* #row("LT_WARN_CAUT") at its top (RESET) puts the warning, caution and advisory lights in the night range and then varies them; by day it varies the LOCK/SHOOT lights alone. The night range's greatest brightness, half the day's, is inferred.
  - #term("Not modelled"): the utility light.
]
