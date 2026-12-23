#import "src.typ": *

The #jet.name is the two-seat strike fighter that McDonnell Douglas built for Israel from the F-15E Strike Eagle. The pilot sits in front and the weapon systems officer behind, under one canopy. The jet has two engines side by side, a high-mounted swept wing, twin fins, and a conformal fuel tank along the outer side of each engine nacelle. A jet fuel starter in the jet starts the engines on the jet's own power#to-full[section I, "Aircraft"].

The Ra'am first flew on 12 September 1997. 25 were built for the Israeli Air Force's 69 Squadron#wp-e#baugher. Its engines are two Pratt & Whitney F100-PW-229#wp-e#baugher. Israel fitted parts of its own: an Elisra threat warning and jamming suite, a new central computer with an Israeli GPS and #term("INS"), the Elbit DASH helmet sight in both cockpits, and an upfront control with a liquid crystal display#wp-e#f15einfo#baugher. Israel's own figures for the jet are mostly not public. This manual gives the F-15E's figures from its public flight manual and says so where it matters.

#table(
  columns: (auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  [Span], [42 ft 10 in (13.1 m)],
  [Length], [63 ft 9 in (19.4 m)],
  [Height, top of the fins], [18 ft 8 in (5.7 m)],
  [Height, top of the closed canopy], [12 ft (3.7 m)],
  [Track of the main gear], [9 ft (2.7 m)],
)
The sizes are approximate#to[section I, "Dimensions", page 1-2].

=== Weights <aircraft-weights>

#table(
  columns: (1fr, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([], [*Without CFTs*], [*With CFTs*]),
  [Operating weight: the jet and its crew], [32,500 lb], [37,000 lb],
  [Take-off weight: full internal fuel, a full centreline tank, the gun's rounds, the targeting and navigation pods, the wing pylons and four missile launchers], [53,000 lb], [66,500 lb],
  [The same with two full external wing tanks], [61,500 lb], [75,000 lb],
  [Maximum weight], [81,000 lb], [81,000 lb],
)
The weights are the F-15E's, to the nearest 500 lb#to[section I, "Weights", page 1-2]. The Israeli Air Force gives the Ra'am's maximum weight as 36,750 kg (81,020 lb)#iaf.

=== Stores stations <aircraft-stations>

Each wing has one pylon station, 2 on the left and 8 on the right, with two missile rails on its sides; station 5 is the centreline. The wing and centreline stations also carry external fuel tanks#to[section I, "Aircraft fuel system"]. Each conformal tank carries six bomb racks, three on top and three in a row below, and two missile launchers in its lower row#f15einfo-cft. The targeting pod and the navigation pod hang under the left and the right engine intake#to[section I, "Aircraft"].

#in-sim[
  #table(
    columns: (auto, auto),
    stroke: none,
    inset: (x: 6pt, y: 3.5pt),
    [Engines], [Two F100-PW-229: each 17,800 lb at military power, 29,160 lb with full afterburner],
    [Operating weight with the CFTs: the jet and its crew], [37,000 lb],
    [Internal fuel, the CFTs included], [22,665 lb],
    [Maximum take-off weight], [81,000 lb],
    [Stations], [The wing, conformal and centreline stations of @aircraft-stations, by the stores the Ra'am carries. The two pods under the intakes show on the jet from outside and have no station on the stores screen],
  )

  The rear seat is #term("not modelled"): you fly from the front seat and do the rear seat's work from there.
]
