#import "../src.typ": *

The fire warning and extinguishing system warns of a fire or an overheat in each engine bay and in the bay of the #term("AMAD") and the jet fuel starter. One bottle of extinguishing gas serves the three bays, once and for one bay#to[page 1-6B].

=== Fire lights and extinguisher <fire-lights>

The fire panel at the top of the instrument panel has three lights that are also push buttons: #row("lamp_eng_fire_0"), #row("lamp_eng_fire_1") and #row("lamp_amad_fire"). A steady light means a fire, a flashing one an overheat#to[page 1-6B].

- *An engine's light*, pressed, shuts off that engine's bleed air and fuel and arms the extinguisher for its bay. The engine slows down, but it can run below idle for up to 30 seconds on the fuel left past the shut-off valve#to[pages 1-6B and 1-7].
- *The AMAD light*, pressed, arms the extinguisher for the bay of the gearboxes and the starter. The starter keeps working#to[page 1-7].
- An armed light shows yellow and black stripes round its edge. Pressed again, it disarms the extinguisher and gives the system back its normal operation#to[page 1-7].

#display("fire", [The fire panel with the extinguisher switch held at TEST: the three lights are on.], width: 50%)

What to do with a fire light on is in @emergency-engine.

The extinguisher switch, #row("FIRE_EXT"), rests at OFF. TEST lights the three fire lights and checks the warning circuits; while the starter alone gives electrical power, it lights the AMAD light only. DISCH fires the extinguisher into the armed bay. Both positions spring back to OFF#to[page 1-7].

=== Voice warnings

The voice says "Warning, engine fire left" or "right" and "Warning, AMAD fire" with a steady light, and "Warning, FTIT overtemp left" or "right" when an engine's #term("FTIT") passes 1,000~°C. It says each warning, pauses and says it once more#to[page 1-57].

#in-sim[
  - *A fire.* A hit can set either engine on fire. #then[That engine's light comes on, #row("lamp_eng_fire_0") or #row("lamp_eng_fire_1")\; the voice says "Warning, engine fire left" or "right", and the engine gives no thrust.]
  - *The light's push.* It shuts off that engine's fuel and bleed air. #then[The engine winds down at once, and the #term("JFS") does not turn it.] Pressed again, the light gives the engine its fuel back.
  - *The extinguisher.* #key("Extinguish engine fire") puts the fire out, once a flight; #row("FIRE_EXT") at DISCH does the same. #then[The fire goes out and the engine's thrust comes back; its afterburner stays lost.]
  - *The test.* #row("FIRE_EXT") held at TEST. #then[The three fire lights come on and the voice calls the fires.]
  - *An AMAD fire* comes as a simulated failure (@emergency-amad-flight). The AMAD light can be pressed: it arms the bottle for that bay. *An overtemperature* does too (@emergency-stall).
  - *#term("Not modelled").* The flashing light of an overheat; the stripes of an armed light; the 30 seconds an engine runs on after its light is pressed.
]
