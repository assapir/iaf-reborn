#import "../src.typ": *

The secondary power system starts the engines, then takes the power from each running engine to the jet's accessories. It has a hydraulic motor that runs on accumulators, a central gearbox, the jet fuel starter and two accessory gearboxes, one for each engine#to[pages 1-7 and 1-8].

=== The gearboxes

- *The accessory gearboxes* (#term("AMAD")). Each is joined to its engine and drives that side's utility hydraulic pump, flight control hydraulic pump and generator. The accessories of one side are enough for the jet's systems if the other engine or its gearbox fails#to[page 1-8].
- *The central gearbox* (#term("CGB")). It joins the starter to the left or the right accessory gearbox for a start. Once that engine runs, the central gearbox lets go of it, and the engine drives its own gearbox#to[page 1-8].

=== The jet fuel starter <jfs>

The #term("JFS") is a small jet engine on the central gearbox. It is the only way to turn the engines for a start, and it can start either engine, one at a time. A hydraulic motor spins it up, driven by two accumulators that the utility hydraulic system recharges; a hand pump can charge them too. The starter burns fuel from the jet's tanks, and its own generator powers its ignition and control#to[page 1-8].

#facts(
  [#row("JFS")], [ON, OFF, on the engine control panel. OFF stops the starter at any time; after both engines have started it stops by itself#to[page 1-9].],
  [#row("JFS_HANDLE")], [On the lower right of the main instrument panel. Pulled, it releases one accumulator into the hydraulic motor. Turned 45° to the left and pulled, it releases both, or the one that is left. It springs back#to[page 1-9].],
  [#row("lamp_jfs_ready_0")], [On the engine control panel: the starter is ready to be coupled to an engine. It goes out when the starter stops#to[page 1-9].],
  [*JFS LOW light*], [On the caution light panel: the pressure of an accumulator is low#to[page 1-9].],
)

=== How a start goes

The engine's master switch is ON, the starter runs and its READY light is on. Raising the engine's throttle finger lift couples the starter to that engine and the engine turns. At 18~% #term("RPM") the throttle goes from OFF to IDLE, and the engine runs up to idle. Then the starter lets go of that engine and is ready for the other one. It stops by itself at about 50~% RPM of the second engine. The right engine is started first#to[pages 1-8 and 2-6]. The whole procedure is in @cold-start, and a start that goes wrong in @emergency-ground.

During a start on the jet's own power the starter's generator powers the starter's ignition and control and, with the READY light on, the intercom, the utility light and the AMAD fire warning#to[page 1-20]. A main generator comes on line at about 44~% RPM#to[page 1-18A].

#in-sim[
  - *The start.* #row("JFS") at ON arms the JFS and stays ON; #row("JFS_HANDLE") pulled starts it. With the switch at OFF the handle does nothing. #key("Starter (JFS / IPP)") does both. While the JFS turns an engine, the key sets the switch OFF, which stops it. While the JFS runs free with one engine started, the key starts the other. #row("lamp_jfs_ready_0") is on while it runs. The JFS turns one engine at a time, the right first, and only with that engine's #row("ENG_MASTER_R") or #row("ENG_MASTER_L") at ON. It turns the engine to 18~% RPM in about 13.5 seconds. With the throttle out of OFF the engine lights 5 seconds later and reaches idle about 15 seconds after that. Then the JFS turns the left engine, and stops by itself once that runs; the switch stays ON (speeds from the flight manual, times inferred).
  - *Throttles.* #key("Right throttle OFF / IDLE") and #key("Left throttle OFF / IDLE") raise the finger lift and move the throttle.
  - *Sound.* The starter's whine is heard while it runs.
  - *The accumulators.* Each start of the JFS empties one of the two, and JFS LOW comes on. A running engine fills them, or the ground crew's hand pump: one in 3 minutes (inferred). The brakes take from them too (@emergency-brakes).
  - *#term("Not modelled").* The gearboxes as systems.
]
