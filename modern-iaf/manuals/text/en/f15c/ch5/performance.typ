#import "../src.typ": *

The flight manual's appendix A gives the jet's performance as charts. The figures below are read off them, on a standard day, beside what the sim's flight model flies in the same case. The charts are drawn for F100-PW-100 engines; the thrust of the #jet.short's F100-PW-220 is within 2~% of theirs. The last digit of a chart's figure is an estimate.

#let perf(..cells) = table(
  columns: (1fr, auto, auto),
  stroke: none,
  inset: (x: 6pt, y: 3.5pt),
  fill: (_, y) => if calc.even(y) { paper },
  table.header([*Case*], [*Flight manual*], [*Sim*]),
  ..cells,
)

=== Take-off

#perf(
  [Lift-off speed, maximum thrust, 45,000 lb], [155 kt], [163 kt],
  [Lift-off speed, maximum thrust, 55,000 lb, conformal tanks], [160 kt], [165 kt],
  [Ground run, maximum thrust, 45,000 lb, conformal tanks, sea level, 15~°C], [1,350 ft], [1,220 ft],
  [The same at 55,000 lb], [2,140 ft], [1,710 ft],
)
The figures are for the shortest ground run#to[appendix A, figures A3-4 and A3-6]. For a normal take-off the stick comes half back at about 120 kt and the nose goes to 10° of pitch; for the shortest run the stick is fully back earlier and the nose goes to 12°#to[page 2-9].

=== Climb and ceiling

#perf(
  [Climb to 30,000 ft, military power, 40,000 lb], [2.9 min], [3.15 min],
  [The same at 60,000 lb], [5.7 min], [5.4 min],
  [Combat ceiling, maximum thrust, 40,000 lb], [56,200 ft], [56,540 ft],
  [Combat ceiling, military power, 40,000 lb], [47,500 ft], [47,650 ft],
  [Combat ceiling, maximum thrust, 60,000 lb], [49,000 ft], [48,600 ft],
)
The figures are from the climb and ceiling charts#to[appendix A, figures A4-1 and A4-7]. Climb at 350 kt, then hold Mach 0.90 in military power or Mach 0.95 at maximum thrust#to[page 2-9].

=== Speed and acceleration

#perf(
  [Greatest level speed, 35,000 lb, sea level], [Mach 1.155], [Mach 1.16],
  [The same at 20,000 ft], [Mach 1.47], [Mach 1.47],
  [The same at 30,000 ft], [Mach 1.87], [Mach 1.94],
  [The same at 36,000 ft], [Mach 2.23], [Mach 2.23],
  [Greatest level speed, 42,000 lb, conformal tanks, sea level], [Mach 1.105], [Mach 1.10],
  [Greatest level speed, 42,000 lb, conformal tanks, 36,000 ft], [Mach 1.90], [Mach 1.89],
  [Mach 0.45 to 1.0, 10,000 ft, 38,000 lb, maximum thrust], [23.0 s], [22.8 s],
  [The same, 48,000 lb, conformal tanks], [30.5 s], [30.2 s],
  [Mach 0.82 to 1.6, 40,000 ft, 38,000 lb, maximum thrust], [127 s], [129 s],
  [The same, 48,000 lb, conformal tanks], [275 s], [267 s],
)
The figures are from the level flight envelopes and the acceleration charts#to[appendix A, figures A9-1, A9-1E, A9-17 and A9-22].

=== Turning

The load factor the jet holds in a level turn at maximum thrust, without losing speed:

#perf(
  [35,000 lb, sea level, Mach 0.4], [4.35~g], [4.6~g],
  [35,000 lb, sea level, Mach 0.7], [8.7~g], [8.6~g],
  [35,000 lb, 20,000 ft, Mach 0.6], [3.7~g], [3.7~g],
  [35,000 lb, 20,000 ft, Mach 0.93], [6.3~g], [6.3~g],
  [35,000 lb, 20,000 ft, Mach 1.4], [4.3~g], [4.3~g],
  [42,000 lb, conformal tanks, 10,000 ft, Mach 0.6], [4.35~g], [4.4~g],
  [42,000 lb, conformal tanks, 10,000 ft, Mach 0.93], [7.15~g], [7.0~g],
)
The figures are from the turn charts#to[appendix A, figures A9-31 and A9-36]. Without the overload warning system the limits of @limits-g are lower than some of them.

=== Descent, approach and stall

#perf(
  [Stall at 1~g, power off, flaps up, 45,000 lb], [136 kt], [135 kt],
  [Approach, flaps down, 35,000 lb], [142.5 kt], [145 kt],
  [Approach, flaps down, 45,000 lb], [164 kt], [165 kt],
  [Approach, flaps down, 55,000 lb], [183.5 kt], [182 kt],
  [Descent at idle, 220 KCAS, from 30,000 ft: distance and time], [66 NM, 14.2 min], [65 NM, 14.1 min],
  [The same with conformal tanks], [62 NM, 13.5 min], [58 NM, 12.5 min],
)
The figures are from the stall, approach and descent charts#to[appendix A, figures A1-4, A7-1 and A8-1].

#in-sim[
  - *How close.* The flight model is fitted to these charts. Its greatest differences are a shorter take-off run, by a fifth at 55,000 lb with the conformal tanks, and a clean top speed at 30,000 ft that is Mach 0.07 high.
  - *Stores.* They add weight and drag: a loaded jet runs longer on take-off, climbs and turns less and flies slower.
]
