#import "../src.typ": *

An asymmetric load is one heavier on one side: a fuel difference between the wing or conformal tanks, or a tank, missiles or bombs on one side only. It is measured in foot-pounds: each weight times its distance from the jet's centre line. A 650~lb difference in the internal wing fuel is 5,000 ft-lb. Two AIM-7s on one side and none on the other need only 200~lb of wing fuel more on that side to make the same#to[page 6-4].

=== How it flies

- *Take-off.* The jet turns towards the heavy wing on the roll. Holding the wings level takes stick away from the heavy wing, so back stick yaws the jet away from it through the #term("ARI"): avoid abrupt pitch changes#to[page 6-3].
- *In flight.* The weight on one side lowers the jet's resistance to a departure and the warning before it; the centreline tank alone lowers it further. High angle of attack, high subsonic Mach and height make it worse. The jet can be flown safely at 30 units or less with as much as one full wing tank on one side#to[page 6-3].
- *Above 30 units.* More and more stick holds up the heavy wing and the sideslip grows. From 40 units the stick cannot hold it: the jet departs with a roll away from the heavy wing, and a descending spiral is likely. Centre the controls at once. A growing need for stick or rudder to hold heading and bank is the warning#to[pages 6-5 and 6-6].
- *Landing.* Make shallow turns and fly a flat approach. Fly the final at the on-speed angle of attack and take the power off only well into the flare. Avoid a large or abrupt flare and, with a large asymmetric load, crosswinds over 15 kt. When in doubt, check the jet's control at the approach speed at a safe height first#to[page 6-4].

=== How much is safe

#table(
  columns: (auto, 1fr, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Asymmetry*], [*Departure*], [*Spin*]),
  [Up to 5,000 ft-lb], [Very resistant], [Extremely resistant without the centreline tank; resistant with it],
  [5,000 to 7,000 ft-lb], [Susceptible], [Resistant],
  [Above 7,000 ft-lb], [Extremely susceptible], [Recovery shown up to 10,000 ft-lb; it takes longer],
)
The summary holds above about 20,000 ft; the jet resists departures much better lower down#to[pages 6-4 to 6-6]. Two AIM-7s and two AIM-9s on one side alone make more than 7,000 ft-lb#to[page 6-4]. The prohibited fuel differences are in @limits-g.

=== Stores and tanks

The centreline tank alone lowers the stability in roll and yaw; stores on the wing lower it in pitch. With the #term("CAS") on this shows little below 30 units; with it off the jet is more sensitive in pitch. Heavy stores make a roll slower to start and to stop, above all at high angle of attack#to[page 6-2]. With three external tanks the jet needs much more height to regain flying speed after a departure#to[page 6-5].

#in-sim[
  - *Rolling moment.* A load heavier on one side, the external tanks' fuel included, rolls the jet towards the heavy side, more as the g rises; the stick holds it up. The stores' drag on one side yaws it.
  - *The loads.* Above 7,000 ft-lb the load screen shows a warning; the jet may still fly.
  - *A fuel difference.* The wing tanks burn evenly in normal flight. They part when the dump runs (the right wing empties faster) or a pump fails on one side: #then[the jet rolls slowly towards the heavy side.] Hold it with the roll trim; the autopilot holds it by itself.
  - *At high angle of attack.* The jet resists a departure less as the asymmetry grows, from about 5,000 ft-lb (@handling-high-aoa). From about 30 units it yaws and rolls away from the heavy side, less at low height. How strongly it turns is inferred.
]
