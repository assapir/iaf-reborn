#import "../ch4/src.typ": *

An asymmetric load is one heavier on one side: a fuel difference between the wing or conformal tanks, a tank, missiles or stores on one side only. It is measured as a rolling moment about the jet's centre line, in foot-pounds: each weight times its distance from the centre line. A 650~lb difference in the internal wing fuel is 5,000~ft-lb (650~lb at 7.7~ft); two AIM-7s on one side and none on the other need only 200~lb of wing fuel more on that side to make the same#to[section VI, "Weight limits", page 6-4].

=== How it flies

- *Take-off.* The jet turns towards the heavy wing on the roll. Holding the wings level takes stick away from the heavy wing, so any back stick yaws the jet away from it through the #term("ARI"): avoid abrupt pitch changes#to[section VI, "Flight with asymmetric loads", page 6-4].
- *In flight.* It is the weight on one side, more than the drag, that lowers the warning of a departure and the resistance to it; the centreline tank alone lowers it further. High angle of attack, high subsonic Mach and height make it worse. The jet can be flown safely at 30 units or less with as much as one full wing tank on one side. Above 30 units more and more stick holds up the heavy wing, the sideslip grows, and at about 40 units neither stick nor rudder can hold it: the jet departs with a roll away from the heavy wing#to[section VI, "Flight with asymmetric loads", pages 6-4 and 6-5; "Asymmetric loads", page 6-6A]. With the stick held back after a stall or an abrupt pull-up the departure ends in a descending spiral; centre the controls smoothly at once. A slowly rising need for stick or rudder to hold heading and bank is the warning#to[section VI, "Asymmetric loads", page 6-6A].
- *Low speed.* With a weight asymmetry keep at least 300 kt, but for short tactical manoeuvres, long-range descents, holding, instrument approaches and landing#to[section VI, "Slow speed flight", page 6-9].
- *Landing.* Make shallow turns and fly a flat approach; fly the final at the on-speed angle of attack and take the power off only well into the flare. Avoid a large or abrupt flare and, with a large asymmetric load, crosswinds over 15 kt. When in doubt, check the jet's control at the approach speed at a safe height first#to[section VI, "Flight with asymmetric loads", page 6-5].

=== How much is safe

#table(
  columns: (auto, 1fr, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Asymmetry*], [*Departure*], [*Spin*]),
  [Below 5,000 ft-lb], [Very resistant], [Very resistant without the centreline tank; resistant with it alone],
  [5,000 to 7,000 ft-lb], [Susceptible], [Resistant],
  [Above 7,000 ft-lb], [Very susceptible], [Recovery shown up to 10,000 ft-lb],
)
The summary is the flight manual's, for heights above about 20,000 ft; the jet resists departures much better lower down#to[section VI, "Weight limits" and figure 6-1, "Departure/spin susceptibility summary", pages 6-4 and 6-5]. Between 7,000 and 10,000 ft-lb the recovery takes longer, with 1½ to 2 rolls in the departure; an abrupt entry to high angle of attack departs with no warning#to[section VI, "Asymmetric loads", page 6-6A]. The prohibited fuel differences are in @limits-g.

=== Stores and tanks

Stores and wing tanks lower the stability in pitch, the centreline tank alone in roll and yaw; with the #term("CAS") on this shows little below 30 units, with it off the jet is more sensitive in pitch. A heavy store makes a roll slower to start and to stop, above all at high angle of attack. The conformal tanks make the jet more sensitive in pitch#to[section VI, "External stores", page 6-2]. A heavy jet with three full tanks or with stores departs more easily than one with the centreline tank alone, and needs much more height to regain flying speed after a departure#to[section VI, "Heavy gross weight", the note, page 6-3; "Departures", page 6-6].

#in-sim[
  - *Rolling moment.* A load heavier on one side, the stores' and the tanks' fuel included, rolls the jet towards the heavy side by its moment, more as the g rises; the stick holds it up. Stores' drag on one side yaws it.
  - *A fuel difference.* The internal wing tanks and the conformal tanks burn evenly in normal flight. They part when the dump runs (the right wing empties faster), when a transfer or boost pump fails on one side, or with the conformal tank emergency transfer at L or R: #then[the jet rolls slowly towards the heavy side.] Hold it with the roll trim; the autopilot holds it by itself.
  - *The loads.* Above 7,000 ft-lb (968 kg·m) of lateral weight asymmetry, the sim shows a warning (not a hard block): the jet may still be loaded and flown, and an uneven load rolls it toward the heavy side.
  - *At high angle of attack.* The jet resists a departure less as the asymmetry grows, from about 5,000 ft-lb (@handling-high-aoa). From about 30 units it yaws and rolls away from the heavy side, less at low height. How strongly it turns is inferred.
]
