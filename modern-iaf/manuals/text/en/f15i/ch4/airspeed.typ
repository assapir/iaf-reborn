#import "src.typ": *

Every airspeed in this chapter is a calibrated airspeed (KCAS)#to[section V, "General", page 5-1]. Stores can lower a limit further; the stores' own limits are in @limits-weight.

=== Airspeed and Mach limits

- *Clean.* 800 KCAS low down; higher up the limit follows Mach 2.5, with a band below it for one minute at most#to[section V, figure 5-3, "Airspeed and afterburner operating envelope", page 5-4; read off the chart].
- *With the conformal fuel tanks.* 700 KCAS#to[section V, figure 5-7, sheet 1, note 2, page 5-12]. No flight above 600 KCAS at more than Mach 1.8. Above 600 KCAS at more than Mach 1.3, the roll is limited to half the stick's travel, moved slowly, to 90° of bank change and to +3~g#to[section V, "Prohibited maneuvers", items d and e, page 5-8].
- *With wing tanks.* 660 KCAS#to[section V, figure 5-7, sheet 1, note 2, page 5-12].
- *With a #term("CAS") axis off.* No flight above 600 kt#to[section V, "Prohibited maneuvers", the last item, page 5-9].

=== The afterburner's envelope

At low speed and high altitude the engine control limits the afterburner by itself, so the throttle may be moved anywhere in the whole envelope. In region 1 of the chart it lights segments I to IV only; in region 2 it holds the afterburner at segment 1 or stops the segments' sequence#to[section V, figure 5-3, the notes, page 5-4]. The regions lie above about 30,000 ft at the low speeds (read off the chart). The chart is drawn for the F100-PW-220; the -229's envelope is open.

=== Systems limits

#table(
  columns: (auto, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*System*], [*Airspeed*], [*Load factor*]),
  [Landing gear moving, or the jet flying with it down: clean or with missiles only, with or without the conformal tanks], [300 KCAS], [+1.25~g],
  [Landing gear moving or down: any other load], [250 KCAS], [+2.0~g],
  [Flaps down], [250 kt], [0 to +4.0~g],
  [Canopy open, the wind included], [60 kt], [],
  [Intakes in their emergency position], [above Mach 0.95], [−1.0 to +4.0~g],
)
Keep the sideslip small while the gear moves. The limits are the flight manual's#to[section V, "Systems limitations", figure 5-4, page 5-5]. The flaps come up by themselves above 250 KCAS (@flight-controls).

#in-sim[
  - *Speed.* The #jet.short's limits are the lowest of its load: 700 KCAS and Mach 1.8 with its conformal tanks and its two built-in pods; 660 KCAS and Mach 1.5 with a wing or centreline tank or a pod (a pod: inferred); 660 KCAS and Mach 1.4 with a bomb; 650 KCAS and Mach 1.4 with an AIM-7. Past the limit the airframe shakes, harder the faster the jet flies: slow down. The shake is the only warning, for the real jet has no tone or voice for speed (inferred). Further past it #sym.arrow.r *the structure is damaged:* the master caution, more drag, and from then on it fails sooner. Further still #sym.arrow.r *the structure fails (flutter), and the jet is lost.* The margins are 10~% over the limit to damage and 15~% to flutter, inferred.
  - *Gear.* Moved or flown down past 300 KCAS or Mach 0.65, or past 250 KCAS with a tank, a pod or a bomb aboard, #sym.arrow.r *the gear is damaged and stays where it is.*
  - *Flaps.* Selected down above 250 KCAS they stay up; down, they blow up past 250 KCAS and come down again below 240 KCAS.
  - *Tyres.* A main tyre bursts above 225~kt over the ground (inferred from the F-16's limit; @emergency-blown-tyres).
  - *Canopy.* The canopy opens and closes with #row("CANOPY") in flight too; the sim gives an open canopy no airload.
  - #term("Not modelled"): the gear's and flaps' load-factor limits, the afterburner's regions.
]
