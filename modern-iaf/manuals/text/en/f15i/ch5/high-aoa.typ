#import "../ch4/src.typ": *

Angle of attack is read in units on the jet's own gauge (@instruments); their relation to degrees is open. The #jet.short has no angle-of-attack limiter: its resistance to stalls, departures and spins is its own design's (inferred: the flight manual describes no limiter).

=== Stalls

- *At 1~g.* A light buffet starts at about 15 units and grows to 23 units, then stays. Stores lower the buffet's start and make it heavier. With the stick fully back the angle of attack settles at 38 units or more at 100 kt or less; an aft centre of gravity gives more. Above 30 units the stick rolls the jet less well and the rudder better; at the stall neither is very effective, and the vertical speed indicator is probably at its stop. Moving the stick forward ends the stall at once: centre the stick sideways first, since any sideslip rolls the jet as the stick goes forward#to[section VI, "1 G stalls", page 6-3].
- *Accelerated.* Heavy buffet with moderate yaw and roll swings, under 10° of sideslip and 20° of bank on average; they die down quickly as the speed bleeds off#to[section VI, "Accelerated stalls", pages 6-3 and 6-4].
- *Negative.* The last few inches of forward stick add no angle of attack, and the first inches back from the stop do nothing; some back stick force may be needed to recover. No buffet, little roll or yaw#to[section VI, "Negative angle-of-attack stalls", page 6-4].
- *Gear and flaps down.* As at 1~g, but the buffet starts at about 23 units. Any roll input above 35 units can yaw the jet the wrong way, which feels like a reversal of the controls, and a spin may develop quickly#to[section VI, "Landing configuration stalls", page 6-4].

=== Departures

A departure is an uncommanded change of the flight path: a nose slice, a roll away from the stick, a high yaw rate as in a spin. The first sign is often the yaw-rate warning tone; not corrected at once, a departure can become a spin#to[section VI, "Departures", page 6-6].

- Departures should not happen below 30 units at any height, speed or load. Above 30 units, stores and asymmetry make them more likely, the centreline tank alone more again. Large sideslip with crossed controls can cause a rolling departure even with the #term("CAS") on. The jet resists departures better low down.
- Between about 40 and 44 units, with sideslip, the jet is directionally unstable. Avoid abrupt stick or rudder there. The gauge lags in a manoeuvre, so it can read 37 to 44 units when the true angle is 40 to 44 units#to[section VI, "Departures", page 6-6].
- A symmetric jet usually warns with wing rock or yaw swings, then departs with a nose slice and a roll. Centring the controls recovers it, usually within one turn in roll and with little height lost; an autoroll can follow#to[section VI, "Symmetric loads", page 6-6A].
- Near the forward centre-of-gravity limit, 22~% MAC, full back stick reaches less angle of attack and the jet can hang between 40 and 44 units long enough to depart#to[section VI, "Center of gravity", page 6-6A].

=== Spins

Clean, symmetric, with the stick held fully back, the jet resists spins: full crossed controls across a wide range of speeds do not spin it. After a departure, full sideways stick near neutral can spin it in as little as 3 seconds, the centreline tank alone sooner#to[section VI, "Spin characteristics", "Symmetric loads", pages 6-6A and 6-7].

#table(
  columns: (auto, 1fr, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Spin*], [*What it is*], [*Recovery*]),
  [Highly oscillatory], [70 to 80 units, 60° to 90° a second of yaw, swinging ±32 units and ±20° a second], [Centre the controls: 1 to 1½ turns and 2,500 to 4,000 ft. Left alone it can take 3½ turns and 7,000 ft, or go flat.],
  [Flat], [70 to 90 units, 75° to 135° a second of yaw, steady, with 3 to 4~g of "eyeballs out" g], [Centring the controls is not enough: nearly full stick into the spin. 2 to 4 turns and 3,000 to 6,000 ft, 10 to 20 seconds.],
  [Low rate], [63 to 65 units, 45° to 60° a second of yaw], [Full stick into the spin. If it does not recover, lowering the gear gives full aileron at any stick position.],
  [Inverted], [−55 to −60 units, 40° to 45° a second of yaw], [Centre the controls: about 1½ turns and 4,000 ft.],
)
The figures are the flight manual's#to[section VI, "Spin characteristics", pages 6-7 and 6-8]. In a flat spin the control system's spin recovery mode gives full aileron at any stick position once the yaw rate has been above 41.5° a second for 5 seconds, and gives it back below 30° a second. Stick against the spin speeds it up. Do not lower the flaps in a spin: it can take more turns to recover#to[section VI, "Spin characteristics", pages 6-7 and 6-8]. The recovery procedure is in @emergency-control.

=== Autorolls

An autoroll is a rolling and yawing motion that goes on by itself, at 20 to 25 units with a small yaw rate; the wing is not stalled. It starts typically at 200 to 300 kt and 20 to 30 units, rolling with the rudder and then easing the stick forward.

- *Positive g.* Roll and yaw are the same way; the yaw-rate tone may or may not sound. Rudder against the roll ends it, the more the faster, followed by a push of up to −2~g: apply it slowly. Stick against the roll is a spin input#to[section VI, "Positive G autorolls", page 6-9].
- *Negative g.* Roll and yaw are opposite and slow, with no tone. Centring the controls ends it; a lot of back stick may be needed to take off the negative g#to[section VI, "Negative G autorolls", page 6-9].

=== The engines

An out-of-control manoeuvre can stall an engine so that it must be shut down and started again; both have stalled in very violent ones. At very low speed and high angle of attack the afterburner can blow out and the engine stall. No engine fault has come from a stall, a vertical stall or a tail slide at military power or idle#to[section VI, "Engine operation during departure and spin", pages 6-8 and 6-9].

#in-sim[
  - *The stall.* No limiter holds the jet when you fly by hand. With the stick fully back the angle of attack settles near 38 units. The buffet shakes the view from 15 units, up to 23; stores bring it on earlier and make it stronger. Above 30 units the wings rock and the stick rolls the jet less.
  - *Departures* start as described above: a sideslip between 40 and 44 units at Mach 0.45 to 0.76, a heavy wing, or full sideways stick after a departure with the stick not fully back.
  - *Spins.* The oscillatory, flat and inverted spins fly and recover as in the table. A flat spin takes full stick into the spin: about 2½ turns, 11 seconds and 4,100 ft. The spin recovery mode gives full aileron at any fore and aft position once the yaw has been above 41.5° a second for 5 seconds, until it is below 30°.
  - *The engines.* Out of control in afterburner for 3 seconds #then[an engine stalls: bangs, and no thrust from it.] Bring the throttles back to military power, then to IDLE (@emergency-stall). At military power or below they do not stall. The 3 seconds and the angles are inferred.
  - *The autopilot* keeps the angle of attack below 25.2° (inferred). In 1~g flight at that angle, power off and flaps up, the jet flies at 155 KCAS at 59,665 lb.
  - *Warning tones* (@ows). With the gear up a 900~Hz tone beeps from 28 units, faster from 30, and is steady from 33; with the gear down a 1600~Hz tone beeps from 30 units, faster as the angle of attack rises. The yaw-rate tone, 900~Hz, beeps from 30° a second of yaw and fastest at 60° a second. The units are a secondary source's fit to degrees (second-hand); the beep rates between the flight manual's levels are inferred.
  - *Inferred.* The moments that produce the spins, the strength of the buffet, and the gauge's units in degrees.
  - #term("Not modelled"): autorolls, the low-rate spin.
]
