#import "src.typ": *

The overload warning system (#term("OWS")) computes, all the time, the greatest g the jet may pull at its present weight, fuel and stores, and warns as the pilot comes near it. For this, the stores' configuration must be set right in the armament system#to[section I, "Overload warning system (OWS)"]. The limits it works from are in @limits-g.

=== Warnings

#table(
  columns: (auto, 1fr),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Share of the allowed g*], [*Warning*]),
  [85~%, or 1 g below the allowed g if that is lower], [A 900 Hz tone, beeping 4 times a second],
  [92~%], [The same tone, 10 times a second],
  [100~%], [The voice: "Over G, over G", until the load falls below 100~%],
)
The figures are the flight manual's#to[section I, "Overload warning system (OWS)"]. In the air the #term("HUD") shows the present g and the allowed g, which shows that the system works#to[section I, "Overload warning system (OWS)"].

=== When it cannot be trusted

The OWS takes its data from the air data computer, the #term("CAS"), the fuel quantity system and the stores' configuration. If one of them fails (a CAS axis drops off, the air data computer fails its test, the fuel reads wrong, the g reads unreasonably), take the OWS as failed and keep to the limits of the flight manual without the OWS, even if the HUD still shows an allowed g. A failure can make the voice warn without end: the system then shuts itself down after 30 seconds of warning in all. When the fuel falls faster than 40 lb a second, for example when a tank is jettisoned, the OWS lags behind it and does not work until it has caught up#to[section I, "Overload warning system (OWS)" and "Component malfunctions"].

=== The record

From 85~% of the design limit, each overload is stored: the g, the percentage of overload and a severity code from 0 to 5 for each part of the airframe (fuselage, wing, the tail booms, pylons, conformal tanks, heavy items). The worst and the latest are shown on a display's OWS page, and an overload above 100~% calls for maintenance#to[section I, "MPD/MPCD display" of the OWS].

#in-sim[
  - *HUD.* The HUD shows the present g and, as the allowed g, the overload warning system's: from the gross weight, the Mach number and the stores, read off the flight manual's charts, 9 g at most.
  - *Over-g.* Past 8.55 or −2.13 g the over-g is counted; past 9.3 or −2.3 g the structure is damaged; past 12.15 or −3.0 g the airframe fails (10.5 or −2.6 g once damaged). The margins over the limits are inferred. Past the damage load #then[the structure is damaged: the master caution and more drag;] past the failure load the airframe fails.
  - *Tones and voice.* The 900 Hz tone from 85~% of the allowed g (or 1 g below it), beeping 4 times a second, 10 times from 92~%, and "Over G" from 100~%, as above.
  - *Overloads.* The OWS format lists the stored overloads (@displays).
  - #term("Not modelled"): the system's own failures. It goes on working with a CAS axis off or the air data computer failed.
]
