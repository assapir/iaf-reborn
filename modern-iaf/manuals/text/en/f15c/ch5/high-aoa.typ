#import "../src.typ": *

The real jet has no angle-of-attack limiter. Its resistance to stalls, departures and spins is its design's. The angle of attack (#term("AOA")) is in the units of the jet's gauge (@instruments).

=== Stalls

- *At 1~g.* A light buffet starts at about 18 units, grows until 23 units, then stays. Stores bring it on earlier and make it heavier. Above 30 units the wings rock and the nose swings a little. With the stick fully back the angle of attack settles at 45 units or more at 100 kt or less. As it rises above 30 units the stick rolls the jet less well and the rudder better; at the stall neither does much, and the vertical speed indicator is probably at its stop. Moving the stick forward ends the stall at once. Centre it sideways first, or the jet can depart#to[page 6-3].
- *Accelerated.* Heavy buffet with moderate swings, under 10° of sideslip and 20° of bank on average. They die down quickly as the speed falls#to[page 6-3].
- *Negative.* The last few inches of forward stick add no angle of attack, and the first inches back from the stop do nothing. Some back stick may be needed to recover. No buffet, almost no roll or yaw#to[page 6-3].
- *Gear and flaps down.* As at 1~g, but the buffet starts at about 23 units. Any sideways stick above 35 units can yaw the jet the wrong way, which feels like a reversal of the controls, and a spin may develop quickly#to[page 6-3].

=== Departures

A departure is an uncommanded change of the flight path: a nose slice, a roll away from the stick, a high yaw rate. Its first sign is often the yaw-rate tone (@flight-controls). Not corrected at once, it can become a spin#to[pages 6-4 and 6-5].

- *Where.* Departures should not happen below 30 units at any height, speed or load. Above 30 units, stores and asymmetry make them more likely, the centreline tank alone more again. The jet resists them better low down.
- *The weak region.* Between 40 and 44 units, at Mach 0.50 to 0.76, the jet's directional stability is slightly lower. A symmetric jet departs only there, usually after wing rock or yaw swings.
- *Recovery.* Centre the controls at the first sign. The jet recovers, usually within one turn in roll and with little height lost. Do not jettison stores: they can hit the jet. The procedure is in @emergency-control.

The descriptions are the flight manual's#to[page 6-5].

=== Spins

With a symmetric load and the stick held fully back, the jet is extremely spin resistant: full crossed controls across a wide range of speeds do not spin it. After a departure, full sideways stick near neutral can spin it in as little as 3 seconds, sooner with the centreline tank alone#to[page 6-6].

#table(
  columns: (auto, 1fr, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Spin*], [*What it is*], [*Recovery*]),
  [Highly oscillatory], [70 to 80 units, 60° to 90° a second of yaw, swinging ±32 units and ±20° a second], [Centre the controls: 1 to 1½ turns and 2,500 to 4,000 ft. It can also take 3½ turns and 7,000 ft, or go flat. Stick into the spin recovers it almost at once.],
  [Flat], [70 to 90 units, 75° to 135° a second of yaw, often steady, at times 3 to 4~g that push the pilot forward], [Centring the controls is not enough: nearly full stick into the spin. 2 to 4 turns, 10 to 20 seconds, 3,000 to 6,000 ft or more.],
  [Low rate], [About 60° a second of yaw, mild swings; very rare], [The flight manual gives none of its own.],
  [Inverted], [−55 to −60 units, 40° to 45° a second of yaw], [Centre the controls: about 1½ turns and 4,000 ft.],
)
The figures are the flight manual's#to[pages 6-6 and 6-7]. Stick against the spin speeds it up. Above 60° a second of yaw the flight controls' spin recovery mode gives full aileron at any stick position#to[page 6-7].

=== Autorolls

An autoroll is a rolling and yawing motion that goes on by itself, at 20 to 25 units with a small yaw rate; the wing is not stalled. It starts typically at 200 to 300 kt and 20 to 30 units, when the jet is rolled with the rudder alone and the stick is then eased forward#to[pages 6-7 and 6-8].

- *Positive g.* Roll and yaw go the same way. Rudder against the roll ends it. Apply it slowly: the nose pitches down as the roll stops. Stick against the roll is a spin input.
- *Negative g.* Roll and yaw are opposite and slow, with no tone. Centring the controls ends it; a lot of back stick may be needed to take off the negative g.

=== The engines

A violent out-of-control manoeuvre can stall an engine so that it must be shut down and started again. At very low speed and high angle of attack the afterburner can blow out and the engine stall. No engine fault has come from a stall or a tail slide at military power or idle#to[page 6-7].

#in-sim[
  - *The stall.* No limiter holds the jet when you fly by hand. With the stick fully back the angle of attack settles near 45 units. The buffet shakes the view from 18 units, up to 23; stores bring it on earlier and make it stronger. Above 30 units the wings rock and the stick rolls the jet less.
  - *Departures* start as described above: a sideslip between 40 and 44 units at Mach 0.50 to 0.76, a heavy wing, or full sideways stick after a departure with the stick not fully back.
  - *Spins.* The oscillatory, flat and inverted spins fly and recover as in the table. A flat spin takes full stick into the spin: about 2½ turns, 11 seconds and 3,700 ft. The spin recovery mode gives full aileron at any fore and aft position above 60° a second of yaw, until it is below 30°.
  - *The engines.* Out of control in afterburner for 3 seconds #then[an engine stalls: bangs, and no thrust from it.] Bring the throttles back to military power, then to IDLE (@emergency-stall). At military power or below they do not stall. The 3 seconds and the angles are inferred.
  - *The autopilot* keeps the angle of attack below 25.2° (inferred). In 1~g flight at that angle, power off and flaps up, the jet flies at 135 kt at 45,000 lb.
  - *Warning tones.* With the gear down a high tone beeps from 30 units, faster as the angle grows. With the gear up a lower tone beeps from 30° a second of yaw, at its fastest at 60°.
  - *Inferred.* The moments that produce the spins, the strength of the buffet, and the gauge's units in degrees.
  - #term("Not modelled"): autorolls, the low-rate spin.
]
