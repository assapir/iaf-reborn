#import "../src.typ": *

The #jet.name is a single-seat air superiority fighter that McDonnell Douglas built. It has two engines side by side, a high-mounted swept wing, twin fins and one large canopy. A jet fuel starter in the jet starts the engines on the jet's own power#to-full[pages 1-1 and 1-6B].

Israel received its first F-15s in December 1976#hamichlol, and 18 F-15Cs in 1981#jvl. Between 1995 and 2005 the air force and Israeli industry upgraded the fleet, with new displays, a new fire control computer and GPS navigation#hamichlol. The upgraded jet fires the AIM-120, carries the Python 4 with the DASH helmet sight, and has new stick and throttle switches, a data link and an electronic warfare suite#twz-f15d. A photograph of January 2024 shows an up-front display in the middle of the front panel, beside the radar scope of the F-15C#twz-cockpit.

Israel's own figures for the jet are mostly not public. This manual gives the F-15C's figures from its public flight manual of 1986, and says so where it matters. Which engine the #jet.short has today is open; this manual describes the F100-PW-220.

#facts(
  [Span], [42 ft 10 in (13.1 m)],
  [Length], [63 ft 9 in (19.4 m)],
  [Height, top of the fins], [18 ft 8 in (5.7 m)],
  [Height, top of the closed canopy], [12 ft (3.7 m)],
  [Track of the main gear], [9 ft (2.7 m)],
)
The sizes are approximate#to[page 1-1].

#display("jet_side", [The #jet.name with no stores and no conformal tanks.], width: 90%)

=== Weights <aircraft-weights>

The jet flies with or without two conformal fuel tanks (#term("CFT")), one along the outer side of each engine nacelle.

#block(breakable: false, table(
  columns: (1fr, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([], [*Without CFTs*], [*With CFTs*]),
  [Operating weight: the jet and its pilot], [29,000 lb], [31,000 lb],
  [Take-off weight: full internal fuel, a full centreline tank, the wing pylons and four missile launchers], [48,500 lb], [60,500 lb],
  [The same with two full external wing tanks], [57,000 lb], [68,000 lb],
  [Maximum weight], [68,000 lb], [68,000 lb],
))
The weights are approximate#to[pages 1-2 and 5-8A].

#display("jet_cft", [The jet from below with the conformal tanks, one along the outer side of each engine nacelle.], width: 90%)

=== Stores stations <aircraft-stations>

Each wing has one pylon, station 2 on the left and station 8 on the right, for a bomb or an external tank. Station 5 is the centreline, for the same stores#to[pages 5-11 to 5-14]. Each wing pylon has two missile rails on its sides, stations 1 and 9 in the sim. Four more missiles hang along the lower corners of the fuselage, or on the conformal tanks when the jet has them#twz-photos.

#in-sim[
  #facts(
    [Engines], [Two F100-PW-220: each 14,370 lb at military power, 23,450 lb with full afterburner],
    [Weight with full internal fuel], [42,000 lb],
    [Internal fuel], [13,450 lb],
    [Conformal tanks], [An option of the load, off at the start: 2,349 lb empty, 9,631 lb of fuel],
    [Maximum take-off weight], [68,000 lb],
    [Gun], [The M61A1 with 940 rounds],
    [Stations], [The nine stations above; what each one carries is in @stores],
  )
]
