#import "src.typ": *

The jet tells the crew of a fault in three steps of urgency: red warning lights, amber cautions and green or white advisory lights, with tones and a voice for the most urgent#to[section I, "Warning/caution/advisory lights"].

=== Warning lights

The red warning lights call for the crew's action at once. Apart from the gear handle's light, they are at or near the top of the instrument panel in both cockpits: the fire lights (@fire), the AB BURN THRU lights (front cockpit only), CANOPY UNLOCKED (@canopy-seat) and LOW ALT (@instruments). The row of red lights over the right display is @fig-p-warning#to[section I, "Warning/caution/advisory lights", "Canopy unlocked warning lights" and "Low altitude warning light"].

=== Cautions

A caution calls for action, though less at once. Most cautions show as text on a display: in the front cockpit on the right #term("MPD"), in up to three columns, the newest at the top of the right column. Pressing MASTER CAUTION and moving the castle switch on the stick toward another display moves them there#to[section I, "Warning/caution/advisory lights"]. Three amber lights on the caution lights panel (@fig-p-caution) name the category of a displayed caution#to[section I, "Caution lights"]:

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [*ENGINE*], [ATDP, FUEL HOT, INLET ICE, L / R BST PUMP, L / R INLET, L / R BLEED AIR, L / R ENG CONTR, L / R OIL PRESS],
  [*FLT CONTR*], [AUTO PLT, #term("CAS") PITCH, CAS YAW, CAS ROLL, RUDR LMTR, PITCH RATIO, ROLL RATIO, LAT STK LMT],
  [*HYD*], [L / R PUMP, #term("PC1") A, PC1 B, PC2 A, PC2 B, UTL A, UTL B],
)
The lists are the flight manual's#to[section I, "Caution lights"].
The panel's other lights include L GEN and R GEN (@electrical), and EMER BST ON and BST SYS MAL, the only cautions that are both a light and a displayed text (@fuel)#to[section I, "AC electrical power" and "Warning/caution/advisory lights"].

=== Master caution

The MASTER CAUTION lights (#row("lamp_master_caution_0")), at the top of the instrument panel, come on with any caution. Pressing the front one puts them out and readies them for the next caution; the caution itself stays until its fault is gone#to[section I, "Master caution lights"].

=== Advisory lights

The green and white advisory lights show normal states, such as the #term("JFS") READY light and the flaps' position lights. Each is described with its system#to[section I, "Advisory lights"].

The lights test switch, #row("LT_TEST"), lights every warning, caution and advisory light that works, the T/O TRIM light apart#to[section I, "Lights test switch"].

=== Tones and voice

The headsets carry the tones of the gear warning, the angle of attack and departure warnings (@flight-controls) and the #term("OWS") (@ows). The voice says, for the condition behind each: "AB burn thru left / right", "Bingo fuel", "Low altitude", "Over G", "Warning, AMAD fire", "Warning, fuel low", "Warning, engine fire left / right", "Warning, overtemp left / right", "Warning, transfer pump", and two calls of the terrain-following system. "Over G" and the terrain-following calls go on until the condition ends; the others are said twice. The silence button on the intercom panel silences a voice or a tone for up to a minute#to[section I, "Audio warning system"].

In 2012 the Ra'am warned of a fault with a light and a high-pitched tone, with no voice#toi. Whether today's jet speaks, and in which language, is open.

#in-sim[
  - *Lights.* #row("lamp_master_caution_0") lights with a new caution of the jet's systems and goes out when pressed; the caution stays until its cause is gone. #row("LT_TEST") lights every lamp.
  - *Cautions on the displays.* The jet's cautions, the lights-only ones apart, show as text on the right #term("MPD"), in three columns over the bottom row's legends, in the order they came; the HSI leaves out its data blocks under them. MASTER CAUTION held (its push-light, or #key("MASTER CAUTION (held; F-15I: with the castle switch, moves the MPD cautions)")) with a castle switch move left, right or aft puts them on the left MPD, the right MPD or the #term("MPCD"). On the emergency generator alone they are on the MPCD only; the castle switch aft removes them and the next aft move restores them.
  - *Over the right MPD.* AI and SAM light with the threat warning's air intercept and SAM threats, TF FAIL with a terrain-following failure (@pods). EMIS LMT, left of MASTER CAUTION, lights while the UFC's EMIS LMT is selected. LOW ALT is in @instruments, CAN UNLKD in @canopy-seat. The legends' places are a secondary source's (second-hand).
  - *Caution lights panel.* L GEN and R GEN (@electrical), EMER BST ON and BST SYS MAL, FUEL LOW (@fuel), ENGINE (@engine), FLT CONTR (@flight-controls), HYD (@hydraulic), and the dispenser's PROGRAM, MINIMUM, CHAFF and FLARE (@ew) light with their causes. After a #term("BIT") ends NO GO, AV BIT lights. NUCLEAR lights on the lamp test only.
  - *Master caution.* A hit that damages a system #sym.arrow.r *lights the master caution.*
  - *Voice.* The #jet.short speaks the F-15E's calls listed above, each with its light or caution, and no others, one call at a time, in this order: the terrain-following calls ("Obstacle ahead", "TF failed"), "Low altitude", the engine fires, the #term("AMAD") fire, the overtemperatures, the burn-throughs, "Over G", "Fuel low", the transfer pump, "Bingo fuel" (inferred order). The obstacle, TF-failed and "Over G" calls repeat while the condition lasts ("Over G" for 30 seconds in all over a flight); every other call is said once, and again if its condition returns. The calls need AC power; the AMAD fire and overtemperature calls also come on the #term("JFS") generator.
  - *Silence.* #row("RIC_VW_SILENCE") (#key("Voice warnings and tones silenced for a minute")) stops the call being spoken and silences the voice and the tones for one minute; a condition still there after it is called again.
  - *#term("Not modelled").* An #term("AMAD") fire and an afterburner burn-through: their lights come on at the fire test and the lights test only. So does OBST, at the lights test.
]
