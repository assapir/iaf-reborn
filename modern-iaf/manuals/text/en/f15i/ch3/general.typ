#import "src.typ": *

This chapter gives the #jet.name's emergency procedures and abnormal operations in the order of the F-15E's flight manual: starting, on the ground, on take-off, in flight, on landing, and last the ejection. Each emergency says what it is, why it matters, how you recognise it, what to do in order, and what follows. A line under each heading says whether the sim can produce it; the real procedure is given in both cases. The procedures are the F-15E's, with its F100-PW-229 engines where the manual gives the two engines apart; that the #jet.short's are the same is inferred.

=== The three rules <emergency-rules>

The flight manual puts three rules before every procedure#to[section III, introduction, page 3-1]:

+ *Maintain aircraft control.* Fly first; a switch can wait a few seconds.
+ *Analyse the situation and take the proper action.* Read the lights before acting, and do only the steps the problem asks for.
+ *Land as soon as practicable.*

When damage or a failure may change how the jet handles, a controllability check comes before the landing (@emergency-controllability). Keep the canopy on in any emergency that can end in a crash or a fire on the ground: an aborted take-off, a crash landing, an arrested landing. Its protection outweighs the small risk of being trapped#to[section III, introduction, page 3-1].

=== Two engines <emergency-two-engines>

The #jet.short has two engines, each with its own generator, hydraulic pumps and gearbox (the #term("AMAD"), @secondary-power). Most engine emergencies leave one good engine, and one engine flies the jet. The loss of electric and hydraulic redundancy is the larger concern, so a failed engine is kept running, even at idle, where it can be#to[section III, "Single-engine operation", page 3-30].

=== How the jet tells you <emergency-signs>

A fault shows on the red warning lights, on the amber caution lights with the master caution light, as a caution message on the displays, and by the voice warning system ("Warning, engine fire, left"). Chapter 1 describes them (@warnings).

#in-sim[
  - A fault comes from damage (a hit, the gear down at too high a speed, a hard touchdown, a load past the structure's limit), from the pilot's own actions (an empty tank, a throttle at OFF), or from a simulated emergency (an engine fire, a flame-out, a hydraulic, electrical, emergency generator, flight control or landing gear failure, a gearbox fire, a burn-through, an oil, overtemperature, compressor stall, bleed air, cooling, fuel pump, anti-skid or flap failure). Systems do not fail by chance.
  - Damage #then[lights #row("lamp_master_caution_0") and sounds the jet's voice warning] (for example, "Warning, engine fire left" or "right" for a fire; the full list of calls is in @warnings). A missile's hit also shakes the jet.
  - Damage can take: either engine (it stops, or it burns), either afterburner, the fuel (a leak), the hydraulics, the flight controls, the generators, the flaps, the speed brake, the gear, the instruments, the #term("HUD") and the weapons. The left and right engines are hit apart.
  - The jet's cautions light the caution lights panel, show on the right #term("MPD"), and light MASTER CAUTION (@warnings).
  - #term("Not modelled"): the other failures this chapter names that come without damage (an engine control fault, for one).
]
