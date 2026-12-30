#import "../src.typ": *

=== Weight

The greatest weight for flight, ground operation and landing is 68,000 lb. Above 58,000 lb avoid abrupt nose wheel steering, and make turns slowly and as wide as is practical#to[page 5-8A].

=== Centre of gravity

The centre of gravity is measured in per cent of the wing's mean aerodynamic chord (MAC)#to[page 5-8A].

- *Forward, gear down.* 22~% MAC; 23~% with the wing pylons and no conformal tanks (#term("CFT")). Above 62,000 lb it moves 0.1~% aft for every 600 lb.
- *Aft, gear up.* 29.0~% MAC with the wing pylons, 29.9~% without them, 29.7~% with the conformal tanks.

=== Stores

Only the loads that the flight manual's external stores chart lists may be carried#to[page 5-8A].

#table(
  columns: (auto, 1fr, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Store*], [*Carrying it*], [*Jettison*]),
  [AIM-7M], [The jet's own limits, with any load on stations 2, 5 and 8], [Mach 1.0, +0.5 to +3.0~g; at 250 to 350 kt and 1~g with tanks or bombs on stations 2 and 8],
  [610-gallon tank], [660 KCAS or Mach 1.5; the jet's own load factors], [660 KCAS or Mach 1.5, +0.5 to +2.0~g; not above 600 kt when several stores leave at once],
)
The figures are for the jet without the conformal tanks#to[figure 5-6, sheets 1 and 2, pages 5-11 and 5-12]. An AIM-7M launched from an aft fuselage station with tanks or bombs on the wing can pass close to them: launch it above 1~g, and above 2~g below 18,000 ft when faster than 465 kt#to[figure 5-6, sheet 1, page 5-11].

Jettison with the gear down can damage the jet. When wing stores leave, the nose jumps in pitch, more at high speed and with heavy stores#to[page 5-8B]. The limits of the AIM-120, the Python 4 and 5 and the GBU-31 on the Baz are open.

=== Landing

At most 15° of pitch on the runway, or the tail drags#to[page 2-11]. Full braking needs the nose wheel on the runway#to[page 5-4].

#in-sim[
  - *Weight.* A load that makes the jet heavier than 68,000 lb is refused before the flight.
  - *Touchdown.* Sinking faster than 3 m/s (10 ft/s) #then[the gear is damaged.] Faster than 4 m/s, with too much bank or the nose too low #then[the jet is lost.] Above 15° of pitch #then[the tail strikes, and the jet is lost.]
  - *Brakes.* They heat up and cool over about 15 minutes. Past 23 million ft-lb a brake the tyre may go down and the wheel may burn (@emergency-abort); past 48 million the brakes fade and are soon gone. The figures are the F-15E's, inferred for the #jet.short.
  - *Tyres.* They hold up to 225 kt over the ground (inferred).
  - #term("Not modelled"): the centre-of-gravity limits, the stores' own limits of speed and g.
]
