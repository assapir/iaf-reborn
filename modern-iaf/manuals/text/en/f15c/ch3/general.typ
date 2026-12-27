#import "src.typ": *

This chapter gives the #jet.name's emergency procedures in the order of the F-15C's flight manual: starting, on the ground, on take-off, in flight, on landing, and last the ejection. Each emergency says what it is, how you recognise it and what to do in order. A line under each heading says whether the sim can produce it; the real procedure is given in both cases. The procedures are those for the F100-PW-220 engine where the manual gives the two engines apart.

=== The three rules <emergency-rules>

The flight manual puts three rules before every procedure#to[page 3-2]:

+ *Maintain aircraft control.* Fly first; a switch can wait a few seconds.
+ *Analyse the situation and take the proper action.* Read the lights before acting, and do only the steps the problem asks for.
+ *Land as soon as practicable.*

When damage or a failure may change how the jet handles, make a controllability check before the landing (@emergency-controllability). Keep the canopy on in a crash landing, an aborted take-off and an arrested landing#to[page 3-2].

=== Two engines <emergency-two-engines>

Each engine drives its own generator and hydraulic pumps through its own gearbox, the #term("AMAD") (@secondary-power). One engine flies the jet. The loss of the second source of electricity and hydraulics is the larger concern, so an ailing engine is kept running, even at idle, where it is safe#to[page 3-28].

=== How the jet tells you <emergency-signs>

A fault shows on the red warning lights, on the amber caution lights with MASTER CAUTION, and by the voice warnings and the tones (@warnings).

#in-sim[
  - *Where a fault comes from.* From damage (a hit, the gear down at too high a speed, a hard touchdown), from the pilot's own actions (an empty tank, a throttle at OFF), or from a simulated emergency (an engine fire, a flame-out, a hydraulic, electrical, flight control or landing gear failure, a gearbox fire, an oil, overtemperature, compressor stall, bleed air, cooling, fuel pump, anti-skid or flap failure). Systems do not fail by chance.
  - *Damage* #then[lights #row("lamp_master_caution_0").] It can take either engine, either afterburner, the fuel (a leak), the hydraulics, the flight controls, the generators, the flaps, the speed brake, the gear, the instruments, the #term("HUD") and the weapons.
  - *#term("Not modelled").* The failures that this chapter marks so.
]
