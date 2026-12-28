#import "../src.typ": *

The F-15C has no limiter: the pilot keeps the jet inside its load factor. The limit depends on the weight, the load and whether the jet rolls.

Some F-15Cs carry an overload warning system. It shows the allowed load factor on the #term("HUD") and warns with tones and a voice#to[pages 1-57 and 5-8A]. Whether the Baz has one is open, so this section gives the limits without it.

=== Load factor

#table(
  columns: (1fr, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Weight*], [*Pulling straight*], [*Pulling and rolling*]),
  [Up to 37,400 lb], [+7.33~g], [+5.8~g],
  [45,000 lb], [+6.1~g], [about +4.9~g],
  [50,000 lb], [+5.5~g], [about +4.5~g],
  [60,000 lb], [+4.55~g], [about +3.7~g],
  [68,000 lb], [+4.0~g], [+3.3~g],
)
The negative limit is −3~g up to 37,400~lb and about −1.5~g at 68,000~lb. It is −2~g and less with wing tanks or air-to-ground stores above Mach 1, and about −1~g above 600 KCAS with the conformal tanks and wing stores. The values are read off the flight manual's chart#to[figure 5-5, page 5-10].

When the g builds up fast, 1~g a second or more, the accelerometer and the HUD read up to 1~g low#to[figure 5-1, page 5-2].

=== Prohibited manoeuvres

- Spins, and flight at zero g except for a moment.
- More than 30 units of angle of attack (#term("AOA")) with any of: a fuel difference between the sides (wing and conformal tanks together) of more than 600 lb, or of 200 lb with three or more missiles more on one side; wing tanks or air-to-ground stores; the gear down.
- Full-stick rolls of more than 360°; full-stick rolls of more than 180° begun at less than +1.0~g or more than +3.0~g.
- Rolls of more than 360° above 550 kt or Mach 1.4, whichever is less, or with a #term("CAS") axis off; rolls of more than 180° begun at other than +1.0~g above 500 kt or Mach 1.4, whichever is less.
- Rolls of more than 90° with the gear down; rolls at more than 20 units of angle of attack below Mach 1.0 with PITCH RATIO or ROLL RATIO lit.
- Abrupt rolls with the roll CAS on above 475 kt below 12,000 ft.
- Without the overload warning system, with wing tanks or air-to-ground stores: rolls of more than 360°, rolls of more than 180° begun at other than +1~g, and rolls at less than 0~g above 600 kt.
- Without the overload warning system, more than half the stick's sideways travel with fuel in the conformal or wing tanks, with air-to-ground stores, or with empty wing tanks above Mach 1.0.

The list is the flight manual's#to[pages 5-4 and 5-6]. Mild to moderate rolls below 550 kt or Mach 1.4 are allowed with the full CAS in every load the list does not name, within the g limits for a roll#to[page 5-6].

#in-sim[
  - *Load factor.* The control system holds the jet within +9 and −3~g, or +8 and −3~g with the conformal tanks, at every weight. The 9~g is the structural limit of the flight manual's turn charts#to[appendix A, figure A9-31]. The accelerometer and the HUD show the present g; the limits above are the pilot's to keep.
  - *Past the limit.* From about 0.5~g past the positive limit the over-g is counted. From 1.15 × the limit #then[the structure is damaged:] MASTER CAUTION, more drag, and it fails sooner. At 1.5 × the limit, or 1.3 × once damaged, #then[the airframe fails and the jet is lost.] The margins are inferred.
  - *Rolling.* While the jet rolls faster than 20° a second, the limits are 0.8 × the straight ones; past them the over-g is counted and nothing breaks.
  - #term("Not modelled"): the overload warning system, the limits by weight, the consequences of the prohibited manoeuvres.
]
