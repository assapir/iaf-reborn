#import "../src.typ": *

Every airspeed in this chapter is a calibrated airspeed (KCAS)#to[page 5-1]. Stores can lower a limit further (@limits-weight).

=== Airspeed and Mach limits

- *Clean or with missiles.* 800 KCAS up to about 35,000 ft; higher up about Mach 2.3, and Mach 2.5 for one minute at most.
- *With the conformal tanks (#term("CFT")).* 700 KCAS or Mach 2.0, whichever is less.
- *With external tanks.* 660 KCAS or Mach 1.5, whichever is less. An empty centreline tank alone allows 800 KCAS or Mach 1.8 above 20,000 ft#to[figure 5-6, sheet 2, page 5-12].
- *With a #term("CAS") axis off.* No flight above 600 kt#to[page 5-6].

The first two are read off the flight manual's chart for the F100-PW-220#to[figure 5-3A, page 5-8].

=== The afterburner's envelope

At low speed and high altitude the engine control limits the afterburner by itself, so the throttle may be moved anywhere in the whole envelope. In one region of the chart it lights segments 1 to 4 of the afterburner's five. In the region above it, higher and slower, it holds the afterburner at segment 1 or stops the segments' sequence. The regions start at about 30,000 ft at the low speeds#to[figure 5-3A, page 5-8; read off the chart].

=== Systems limits

#table(
  columns: (1fr, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*System*], [*Airspeed*], [*Load factor*]),
  [Landing gear moving or down: clean or with missiles only, with or without the conformal tanks], [300 kt], [+1.25~g],
  [Landing gear moving or down: any other load], [250 kt], [+2.0~g],
  [Flaps down], [250 kt], [+3.0~g],
  [Canopy open, the wind included], [60 kt], [],
)
Keep the sideslip small while the gear moves. The limits are the flight manual's#to[figure 5-4, page 5-9]. The flaps come up by themselves above about 250 kt (@flight-controls).

#in-sim[
  - *Speed.* The limits are 800 KCAS and Mach 2.5, 700 KCAS and Mach 2.0 with the conformal tanks, 660 KCAS and Mach 1.5 with an external tank, 700 KCAS and Mach 1.4 with a bomb, and the lowest of them with both. Past the limit the airframe shakes, harder the faster the jet flies: slow down. The shake is the only warning, for the real jet has no tone or voice for speed (inferred). From 10~% past it #then[the structure is damaged:] MASTER CAUTION, more drag, and from then on it fails sooner. From 15~% past it #then[the structure fails and the jet is lost.] The margins are inferred.
  - *Gear.* Moved or flown down past 300 KCAS or Mach 0.65, or past 250 KCAS with a tank or a bomb aboard, #then[the gear is damaged and stays where it is.]
  - *Flaps.* Selected down above 250 KCAS they stay up; down, they blow up past 250 KCAS and come down again below 240 KCAS.
  - *Canopy.* It opens and closes with #row("CANOPY") in flight too; an open canopy meets no airload.
  - #term("Not modelled"): the one minute at Mach 2.5, the gear's and flaps' load factors, the afterburner's regions.
]
