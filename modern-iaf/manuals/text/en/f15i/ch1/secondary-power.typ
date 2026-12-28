#import "src.typ": *

The secondary power system starts the engines, then takes the power from each running engine to the jet's accessories. It has a hydraulic motor that runs on accumulators, a central gearbox, the jet fuel starter and two accessory gearboxes, one for each engine#to[section I, "Secondary power system"].

=== The gearboxes

- *The accessory gearboxes* (#term("AMAD")). Each is joined to its engine and drives that side's utility hydraulic pump, flight control hydraulic pump and generator. The pumps and the generator of one side are enough for all the jet's systems if the other engine or its gearbox fails#to[section I, "Airframe mounted accessory drive (AMAD)"].
- *The central gearbox* (#term("CGB")). It joins the starter to the left or the right accessory gearbox for a start. Once that engine runs, the central gearbox lets go of it, and the engine drives its own gearbox#to[section I, "Central gearbox (CGB)" and "Airframe mounted accessory drive (AMAD)"].

=== The jet fuel starter <jfs>

The #term("JFS") is a small jet engine on the central gearbox. It is the only way to turn the engines for a start. A hydraulic motor spins it up, driven by two accumulators that the utility hydraulic system recharges when an engine runs; a hand pump can charge them too. The starter burns fuel from the jet's tanks, and its own generator powers its ignition and control. It can start either engine, but one at a time#to[section I, "Engine starting system" and "Jet fuel starter (JFS)"].

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [#row("JFS")], [ON, OFF, on the engine control panel. OFF stops the starter at any time; after both engines have started it stops by itself#to[section I, "JFS starter switch"].],
  [#row("JFS_HANDLE")], [On the lower right of the main instrument panel. Pulled, it releases one accumulator into the hydraulic motor, which starts the starter. Turned 45° to the left and pulled, it releases both, or the one that is left. It springs back#to[section I, "JFS control handle"].],
  [#row("lamp_jfs_ready_0")], [On the engine control panel: the starter runs and can be coupled to an engine. It goes out when the starter stops#to[section I, "JFS ready light"].],
  [*JFS LOW caution*], [A starter accumulator's pressure is low. After a start it is on until a running engine has recharged them#to[section I, "JFS LOW caution"; section II, "Starting engines"].],
)

=== How a start goes

The engine's master switch is ON; the starter runs and its READY light is on. Raising the engine's throttle finger lift couples the starter to that engine: the starter's whine drops as its clutch engages, then rises higher than before, and the engine turns. The starter turns it smoothly until it lights, or until it reaches its steady windmill speed of 23 to 30~%. The throttle goes from OFF to IDLE and the engine runs up to idle. Then the starter lets go of that engine and is ready for the other one; after the second start it stops by itself, at about 50~% #term("RPM") of the second engine. The right engine is started first, so that the right utility pump can be checked alone#to[section I, "Jet fuel starter (JFS)"; section II, "Starting engines"].

During a start on the jet's own power the starter's generator powers the intercom, the front cockpit's utility light and the AMAD fire warning. The emergency generator comes on at 15 to 17~% RPM, and the first main generator at 56 to 58~%#to[section I, "JFS generator"; section II, "Starting engines"] (in the sim at 18~% and 57~%). The steps are in @cold-start; a start that goes wrong is in @emergency-ground.

#in-sim[
  - *The start.* #row("JFS") at ON arms the JFS and stays ON; #row("JFS_HANDLE") pulled starts it. #row("JFS") at OFF shuts it down. #key("Starter (JFS / IPP)") does both: it sets the switch to ON and pulls the handle. While the JFS turns an engine, the key sets the switch to OFF, which stops it. While the JFS runs free with one engine started, the key starts the other. #row("lamp_jfs_ready_0") lights while it runs. The JFS turns one engine at a time, the right first, and only with that engine's #row("ENG_MASTER_R") or #row("ENG_MASTER_L") at ON. It uses the F-16's times with the #jet.short's own speeds: 18~% #term("RPM") in about 13.5 seconds, light-off 5 seconds after the throttle leaves OFF, and idle about 15 seconds after that. Then the JFS turns the left engine, lights it by itself, and stops once it runs (speeds from the flight manual, times inferred). The finger lifts are drawn and do not move: #key("Left throttle OFF / IDLE") and #key("Right throttle OFF / IDLE") lift them.
  - *Sounds.* The starter's whine is heard while it runs.
  - *The starter's generator.* On a start without a generator or external power it lights #row("EMD") with each engine's RPM and temperature, and powers the voice's calls for the AMAD fire and the overtemperatures (inferred).
  - *The accumulators.* Each start of the JFS empties one of the two, and JFS LOW comes on. A running engine fills them, or the ground crew's hand pump: one in 3 minutes (inferred). The brakes take from them too (@emergency-brakes).
  - *#term("Not modelled").* The accessory gearboxes and the central gearbox as systems; the other systems that the starter's generator powers.
]
