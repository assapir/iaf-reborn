#import "src.typ": *

The pilot keeps the jet inside its g limit, helped by the #term("OWS") (@ows), a warning; that the control system holds no g limit of its own is inferred, since the flight manual describes none. Its limit depends on the weight, the stores and whether the jet rolls.

=== With the OWS working

The OWS computes the greatest allowed load factor from the jet's weight, fuel and stores, and the #term("HUD") shows it beside the present g at all times. A beeping tone starts at 85~% of the allowed g, or 1~g below it, whichever is lower, and beeps faster at 92~%; at 100~% a voice says "Over g, over g"#to[section I, "Overload warning system (OWS)", page 1-35; section V, "Acceleration limitations", page 5-10]. For the OWS to compute right, the stores loaded must be entered in the armament panel's program. A failure of the systems that feed it (the #term("CAS"), the air data, the fuel quantity) makes it wrong: then fly the limits below, even while the HUD still shows a figure#to[section I, "Overload warning system (OWS)", "Component malfunctions", page 1-35]. With the conformal tanks the OWS takes the lower of the jet's own limit and the tanks' mounting limit#to[section V, "External stores limitations", page 5-10].

=== With the OWS not working

The limits are a chart of the weight, for each of six loads, A to F#to[section V, figure 5-7, sheet 1, "Overload warning system inoperative, symmetrical maneuvering", page 5-12]. A is without the conformal tanks; C and D are with them and with no air-to-ground stores on them, E and F with air-to-ground stores on them; B, D and F are with wing tanks or wing stores above Mach 1.0 or 600 KCAS.

#table(
  columns: (auto, auto, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Load*], [*Up to about 37,000 lb*], [*81,000 lb*], [*Negative*]),
  [A and B], [+9.0~g], [about +4.4~g], [A: −3.0~g; B: −2.0~g, less at heavier weights],
  [C and D], [about +8.1~g], [about +4.1~g], [C: −2.0~g, less at heavier weights],
  [E and F], [about +7.5~g], [about +3.8~g], [E: −2.0~g, less at heavier weights],
)
The values are read off the chart. In a rolling manoeuvre the limits are lower: sheet 2 of the figure gives them#to[section V, figure 5-7, sheet 2, "Asymmetrical maneuvering", page 5-13]\; read off the scan, about +7.4~g with no bombs and +6.2~g with bombs on the conformal tanks, at the lighter weights. With load A the negative limit falls from −3~g at 750 KCAS to −1~g at 800 KCAS#to[figure 5-7, sheet 1, note 1, page 5-12].

=== Prohibited manoeuvres

- Spins, and flight at zero g except for a moment.
- More than 30 units of angle of attack with any of: a fuel difference between the sides (wing and conformal tanks together) of more than 600 lb, or of 200 lb with three or more missiles more on one side; air-to-ground stores, wing tanks or cargo pods; the gear down; the forward fuselage tank's transfer pump failed.
- Full-stick rolls begun in less than one second with the navigation and targeting pods; full-stick rolls of more than 360°; full-stick rolls of more than 180° begun at less than +1.0~g or more than +3.0~g.
- Rolls of more than 360° above 550 kt or Mach 1.4, whichever is less, or with a CAS axis off; rolls of more than 180° begun at other than +1.0~g above 500 kt or Mach 1.4, whichever is less.
- Rolls of more than 90° with the gear down; rolls at more than 20 units of angle of attack below Mach 1.0 with PITCH RATIO or ROLL RATIO lit.
- Abrupt rolls with the roll CAS on above 475 kt below 12,000 ft; rolls of more than 90° with more than half the stick's travel above Mach 1.8 above 40,000 ft.
- With the OWS not working and wing tanks, cargo pods or air-to-ground stores: rolls of more than 360°, rolls of more than 180° begun at other than +1~g, and rolls at less than 0~g above 600 kt. More than half the stick's travel with fuel in the conformal or wing tanks, with cargo pods or air-to-ground stores, or with empty wing tanks above Mach 1.0.

The list is the flight manual's#to[section V, "Prohibited maneuvers", pages 5-8 and 5-9]. Mild to moderate rolls below 550 kt or Mach 1.4 are allowed with the full CAS in every load the list does not name#to[section V, "Prohibited maneuvers", the note, page 5-8]. Angle of attack is in units, the scale of the jet's own gauge (@instruments); their relation to degrees is open.

#in-sim[
  - *Load factor.* The #jet.short's limits are +8.1 and −2.0 g, the manual's with the OWS off at the operating weight, at every weight and load. The control system flies the F-16's laws (inferred for the #jet.short), so it holds the jet near those limits. Past them the over-g is counted. Further past them #then[the structure is damaged:] the master caution and more drag; from then on it fails sooner. Further still #then[the airframe fails, and the jet is lost.] The margins are 1.15 × the limit to damage and 1.5 × to failure (1.3 × once damaged), inferred.
  - *Rolling.* While the jet rolls faster than 20° a second, the limits are 0.91 × those with no bomb aboard and 0.82 × with one; past them the over-g is counted and nothing breaks. The OWS does not take the roll into account.
  - *The OWS* (@ows). It computes the allowed g from the gross weight, the Mach number and the stores, by the flight manual's charts, 9~g at most. The HUD shows the present g beside it. A tone beeps from 85~% of the allowed g, faster from 92~%, and the voice calls "Over G" from 100~%. Menu 1's OWS format (button 16, @displays) stores each overload from 85~% of the allowed g with ACC, OVL and severity codes; CLR (button 15) clears it on the ground.
  - #term("Not modelled"): the OWS's failures, the chart's loads, the prohibited manoeuvres' consequences.
]
