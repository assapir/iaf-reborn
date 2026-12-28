#import "src.typ": *

The fire warning and extinguishing system warns of a fire or an overheat in each engine bay and in the bay of the #term("AMAD") and the jet fuel starter, and puts out a fire there with an extinguishing agent#to[section I, "Fire warning/extinguishing system"].

=== Fire lights and extinguisher <fire-lights>

The fire warning and extinguishing panel in the front cockpit has three fire lights, which are also push buttons: *AMAD FIRE PUSH*, #row("lamp_eng_fire_0") and #row("lamp_eng_fire_1"). A light comes on with a fire or an overheat in its bay. The rear cockpit has two fire warning lights, L FIRE and R FIRE, with no extinguisher function#to[section I, "Fire warning/extinguishing system"].

- *An engine's light*, pressed after lifting its spring-loaded guard, shuts off that engine's bleed air and fuel and arms the extinguisher for its bay. The engine slows down, but it can run below idle for up to 120 seconds on the fuel left past the shut-off valve#to[section I, "Fire warning/extinguishing system"].
- *The AMAD light*, pressed the same way, arms the extinguisher for the AMAD and starter bay; the starter keeps working#to[section I, "Fire warning/extinguishing system"].
- An armed light shows a narrow band of yellow and black stripes round its edge. Pressing it again disarms the extinguisher and gives the system back its normal operation#to[section I, "Fire warning/extinguishing system"].

The FIRE TEST / EXTINGUISHER switch, #row("FIRE_EXT"), has three positions: OFF, the normal warning; TEST, which lights the three fire lights, the two burn-through lights and the rear cockpit's lights; and DISCHARGE, which fires the extinguisher into the armed bay. DISCHARGE is behind a lever lock and springs back to OFF#to[section I, "Fire test/extinguisher switch"].
Only the AMAD light tests while the starter alone gives electrical power#to[section I, "Fire test/extinguisher switch"].

=== Afterburner burn-through

Two more lights on the panel, *L* and *R AB BURN THRU*, come on with a burn-through or an overheat at one point of that engine's afterburner section#to[section I, "Fire warning/extinguishing system", and "Fire voice warnings"].

=== Voice warnings

With the -229 engines the voice warns when an engine's #term("FTIT") passes 1,107~°C, or with a fire. It says "Warning, overtemp left" or "right", "Warning, engine fire left" or "right", "Warning, AMAD fire", or "AB burn thru left" or "right", pauses and says it again#to[section I, "Fire voice warnings"]. The FIRE SENSOR caution on a display means that one or more fire sensors have failed; the master caution and ENGINE lights come on with it#to[section I, "Fire sensor caution"].

A fire in a bay can reach the fuel, the hydraulic lines and the flight controls round the engine (inferred), so it is acted on at once. The procedure is in @emergency-engine.

#in-sim[
  - *A fire.* A hit can set either engine on fire. #then[That engine's fire light: #row("lamp_eng_fire_0") or #row("lamp_eng_fire_1") lights; the voice says "Warning, engine fire left" or "right", and that engine gives no thrust: the jet keeps half its thrust.]
  - *The extinguisher.* #key("Extinguish engine fire") puts the fire out once a flight. #then[The fire goes out and the engine's thrust comes back; its afterburner stays lost.] With both afterburners lost, the throttle stops at military power. #row("FIRE_EXT") at DISCH does the same.
  - *The fire light's push.* Pressing an engine's fire light shuts off that engine's fuel and bleed air. #then[The engine winds down at once, and the #term("JFS") does not turn it.] An engine fire started as a failure goes out with it; a fire from a hit needs the extinguisher. Pressed again, the light gives the engine its fuel back.
  - *The test.* #row("FIRE_EXT") held at TEST. #then[The fire lights and the burn-through lights come on and the voice calls each fire and burn-through in turn.] While the starter alone gives power, only the AMAD light tests.
  - *An AMAD fire or a burn-through* comes as a simulated failure (@emergency-amad-flight, @emergency-burn-thru). The AMAD light can be pressed: it arms the bottle for that bay. *An overtemperature* does too (@emergency-stall).
  - *#term("Not modelled").* The 120 seconds an engine runs on after its light is pressed, the fire sensor's failure.
]
