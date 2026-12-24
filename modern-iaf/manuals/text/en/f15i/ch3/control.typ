#import "src.typ": *

#idx("Out-of-control recovery")The jet is *out of control* when it does not answer the controls as it should: in a slow, nose-high reversal it does not roll the way the stick asks. Left alone this becomes a *departure*: a flight path the pilot did not command, such as a nose slice, a roll away from the stick, or a fast yaw. The departure warning tone, which starts at a yaw rate of 30° a second and beeps faster up to 60° a second, is the best sign that a spin is near#to[section III, "Out-of-control recovery", page 3-9]#to[section I, "Audio warning system", page 1-39]. A smooth return of the controls to neutral at the first sign recovers the jet from every departure; an abrupt one, with high yaw rates, can make it worse and start a spin. Once the controls are at or near neutral, letting go of the stick and the rudder leaves them neutral when the jet is trimmed near 1 g#to[section III, "Out-of-control recovery", pages 3-9 and 3-10].

*A spin* has a high yaw rate with the tone beeping fast, and the turn needle steady at full deflection the way of the spin. To recover an upright spin: stick centred fore and aft, full lateral stick the way of the yaw (the turn needle's way); rudder adds nothing, but any used must be against the yaw. When the jet recovers, neutralise the controls and let the large motion die down. The signs of recovery are the tone stopping, a steady nose-low attitude, a rising speed, and the angle of attack falling from above 45 units#to[section III, "Out-of-control recovery", page 3-10].

*An auto-roll* is a roll the rudder drives with the stick and pedals neutral. The jet may recover by itself, slowly; for a fast recovery from a positive-g auto-roll, apply full rudder against the roll. Do not use aileron: it can start a spin. If the roll's direction is not clear, read it on the attitude indicator, not on the swinging turn needle; the tone may be silent. Neutral controls recover the jet from every negative-g condition, spins and auto-rolls included; rudder with the roll recovers a negative-g auto-roll faster#to[section III, "Out-of-control recovery", page 3-10].

Do not move the throttles unless in afterburner; in afterburner, bring them back to MIL.

+ Controls: smoothly neutralise and release. Opposite rudder may be used against the roll; avoid lateral stick.
+ If the jet does not recover, an auto-roll is possible: rudder opposite the roll. Aileron against the roll can start a spin.
+ If it still does not recover, an upright spin is most likely: stick centred fore and aft.
+ Lateral stick: full, the way of the yaw (the turn needle).
+ When the jet recovers (the tone stops): controls neutral.
+ If it has not recovered by 10,000 ft above the ground: eject (@ejection)#to[section III, "Out-of-control recovery", page 3-10].

#note[On the real jet, if the departure tone fails (a failed yaw-rate gyro) and stops before the yaw rate is below 30° a second, neutral controls can speed the yaw and the spin can come back. Read the other signs of recovery with the tone#to[section III, "Out-of-control recovery", the warning, page 3-10].]

#in-sim[
  - The jet departs and spins as its flight model flies it: the limiter keeps the jet below its angle-of-attack limit, so a departure takes a load or a manoeuvre the limiter cannot hold (inferred: the control laws are the F-16’s).
  - The control laws hold the angle of attack under their limit: 25.2° (@handling-high-aoa).
  - The yaw-rate departure tone sounds as above: 900~Hz from 30° a second of yaw, beeping faster to 60° a second, with the gear up (@ows). It stops when the yaw rate falls below 30° a second; it does not fail.
  - #term("Not modelled"): the auto-roll by name.
]
